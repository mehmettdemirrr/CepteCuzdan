// Fiş görseli yaşam döngüsü ve sıfırlama yarışları (PR #2 ikinci tur inceleme).
import 'dart:async';

import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/ocr_service.dart';
import 'package:cepte_cuzdan/features/assistant/state/assistant_controller.dart';
import 'package:cepte_cuzdan/features/transactions/category_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fakes/fake_repositories.dart';

const _draftJson = '''
{"type":"expense","amount":320.00,"merchant":"Migros","date":"2026-11-26",
 "category":"Market","items":[]}
''';

/// Yanıtı [gate] tamamlanana kadar bekleten Gemini.
class _GatedGemini implements GeminiClient {
  Completer<void> gate = Completer<void>();

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async {
    await gate.future;
    return _draftJson;
  }
}

class _Picker implements ReceiptImagePicker {
  @override
  Future<String?> pickImage(ReceiptImageSource source) async => '/tmp/fis.jpg';
}

class _Ocr implements TextOcrEngine {
  @override
  Future<String> recognizeText(String imagePath) async =>
      'MİGROS\nTOPLAM 320,00';
}

/// Gerçek depoyu taklit eder: dosyaları bir kümede tutar ve eşzamanlılık
/// gözlemlerini kaydeder.
class _Storage implements ReceiptImageStorage {
  final Set<String> files = {};
  int _n = 0;
  Completer<void>? deleteOrphanGate;
  Completer<void>? deleteAllGate;
  int _activeDeleteOrphans = 0;
  int maxConcurrentDeleteOrphans = 0;
  int deleteOrphanCallsDuringDeleteAll = 0;
  bool _inDeleteAll = false;

  @override
  Future<String> copyToPermanentStorage(String sourcePath) async {
    final path = '/app/receipts/r${++_n}.jpg';
    files.add(path);
    return path;
  }

  @override
  Future<void> deleteReceipt(String path) async => files.remove(path);

  @override
  Future<void> deleteAllReceipts() async {
    _inDeleteAll = true;
    try {
      final gate = deleteAllGate;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      files.clear();
    } finally {
      _inDeleteAll = false;
    }
  }

  @override
  Future<void> deleteOrphanReceipts(Set<String> activePaths) async {
    if (_inDeleteAll) deleteOrphanCallsDuringDeleteAll++;
    _activeDeleteOrphans++;
    if (_activeDeleteOrphans > maxConcurrentDeleteOrphans) {
      maxConcurrentDeleteOrphans = _activeDeleteOrphans;
    }
    try {
      final gate = deleteOrphanGate;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      files.removeWhere((f) => !activePaths.contains(f));
    } finally {
      _activeDeleteOrphans--;
    }
  }
}

