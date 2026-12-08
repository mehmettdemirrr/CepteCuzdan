import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, debugPrint;

import '../../../core/format/money.dart';
import '../../../core/format/text.dart';
import '../../../core/models/category.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/enums.dart';
import '../../../core/models/receipt_item.dart';
import '../../../core/models/transaction_record.dart';
import '../../../core/repositories/chat_message_repository.dart';
import '../../transactions/category_provider.dart';
import '../../transactions/transaction_provider.dart';
import '../services/gemini/expense_draft_service.dart';
import '../services/gemini/parsed_expense_draft.dart';
import '../services/ocr/ocr_service.dart';
import '../services/query/assistant_help.dart';
import '../services/query/budget_query_service.dart';
import '../services/speech/speech_service.dart';

/// Onay bekleyen bellek içi işlem taslağı.
/// Kullanıcı onaylamadan veritabanına yazılmaz ve sohbet mesajına JSON olarak gömülmez.
class PendingDraft {
  const PendingDraft({
    required this.draftId,
    required this.draft,
    this.assistantMessageId,
    this.receiptPath,
    this.isSaved = false,
  });

  final String draftId;
  final ParsedExpenseDraft draft;
  final int? assistantMessageId;
  final String? receiptPath;
  final bool isSaved;

  PendingDraft copyWith({
    ParsedExpenseDraft? draft,
    int? assistantMessageId,
    bool? isSaved,
  }) => PendingDraft(
    draftId: draftId,
    draft: draft ?? this.draft,
    assistantMessageId: assistantMessageId ?? this.assistantMessageId,
    receiptPath: receiptPath,
    isSaved: isSaved ?? this.isSaved,
  );
}

/// Asistan sohbet ekranının durum yöneticisi.
/// UI'dan bağımsızdır; SQL çalıştırmaz, tüm dış servisleri arayüzler üzerinden çağırır.
class AssistantController extends ChangeNotifier {
  AssistantController({
    required this.chats,
    required this.transactions,
    required this.categories,
    required this.draftService,
    required this.receiptPipeline,
    this.speechService,
    this.budgetQueryService,
    this.dataResets,
    CurrencyStyle Function()? currencyStyleProvider,
    DateTime Function()? now,
  }) : _currencyStyleProvider = currencyStyleProvider ?? _defaultCurrencyStyle,
       _now = now ?? DateTime.now {
    _lastKnownRevision = transactions.revision;
    transactions.addListener(_onTransactionsChanged);
    dataResets?.addListener(_onDataReset);
  }

  static CurrencyStyle _defaultCurrencyStyle() => CurrencyStyle.symbol;

  final ChatMessageRepository chats;
  final TransactionProvider transactions;
  final CategoryProvider categories;
  final ExpenseDraftService draftService;
  final ReceiptDraftPipeline receiptPipeline;
  final SpeechService? speechService;
  final BudgetQueryService? budgetQueryService;
  final ValueListenable<int>? dataResets;
  final CurrencyStyle Function() _currencyStyleProvider;
  final DateTime Function() _now;

  CurrencyStyle get currencyStyle => _currencyStyleProvider();

  List<ChatMessage> _messages = const [];
  bool _isLoadingHistory = false;
  bool _isBusy = false;
  bool _isListening = false;
  String _partialSpeechText = '';
  bool _isSavingDraft = false;
  String? _errorMessage;
  String? _saveErrorMessage;
  PendingDraft? _pendingDraft;
  String? _lastFailedText;
  TxSource _lastFailedTextSource = TxSource.chat;
  ReceiptImageSource? _lastFailedReceiptSource;
  int _lastKnownRevision = 0;
  int _draftSeq = 0;
  bool _disposed = false;

  List<ChatMessage> get messages => _messages;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isBusy => _isBusy;
  bool get isListening => _isListening;
  bool _isStartingVoice = false;
  int _voiceEpoch = 0;
  bool get isVoiceActive => _isListening || _isStartingVoice;
  String get partialSpeechText => _partialSpeechText;
  bool get hasVoiceSupport => speechService != null;
  bool get isSavingDraft => _isSavingDraft;
  String? get errorMessage => _errorMessage;
  String? get saveErrorMessage => _saveErrorMessage;
  PendingDraft? get pendingDraft => _pendingDraft;
  bool get canRetry =>
      _lastFailedText != null || _lastFailedReceiptSource != null;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _onTransactionsChanged() {
    if (transactions.revision == _lastKnownRevision) return;
    _lastKnownRevision = transactions.revision;
    _reloadAfterExternalChange();
  }

