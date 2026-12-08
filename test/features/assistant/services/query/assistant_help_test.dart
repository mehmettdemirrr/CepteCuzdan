import 'dart:io';

import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/ocr_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/query/assistant_help.dart';
import 'package:cepte_cuzdan/features/assistant/services/query/budget_query_service.dart';
import 'package:cepte_cuzdan/features/assistant/state/assistant_controller.dart';
import 'package:cepte_cuzdan/features/transactions/category_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../fakes/fake_repositories.dart';

class _SpyGemini implements GeminiClient {
  Object? error;
  int callCount = 0;

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async {
    callCount++;
    if (error != null) throw error!;
    return '{"type":"expense","amount":150,"merchant":"Market","date":"2026-12-08","category":"Market","items":[]}';
  }
}

class _NoopPicker implements ReceiptImagePicker {
  @override
  Future<String?> pickImage(ReceiptImageSource source) async => null;
}

class _NoopOcr implements TextOcrEngine {
  @override
  Future<String> recognizeText(String imagePath) async => '';
}

class _NoopStorage implements ReceiptImageStorage {
  @override
  Future<String> copyToPermanentStorage(String sourcePath) async => '';
  @override
  Future<void> deleteReceipt(String path) async {}
  @override
  Future<void> deleteAllReceipts() async {}
  @override
  Future<void> deleteOrphanReceipts(Set<String> activePaths) async {}
}

void main() {
  final now = DateTime(2026, 12, 8, 15, 0);

  group('tryAnswerAssistantHelp', () {
    test(
      'selamlama ve yetenek sorularına yerel Türkçe tanıtım yanıtı döner',
      () {
        for (final msg in [
          'Merhaba, ne yapabilirsin?',
          'Merhaba',
          'Selam!',
          'Günaydın',
          'İyi akşamlar',
          'Ne yapabilirsin?',
          'Neler yapabilirsin?',
          'Neler yapabiliyorsun?',
          'Sen kimsin?',
          'Nasıl kullanılır?',
          'Nasıl çalışıyorsun?',
          'Yardım',
          'Yardım eder misin?',
          'Merhaba nasılsın?',
        ]) {
          final answer = tryAnswerAssistantHelp(msg);
          expect(answer, isNotNull, reason: 'Yanıt bekleniyordu: "$msg"');
          expect(answer, contains('Fiş'), reason: msg);
          expect(answer, contains('sesli'), reason: msg);
          expect(answer, contains('Onayınız olmadan'), reason: msg);
        }
      },
    );

    test('salt teşekkür mesajına kısa yerel yanıt döner', () {
      for (final msg in ['Teşekkürler', 'Teşekkür ederim!', 'Sağ ol']) {
        final answer = tryAnswerAssistantHelp(msg);
        expect(answer, isNotNull, reason: msg);
        expect(answer, contains('Rica ederim'));
      }
    });

    test('tutar içeren harcama veya bütçe sorularını yakalamaz', () {
      for (final msg in [
        'Merhaba, markete 150 TL verdim',
        'Selam 2 ekmek 30 lira',
        'Selam, bu ay markete ne kadar harcadım?',
        'Merhaba, bu ay özetim nasıl?',
        'Teşekkürler kahveye 90 TL ödedim',
        'Markete 250 lira harcadım',
        'Bu ay ne kadar harcadım?',
      ]) {
        expect(
          tryAnswerAssistantHelp(msg),
          isNull,
          reason: 'Yakalanmamalıydı: "$msg"',
        );
      }
    });
  });

  group('AssistantController selamlama ve yetenek sorusu akışı', () {
    late FakeRepos repos;
    late TransactionProvider txProvider;
    late CategoryProvider catProvider;
    late _SpyGemini gemini;
    late AssistantController controller;

    setUp(() async {
      repos = FakeRepos();
      txProvider = TransactionProvider(repos.txs);
      catProvider = CategoryProvider(repos.categories);
      await catProvider.load();
      await repos.txs.add(
        TransactionRecord(
          type: TxType.expense,
          amount: 20050,
          categoryId: 1,
          date: DateTime(2026, 12, 8),
          merchant: 'Migros',
          source: TxSource.receipt,
          createdAt: now,
        ),
      );
      gemini = _SpyGemini();
      final draftService = ExpenseDraftService(gemini);
      controller = AssistantController(
        chats: repos.chats,
        transactions: txProvider,
        categories: catProvider,
        draftService: draftService,
        receiptPipeline: ReceiptDraftPipeline(
          scanService: ReceiptScanService(
            picker: _NoopPicker(),
            ocrEngine: _NoopOcr(),
            storage: _NoopStorage(),
          ),
          draftService: draftService,
        ),
        budgetQueryService: BudgetQueryService(
          transactions: repos.txs,
          categories: repos.categories,
        ),
        now: () => now,
      );
    });

    tearDown(() {
      controller.dispose();
      txProvider.dispose();
      catProvider.dispose();
    });

    test('"Merhaba, ne yapabilirsin?" çevrimdışıyken bile doğru tanıtım cevabı verir, harcama özeti veya hata vermez', () async {
      gemini.error = const SocketException('Offline');

      await controller.sendText('Merhaba, ne yapabilirsin?');

      expect(gemini.callCount, 0);
      expect(controller.errorMessage, isNull);
      expect(controller.pendingDraft, isNull);
      expect(controller.messages, hasLength(2));
      final reply = controller.messages.last.content;
      expect(reply, contains('CepteCüzdan'));
      expect(reply, isNot(contains('200,50')));
      expect(reply, isNot(contains('harcadınız')));
    });

    test('"Merhaba, markete 150 TL verdim" selamlamaya takılmadan Gemini taslağı üretir', () async {
      await controller.sendText('Merhaba, markete 150 TL verdim');

      expect(gemini.callCount, 1);
      expect(controller.pendingDraft, isNotNull);
      expect(controller.pendingDraft!.draft.amountTl, 150.0);
    });

    test(
      '"Selam, bu ay markete ne kadar harcadım?" bütçe sorgusuna gider',
      () async {
        await controller.sendText('Selam, bu ay markete ne kadar harcadım?');

        expect(gemini.callCount, 0);
        expect(controller.pendingDraft, isNull);
        expect(controller.messages.last.content, contains('200,50'));
      },
    );
  });
}