void main() {
  late FakeRepos repos;
  late TransactionProvider txs;
  late CategoryProvider cats;
  late _GatedGemini gemini;
  late _Storage storage;
  late ValueNotifier<int> resets;
  late AssistantController controller;

  setUp(() async {
    repos = FakeRepos();
    txs = TransactionProvider(repos.txs);
    cats = CategoryProvider(repos.categories);
    await cats.load();
    gemini = _GatedGemini();
    storage = _Storage();
    resets = ValueNotifier(0);
    final draftService = ExpenseDraftService(gemini);
    controller = AssistantController(
      chats: repos.chats,
      transactions: txs,
      categories: cats,
      draftService: draftService,
      receiptPipeline: ReceiptDraftPipeline(
        scanService: ReceiptScanService(
          picker: _Picker(),
          ocrEngine: _Ocr(),
          storage: storage,
        ),
        draftService: draftService,
      ),
      dataResets: resets,
      now: () => DateTime(2026, 11, 26, 14),
    );
    await pumpEventQueue();
  });

  tearDown(() {
    controller.dispose();
    txs.dispose();
    cats.dispose();
  });

  Future<void> addManualExpense() => txs.add(
    TransactionRecord(
      type: TxType.expense,
      amount: 1000,
      categoryId: 2,
      date: DateTime(2026, 11, 26),
      source: TxSource.manual,
      createdAt: DateTime(2026, 11, 26),
    ),
  );

  test('fiş taranırken başka bir kayıt eklenirse görsel silinmez, kayıt dosyayı gösterir', () async {
    final scan = controller.scanReceipt(ReceiptImageSource.gallery);
    await pumpEventQueue();
    expect(storage.files, hasLength(1), reason: 'görsel önce kopyalanır');

    await addManualExpense(); // İşlemler sekmesinden
    await pumpEventQueue();

    gemini.gate.complete();
    await scan;
    expect(await controller.confirmAndSavePendingDraft(), isTrue);
    final receiptTx = (await repos.txs.query())
        .where((t) => t.source == TxSource.receipt)
        .single;

    expect(storage.files, contains(receiptTx.receiptPath));
  });

  test('boştayken, işlemi silinen fişin görseli temizlenir', () async {
    storage.files.add('/app/receipts/eski.jpg');
    final id = await txs.add(
      TransactionRecord(
        type: TxType.expense,
        amount: 5000,
        categoryId: 1,
        date: DateTime(2026, 11, 20),
        source: TxSource.receipt,
        receiptPath: '/app/receipts/eski.jpg',
        createdAt: DateTime(2026, 11, 20),
      ),
    );
    await pumpEventQueue();
    expect(storage.files, contains('/app/receipts/eski.jpg'));

    await txs.delete(id);
    await pumpEventQueue();

    expect(storage.files, isNot(contains('/app/receipts/eski.jpg')));
  });

  test(
    'yazı isteği sürerken veri sıfırlanırsa taslak ve mesajlar geri gelmez',
    () async {
      final send = controller.sendText('Migros 320 TL');
      await pumpEventQueue();

      await repos.chats.clear(); // DataResetter verileri sildi
      resets.value++;
      await pumpEventQueue();

      gemini.gate.complete();
      await send;
      await pumpEventQueue();

      expect(controller.pendingDraft, isNull);
      expect(await repos.chats.all(), isEmpty);
      expect(controller.messages, isEmpty);
      expect(controller.isBusy, isFalse);
    },
  );

  test('fiş taranırken veri sıfırlanırsa taslak oluşmaz ve kopyalanan görsel silinir', () async {
    final scan = controller.scanReceipt(ReceiptImageSource.camera);
    await pumpEventQueue();
    expect(storage.files, hasLength(1));

    await repos.chats.clear();
    resets.value++;
    await pumpEventQueue();

    gemini.gate.complete();
    await scan;
    await pumpEventQueue();

    expect(controller.pendingDraft, isNull);
    expect(storage.files, isEmpty);
    expect(await repos.chats.all(), isEmpty);
  });

  test('yetim temizliği sürerken yeni fiş taraması başlarsa yeni fiş görseli silinmez', () async {
    storage.files.add('/app/receipts/eski.jpg');
    storage.deleteOrphanGate = Completer<void>();

    // Arka planda yetim temizliğini başlat ve kapıda beklet.
    txs.markChanged();
    await pumpEventQueue();

    // Temizlik henüz bitmeden kullanıcı yeni fiş tarar.
    final scan = controller.scanReceipt(ReceiptImageSource.camera);
    await pumpEventQueue();

    // Eski temizlik tamamlansın, ardından Gemini yanıtı gelsin.
    storage.deleteOrphanGate!.complete();
    await pumpEventQueue();
    gemini.gate.complete();
    await scan;

    expect(controller.pendingDraft, isNotNull);
    final newPath = controller.pendingDraft!.receiptPath!;
    expect(storage.files, contains(newPath));
    expect(storage.files, isNot(contains('/app/receipts/eski.jpg')));
  });

  test('kaydedilmiş onay kartı hâlâ açıkken işlem İşlemlerden silinirse fiş fotoğrafı temizlenir', () async {
    gemini.gate.complete();
    await controller.scanReceipt(ReceiptImageSource.gallery);
    expect(await controller.confirmAndSavePendingDraft(), isTrue);
    final savedPath = controller.pendingDraft!.receiptPath!;
    expect(controller.pendingDraft!.isSaved, isTrue);
    expect(storage.files, contains(savedPath));

    final txId = (await repos.txs.query()).single.id!;
    await txs.delete(txId);
    await pumpEventQueue();

    expect(storage.files, isNot(contains(savedPath)));
  });

  test('veri sıfırlama ardından hemen markChanged gelince deleteAllReceipts ile deleteOrphanReceipts çakışmaz', () async {
    storage.files.add('/app/receipts/a.jpg');
    storage.deleteAllGate = Completer<void>();

    await repos.reset();
    resets.value++;
    // SettingsScreen._reset() sıfırlamanın hemen ardından markChanged() çağırır.
    txs.markChanged();
    await pumpEventQueue();

    storage.deleteAllGate!.complete();
    await pumpEventQueue();

    expect(storage.deleteOrphanCallsDuringDeleteAll, 0);
    expect(storage.files, isEmpty);
  });

  test('art arda iki işlem silindiğinde yetim temizliği üst üste binmez ve iki fiş de silinir', () async {
    storage.files.addAll(['/app/receipts/f1.jpg', '/app/receipts/f2.jpg']);
    final id1 = await txs.add(
      TransactionRecord(
        type: TxType.expense,
        amount: 1000,
        categoryId: 1,
        date: DateTime(2026, 11, 20),
        source: TxSource.receipt,
        receiptPath: '/app/receipts/f1.jpg',
        createdAt: DateTime(2026, 11, 20),
      ),
    );
    final id2 = await txs.add(
      TransactionRecord(
        type: TxType.expense,
        amount: 2000,
        categoryId: 1,
        date: DateTime(2026, 11, 21),
        source: TxSource.receipt,
        receiptPath: '/app/receipts/f2.jpg',
        createdAt: DateTime(2026, 11, 21),
      ),
    );
    await pumpEventQueue();

    storage.deleteOrphanGate = Completer<void>();
    final d1 = txs.delete(id1);
    final d2 = txs.delete(id2);
    await pumpEventQueue();

    storage.deleteOrphanGate!.complete();
    await Future.wait([d1, d2]);
    await pumpEventQueue();

    expect(storage.maxConcurrentDeleteOrphans, 1);
    expect(storage.files, isEmpty);
  });

  test('asistan meşgulken başka sekmeden işlem silinirse meşguliyet bitince yetim fiş temizlenir', () async {
    storage.files.add('/app/receipts/busy.jpg');
    final id = await txs.add(
      TransactionRecord(
        type: TxType.expense,
        amount: 3000,
        categoryId: 1,
        date: DateTime(2026, 11, 22),
        source: TxSource.receipt,
        receiptPath: '/app/receipts/busy.jpg',
        createdAt: DateTime(2026, 11, 22),
      ),
    );
    await pumpEventQueue();

    final send = controller.sendText('Kahve 90 TL');
    await pumpEventQueue();
    expect(controller.isBusy, isTrue);

    await txs.delete(id);
    await pumpEventQueue();

    gemini.gate.complete();
    await send;
    await pumpEventQueue();

    expect(storage.files, isNot(contains('/app/receipts/busy.jpg')));
  });

  test('taslak kaydedilirken clearPendingDraft veya yeni mesaj fiş fotoğrafını silemez', () async {
    gemini.gate.complete();
    await controller.scanReceipt(ReceiptImageSource.camera);
    final path = controller.pendingDraft!.receiptPath!;
    expect(storage.files, contains(path));

    final saveFuture = controller.confirmAndSavePendingDraft();
    // Kayıt bitmeden iptal veya yeni mesaj çağrısı gelirse yoksayılmalı.
    await controller.clearPendingDraft();
    await controller.sendText('Kahve 50 TL');
    final saved = await saveFuture;
    await pumpEventQueue();

    expect(saved, isTrue);
    expect(storage.files, contains(path));
  });

  test(
    'yetim temizliği sürerken yeni fiş taraması başlarsa yeni fiş görseli silinmez',
    () async {
      storage.files.add('/app/receipts/eski.jpg');
      storage.deleteOrphanGate = Completer<void>();

      // Arka planda yetim temizliğini başlat ve kapıda beklet.
      txs.markChanged();
      await pumpEventQueue();

      // Temizlik henüz bitmeden kullanıcı yeni fiş tarar.
      final scan = controller.scanReceipt(ReceiptImageSource.camera);
      await pumpEventQueue();

      // Eski temizlik tamamlansın, ardından Gemini yanıtı gelsin.
      storage.deleteOrphanGate!.complete();
      await pumpEventQueue();
      gemini.gate.complete();
      await scan;

      expect(controller.pendingDraft, isNotNull);
      final newPath = controller.pendingDraft!.receiptPath!;
      expect(storage.files, contains(newPath));
      expect(storage.files, isNot(contains('/app/receipts/eski.jpg')));
    },
  );

  test(
    'kaydedilmiş onay kartı hâlâ açıkken işlem İşlemlerden silinirse fiş fotoğrafı temizlenir',
    () async {
      gemini.gate.complete();
      await controller.scanReceipt(ReceiptImageSource.gallery);
      expect(await controller.confirmAndSavePendingDraft(), isTrue);
      final savedPath = controller.pendingDraft!.receiptPath!;
      expect(controller.pendingDraft!.isSaved, isTrue);
      expect(storage.files, contains(savedPath));

      final txId = (await repos.txs.query()).single.id!;
      await txs.delete(txId);
      await pumpEventQueue();

      expect(storage.files, isNot(contains(savedPath)));
    },
  );

  test(
    'veri sıfırlama ardından hemen markChanged gelince deleteAllReceipts ile deleteOrphanReceipts çakışmaz',
    () async {
      storage.files.add('/app/receipts/a.jpg');
      storage.deleteAllGate = Completer<void>();

      await repos.reset();
      resets.value++;
      // SettingsScreen._reset() sıfırlamanın hemen ardından markChanged() çağırır.
      txs.markChanged();
      await pumpEventQueue();

      storage.deleteAllGate!.complete();
      await pumpEventQueue();

      expect(storage.deleteOrphanCallsDuringDeleteAll, 0);
      expect(storage.files, isEmpty);
    },
  );

  test(
    'art arda iki işlem silindiğinde yetim temizliği üst üste binmez ve iki fiş de silinir',
    () async {
      storage.files.addAll(['/app/receipts/f1.jpg', '/app/receipts/f2.jpg']);
      final id1 = await txs.add(
        TransactionRecord(
          type: TxType.expense,
          amount: 1000,
          categoryId: 1,
          date: DateTime(2026, 11, 20),
          source: TxSource.receipt,
          receiptPath: '/app/receipts/f1.jpg',
          createdAt: DateTime(2026, 11, 20),
        ),
      );
      final id2 = await txs.add(
        TransactionRecord(
          type: TxType.expense,
          amount: 2000,
          categoryId: 1,
          date: DateTime(2026, 11, 21),
          source: TxSource.receipt,
          receiptPath: '/app/receipts/f2.jpg',
          createdAt: DateTime(2026, 11, 21),
        ),
      );
      await pumpEventQueue();

      storage.deleteOrphanGate = Completer<void>();
      final d1 = txs.delete(id1);
      final d2 = txs.delete(id2);
      await pumpEventQueue();

      storage.deleteOrphanGate!.complete();
      await Future.wait([d1, d2]);
      await pumpEventQueue();

      expect(storage.maxConcurrentDeleteOrphans, 1);
      expect(storage.files, isEmpty);
    },
  );

  test(
    'asistan meşgulken başka sekmeden işlem silinirse meşguliyet bitince yetim fiş temizlenir',
    () async {
      storage.files.add('/app/receipts/busy.jpg');
      final id = await txs.add(
        TransactionRecord(
          type: TxType.expense,
          amount: 3000,
          categoryId: 1,
          date: DateTime(2026, 11, 22),
          source: TxSource.receipt,
          receiptPath: '/app/receipts/busy.jpg',
          createdAt: DateTime(2026, 11, 22),
        ),
      );
      await pumpEventQueue();

      final send = controller.sendText('Kahve 90 TL');
      await pumpEventQueue();
      expect(controller.isBusy, isTrue);

      await txs.delete(id);
      await pumpEventQueue();

      gemini.gate.complete();
      await send;
      await pumpEventQueue();

      expect(storage.files, isNot(contains('/app/receipts/busy.jpg')));
    },
  );

  test(
    'taslak kaydedilirken clearPendingDraft veya yeni mesaj fiş fotoğrafını silemez',
    () async {
      gemini.gate.complete();
      await controller.scanReceipt(ReceiptImageSource.camera);
      final path = controller.pendingDraft!.receiptPath!;
      expect(storage.files, contains(path));

      final saveFuture = controller.confirmAndSavePendingDraft();
      // Kayıt bitmeden iptal veya yeni mesaj çağrısı gelirse yoksayılmalı.
      await controller.clearPendingDraft();
      await controller.sendText('Kahve 50 TL');
      final saved = await saveFuture;
      await pumpEventQueue();

      expect(saved, isTrue);
      expect(storage.files, contains(path));
    },
  );
}