  void _onDataReset() {
    _handleDataReset();
  }

  /// Her veri sıfırlamada artar. Sıfırlamadan önce başlamış bir isteğin
  /// sonucu geldiğinde sayaç değişmişse sonuç bırakılır (taslak, mesaj ve
  /// hata yazılmaz; taranmış fiş görseli silinir).
  int _resetEpoch = 0;
  int _activeResets = 0;
  Future<void>? _activeCleanup;
  bool _cleanupRequestedAgain = false;
  bool _orphanCleanupPending = false;

  Future<void> _handleDataReset() async {
    _resetEpoch++;
    _voiceEpoch++;
    _activeResets++;
    _orphanCleanupPending = false;
    _cleanupRequestedAgain = false;
    final wasVoiceActive = _isListening || _isStartingVoice;
    _isListening = false;
    _partialSpeechText = '';
    _pendingDraft = null;
    _errorMessage = null;
    _saveErrorMessage = null;
    _messages = const [];
    _safeNotify();
    try {
      if (wasVoiceActive) {
        try {
          await speechService?.cancelListening();
        } catch (e) {
          debugPrint(
            'AssistantController: Sıfırlamada ses iptal edilemedi (${e.runtimeType})',
          );
        }
      }
      final inFlightCleanup = _activeCleanup;
      if (inFlightCleanup != null) {
        await inFlightCleanup;
      }
      try {
        await receiptPipeline.scanService.storage.deleteAllReceipts();
      } catch (e) {
        debugPrint(
          'AssistantController: Fiş dosyaları temizlenemedi (${e.runtimeType})',
        );
      }
      try {
        final loaded = await chats.all();
        if (_disposed) return;
        _messages = loaded;
        _safeNotify();
      } catch (e) {
        debugPrint(
          'AssistantController: Sıfırlama sonrası geçmiş okunamadı (${e.runtimeType})',
        );
      }
    } finally {
      _activeResets--;
    }
  }

  Future<void> _cleanupOrphanReceipts() {
    if (_disposed || _activeResets > 0) return Future<void>.value();
    // Bir istek veya kayıt sürerken görsel kopyalanmış ama henüz taslağa/DB'ye
    // bağlanmamış olabilir; temizlik ertelenir ve iş bitince çalışır.
    if (_isBusy || _isSavingDraft) {
      _orphanCleanupPending = true;
      return Future<void>.value();
    }
    if (_activeCleanup != null) {
      _cleanupRequestedAgain = true;
      return _activeCleanup!;
    }
    final run = _runOrphanCleanupLoop();
    _activeCleanup = run;
    return run;
  }

  Future<void> _runOrphanCleanupLoop() async {
    try {
      do {
        _cleanupRequestedAgain = false;
        _orphanCleanupPending = false;
        if (_disposed || _activeResets > 0) return;
        if (_isBusy || _isSavingDraft) {
          _orphanCleanupPending = true;
          return;
        }
        final epoch = _resetEpoch;
        try {
          final allTxs = await transactions.query();
          if (_disposed || epoch != _resetEpoch || _activeResets > 0) {
            return;
          }
          if (_isBusy || _isSavingDraft) {
            _orphanCleanupPending = true;
            return;
          }
          final pending = _pendingDraft;
          final activePaths = <String>{
            for (final tx in allTxs)
              if (tx.receiptPath != null && tx.receiptPath!.isNotEmpty)
                tx.receiptPath!,
            // Yalnızca henüz kaydedilmemiş taslak kendi fiş görselini korur;
            // kaydedilmiş işlemin görseli DB kaydına bağlıdır, işlem silinince
            // onay kartı hâlâ açık olsa bile dosya temizlenmelidir.
            if (pending != null &&
                !pending.isSaved &&
                pending.receiptPath != null)
              pending.receiptPath!,
          };
          await receiptPipeline.scanService.storage.deleteOrphanReceipts(
            activePaths,
          );
        } catch (e) {
          debugPrint(
            'AssistantController: Yetim fiş temizliği başarısız (${e.runtimeType})',
          );
        }
      } while (_cleanupRequestedAgain &&
          !_disposed &&
          _activeResets == 0 &&
          !_isBusy &&
          !_isSavingDraft);
    } finally {
      _activeCleanup = null;
    }
  }

  void _runDeferredOrphanCleanupIfNeeded() {
    if (_orphanCleanupPending &&
        !_disposed &&
        _activeResets == 0 &&
        !_isBusy &&
        !_isSavingDraft) {
      _cleanupOrphanReceipts();
    }
  }

  Future<void> _reloadAfterExternalChange() async {
    try {
      final loaded = await chats.all();
      if (_disposed) return;
      _messages = loaded;
      _safeNotify();
      await _cleanupOrphanReceipts();
    } catch (e) {
      debugPrint('AssistantController: Geçmiş yenilenemedi (${e.runtimeType})');
    }
  }

  /// Sohbet geçmişini `ChatMessageRepository`'den yükler.
  Future<void> loadHistory() async {
    _isLoadingHistory = true;
    _safeNotify();
    try {
      _messages = await chats.all();
      await _cleanupOrphanReceipts();
    } catch (e) {
      debugPrint('AssistantController: Geçmiş yüklenemedi (${e.runtimeType})');
      _errorMessage = 'Sohbet geçmişi yüklenemedi.';
    } finally {
      _isLoadingHistory = false;
      _safeNotify();
    }
  }

  Map<TxType, List<String>> _categoriesByType() => {
    TxType.expense: categories
        .ofType(TxType.expense)
        .map((c) => c.name)
        .toList(),
    TxType.income: categories.ofType(TxType.income).map((c) => c.name).toList(),
  };

  /// Yazılı veya sesli metin gönderir ve Gemini üzerinden bellek içi taslak üretir.
  /// Aynı anda yalnızca tek istek çalışır.
  Future<void> sendText(
    String rawText, {
    TxSource source = TxSource.chat,
  }) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || _isBusy || _isSavingDraft) return;

    _isBusy = true;
    _errorMessage = null;
    _lastFailedText = null;
    _lastFailedReceiptSource = null;
    _safeNotify();
    final epoch = _resetEpoch;
    bool stale() => epoch != _resetEpoch || _disposed;

    try {
      await chats.add(
        ChatMessage(role: ChatRole.user, content: trimmed, createdAt: _now()),
      );
      if (stale()) return;
      _messages = await chats.all();
      _safeNotify();

      // Bütçe/harcama sorusuysa yerelde hesapla; Gemini'yi çağırma.
      final localAnswer =
          await budgetQueryService?.tryAnswer(
            trimmed,
            now: _now(),
            currencyStyle: currencyStyle,
          ) ??
          tryAnswerAssistantHelp(trimmed);
      if (stale()) return;
      if (localAnswer != null) {
        await chats.add(
          ChatMessage(
            role: ChatRole.assistant,
            content: localAnswer,
            createdAt: _now(),
          ),
        );
        if (stale()) return;
        _messages = await chats.all();
        return;
      }

      final result = await draftService.extractDraft(
        rawText: trimmed,
        today: _now(),
        categoriesByType: _categoriesByType(),
        source: source,
      );
      if (stale()) return;

      switch (result) {
        case ExpenseDraftSuccess(:final draft):
          await _replacePendingDraft(draft, receiptPath: null, isStale: stale);
        case ExpenseDraftFailure(:final error):
          _errorMessage = error.userMessage;
          _lastFailedText = trimmed;
          _lastFailedTextSource = source;
      }
    } catch (e) {
      debugPrint(
        'AssistantController: Mesaj gönderme hatası (${e.runtimeType})',
      );
      if (stale()) return;
      _errorMessage = 'İşlem sırasında bir hata oluştu. Tekrar deneyebilir veya manuel ekleyebilirsiniz.';
      _lastFailedText = trimmed;
      _lastFailedTextSource = source;
    } finally {
      _isBusy = false;
      _safeNotify();
      _runDeferredOrphanCleanupIfNeeded();
    }
  }

  /// Türkçe sesli komut dinlemesini başlatır veya durdurur.
  /// Sonuç metni aynı Gemini hattından (`source: TxSource.voice`) geçirilir.
  Future<void> toggleVoiceInput() async {
    final service = speechService;
    if (service == null || _isBusy || _isSavingDraft) return;
    // İzin/başlatma sürerken ikinci dokunma ikinci bir dinleme açmasın.
    if (_isStartingVoice) return;

    if (_isListening) {
      await service.stopListening();
      _isListening = false;
      _partialSpeechText = '';
      _safeNotify();
      return;
    }

    _errorMessage = null;
    _partialSpeechText = '';
    _safeNotify();

    _isStartingVoice = true;
    final epoch = _resetEpoch;
    final voiceEpoch = ++_voiceEpoch;
    bool stale() =>
        epoch != _resetEpoch || voiceEpoch != _voiceEpoch || _disposed;
    final SpeechError? startError;
    try {
      startError = await service.startListening(
        onPartial: (partial) {
          if (stale()) return;
          _partialSpeechText = partial;
          _safeNotify();
        },
        onFinal: (finalText) {
          if (stale()) return;
          _isListening = false;
          _partialSpeechText = '';
          _safeNotify();
          sendText(finalText, source: TxSource.voice);
        },
        onError: (error) {
          if (stale()) return;
          _isListening = false;
          _partialSpeechText = '';
          _errorMessage = error.userMessage;
          _safeNotify();
        },
      );
    } finally {
      _isStartingVoice = false;
    }

    if (stale()) {
      try {
        await service.cancelListening();
      } catch (e) {
        debugPrint(
          'AssistantController: Geçersiz ses oturumu kapatılamadı (${e.runtimeType})',
        );
      }
      return;
    }

    if (startError != null) {
      _isListening = false;
      _partialSpeechText = '';
      _errorMessage = startError.userMessage;
      _safeNotify();
      return;
    }

    _isListening = true;
    _safeNotify();
  }

  /// Devam eden (veya başlatılmakta olan) ses dinlemesini iptal eder; Gemini çağrılmaz.
  Future<void> cancelVoiceInput() async {
    _voiceEpoch++;
    final service = speechService;
    final hadState =
        _isListening || _isStartingVoice || _partialSpeechText.isNotEmpty;
    _isListening = false;
    _partialSpeechText = '';
    if (hadState) {
      _safeNotify();
    }
    if (service == null) return;
    try {
      await service.cancelListening();
    } catch (e) {
      debugPrint(
        'AssistantController: Ses dinleme iptal edilemedi (${e.runtimeType})',
      );
    }
  }

  /// Kamera veya galeriden fiş seçip cihaz içi OCR + Gemini ile taslak üretir.
  Future<void> scanReceipt(ReceiptImageSource source) async {
    if (_isBusy || _isSavingDraft) return;

    _isBusy = true;
    _errorMessage = null;
    _lastFailedText = null;
    _lastFailedReceiptSource = null;
    _safeNotify();
    final epoch = _resetEpoch;
    bool stale() => epoch != _resetEpoch || _disposed;

    try {
      // Sürdürülen bir yetim fiş temizliği varsa, yeni görseli kopyalamadan
      // önce bitmesini bekle ki eski aktif-liste yeni görseli silmesin.
      final inFlightCleanup = _activeCleanup;
      if (inFlightCleanup != null) {
        await inFlightCleanup;
      }
      if (stale()) return;

      final result = await receiptPipeline.scanReceiptToDraft(
        source: source,
        today: _now(),
        categoriesByType: _categoriesByType(),
      );

      if (stale()) {
        // Sıfırlamadan önce başlamış tarama: taslak oluşturma, görseli sil.
        if (result case ReceiptDraftSuccess(:final receiptPath)) {
          await receiptPipeline.scanService.storage.deleteReceipt(receiptPath);
        }
        return;
      }

      switch (result) {
        case ReceiptDraftOcrFailure(:final error):
          if (error.code != OcrErrorCode.cancelled) {
            _errorMessage = error.userMessage;
            _lastFailedReceiptSource = source;
          }
        case ReceiptDraftAiFailure(:final error):
          _errorMessage = error.userMessage;
          _lastFailedReceiptSource = source;
        case ReceiptDraftSuccess(:final draft, :final receiptPath):
          await chats.add(
            ChatMessage(
              role: ChatRole.user,
              content: source == ReceiptImageSource.camera
                  ? 'Fiş fotoğrafı çekildi'
                  : 'Galeriden fiş seçildi',
              createdAt: _now(),
            ),
          );
          if (stale()) {
            await receiptPipeline.scanService.storage.deleteReceipt(
              receiptPath,
            );
            return;
          }
          await _replacePendingDraft(
            draft,
            receiptPath: receiptPath,
            isStale: stale,
          );
      }
    } catch (e) {
      debugPrint('AssistantController: Fiş tarama hatası (${e.runtimeType})');
      if (stale()) return;
      _errorMessage = 'Fiş işlenirken bir hata oluştu. Tekrar deneyebilir veya manuel ekleyebilirsiniz.';
      _lastFailedReceiptSource = source;
    } finally {
      _isBusy = false;
      _safeNotify();
      _runDeferredOrphanCleanupIfNeeded();
    }
  }

  Future<void> _replacePendingDraft(
    ParsedExpenseDraft draft, {
    required String? receiptPath,
    bool Function()? isStale,
  }) async {
    final previous = _pendingDraft;
    if (previous != null &&
        !previous.isSaved &&
        previous.receiptPath != null &&
        previous.receiptPath != receiptPath) {
      try {
        await receiptPipeline.scanService.storage.deleteReceipt(
          previous.receiptPath!,
        );
      } catch (e) {
        debugPrint(
          'AssistantController: Önceki fiş temizlenemedi (${e.runtimeType})',
        );
      }
    }

    if (isStale?.call() ?? false) {
      if (receiptPath != null) {
        await receiptPipeline.scanService.storage.deleteReceipt(receiptPath);
      }
      return;
    }

    final summary = _formatDraftSummary(draft);
    final msgId = await chats.add(
      ChatMessage(
        role: ChatRole.assistant,
        content: summary,
        createdAt: _now(),
      ),
    );
    if (isStale?.call() ?? false) {
      if (receiptPath != null) {
        await receiptPipeline.scanService.storage.deleteReceipt(receiptPath);
      }
      return;
    }
    _messages = await chats.all();
    if (isStale?.call() ?? false) {
      if (receiptPath != null) {
        await receiptPipeline.scanService.storage.deleteReceipt(receiptPath);
      }
      return;
    }
    _saveErrorMessage = null;
    _pendingDraft = PendingDraft(
      draftId: 'draft_${++_draftSeq}',
      draft: draft,
      assistantMessageId: msgId,
      receiptPath: receiptPath,
    );
  }

  /// Düzenle alt sayfasından gelen güncel taslağı bellekte günceller.
  /// [expectedDraftId] verilmişse ve o sırada yeni bir taslak geldiyse eski düzenleme yoksayılır.
  void updatePendingDraft(
    ParsedExpenseDraft updated, {
    String? expectedDraftId,
  }) {
    final current = _pendingDraft;
    if (current == null || current.isSaved) return;
    if (expectedDraftId != null && current.draftId != expectedDraftId) return;
    _pendingDraft = current.copyWith(draft: updated);
    _saveErrorMessage = null;
    _safeNotify();
  }

  Category? _resolveCategory(String categoryName, TxType type) {
    final list = categories.ofType(type);
    if (list.isEmpty) return null;
    final target = foldTr(categoryName);
    for (final c in list) {
      if (foldTr(c.name) == target) return c;
    }
    final other = foldTr('Diğer');
    for (final c in list) {
      if (foldTr(c.name) == other) return c;
    }
    return list.first;
  }

  /// Onay kartındaki taslağı yalnızca [TransactionProvider.add] üzerinden
  /// güvenli biçimde kaydeder. Çift tıklama ve mükerrer kayda karşı korumalıdır.
  Future<bool> confirmAndSavePendingDraft() async {
    final pending = _pendingDraft;
    if (pending == null || pending.isSaved || _isSavingDraft) return false;

    _isSavingDraft = true;
    _saveErrorMessage = null;
    _safeNotify();
    final epoch = _resetEpoch;
    bool stale() => epoch != _resetEpoch || _disposed;

    try {
      if (!categories.loaded) {
        await categories.load();
      }
      if (stale()) return false;
      final draft = pending.draft;
      final amountKurus = tlToKurus(draft.amountTl);
      if (amountKurus <= 0) {
        _saveErrorMessage = 'Tutar sıfırdan büyük olmalıdır.';
        return false;
      }

      final category = _resolveCategory(draft.categoryName, draft.type);
      if (category?.id == null) {
        _saveErrorMessage =
            'Kategori bulunamadı. Lütfen düzenleyip tekrar deneyin.';
        return false;
      }

      final record = TransactionRecord(
        type: draft.type,
        amount: amountKurus,
        categoryId: category!.id!,
        date: draft.date,
        merchant: draft.merchant,
        source: draft.source,
        receiptPath: pending.receiptPath,
        createdAt: _now(),
      );

      final items = draft.items
          .map((i) {
            var itemName = i.name;
            if (i.discountTl != null &&
                i.discountTl! > 0 &&
                !itemName.toLowerCase().contains('indirim')) {
              final disc = formatKurus(
                tlToKurus(i.discountTl!),
                style: currencyStyle,
              );
              itemName = '$itemName ($disc indirim)';
            }
            return ReceiptItem(
              name: itemName,
              quantity: i.quantity,
              price: tlToKurus(i.priceTl),
            );
          })
          .where((i) => i.price > 0)
          .toList();

      final txId = await transactions.add(record, items: items);
      if (stale()) return false;

      // Kayıt veritabanına yazıldığı anda taslak kaydedildi sayılır; yan işler
      // sırasında iptal/temizlik fiş fotoğrafını silemez.
      if (_pendingDraft?.draftId == pending.draftId) {
        _pendingDraft = pending.copyWith(isSaved: true);
      }

      if (pending.assistantMessageId != null) {
        try {
          await chats.linkTransaction(pending.assistantMessageId!, txId);
        } catch (e) {
          debugPrint(
            'AssistantController: Mesaj işleme bağlanamadı (${e.runtimeType})',
          );
        }
      }

      if (stale()) return false;
      _messages = await chats.all();
      return true;
    } catch (e) {
      debugPrint('AssistantController: Kayıt hatası (${e.runtimeType})');
      if (!stale()) {
        _saveErrorMessage = 'İşlem kaydedilemedi. Tekrar deneyebilirsiniz.';
      }
      return false;
    } finally {
      _isSavingDraft = false;
      _safeNotify();
      _runDeferredOrphanCleanupIfNeeded();
    }
  }

  String _formatDraftSummary(ParsedExpenseDraft draft) {
    final typeLabel = draft.type == TxType.income ? 'Gelir' : 'Gider';
    final amountText = formatKurus(
      tlToKurus(draft.amountTl),
      style: currencyStyle,
    );
    final merchantPart =
        draft.merchant != null && draft.merchant!.trim().isNotEmpty
        ? ' · ${draft.merchant}'
        : '';
    return 'Taslak hazır: $amountText · ${draft.categoryName} ($typeLabel)$merchantPart';
  }

  /// Son başarısız isteği tekrar dener.
  Future<void> retryLast() async {
    if (_isBusy) return;
    final failedText = _lastFailedText;
    final failedSource = _lastFailedReceiptSource;
    if (failedText != null) {
      await sendText(failedText, source: _lastFailedTextSource);
    } else if (failedSource != null) {
      await scanReceipt(failedSource);
    }
  }

  /// Bellek içi bekleyen taslağı iptal eder (kaydedilmemiş fiş görselini de siler).
  Future<void> clearPendingDraft() async {
    if (_isSavingDraft) return;
    final current = _pendingDraft;
    _pendingDraft = null;
    _saveErrorMessage = null;
    _safeNotify();
    if (current != null && !current.isSaved && current.receiptPath != null) {
      try {
        await receiptPipeline.scanService.storage.deleteReceipt(
          current.receiptPath!,
        );
      } catch (e) {
        debugPrint(
          'AssistantController: İptal edilen fiş silinemedi (${e.runtimeType})',
        );
      }
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _voiceEpoch++;
    if (_isListening || _isStartingVoice) {
      speechService?.cancelListening();
    }
    dataResets?.removeListener(_onDataReset);
    transactions.removeListener(_onTransactionsChanged);
    super.dispose();
  }
}
