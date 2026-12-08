import 'dart:async';

import 'package:cepte_cuzdan/app/shell.dart';
import 'package:cepte_cuzdan/core/repositories/chat_message_repository.dart';
import 'package:cepte_cuzdan/core/ui/app_theme.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/ocr_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/speech/speech_service.dart';
import 'package:cepte_cuzdan/features/assistant/state/assistant_controller.dart';
import 'package:cepte_cuzdan/features/assistant/ui/assistant_screen.dart';
import 'package:cepte_cuzdan/features/transactions/category_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../fakes/fake_repositories.dart';

class _SpyGemini implements GeminiClient {
  int callCount = 0;

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async {
    callCount++;
    return '{"type":"expense","amount":95.0,"merchant":"Kafe","date":"2026-12-08","category":"Yeme-İçme","items":[]}';
  }
}

class _StubPicker implements ReceiptImagePicker {
  @override
  Future<String?> pickImage(ReceiptImageSource source) async => null;
}

class _StubOcr implements TextOcrEngine {
  @override
  Future<String> recognizeText(String imagePath) async => '';
}

class _StubStorage implements ReceiptImageStorage {
  @override
  Future<String> copyToPermanentStorage(String sourcePath) async => sourcePath;
  @override
  Future<void> deleteReceipt(String path) async {}
  @override
  Future<void> deleteAllReceipts() async {}
  @override
  Future<void> deleteOrphanReceipts(Set<String> activePaths) async {}
}

class _ControllableSpeech implements SpeechService {
  bool _listening = false;
  int cancelCalls = 0;
  Completer<void>? startGate;
  void Function(String)? onFinalCallback;

  @override
  bool get isListening => _listening;

  @override
  Future<SpeechError?> startListening({
    required void Function(String partialText) onPartial,
    required void Function(String finalText) onFinal,
    required void Function(SpeechError error) onError,
  }) async {
    onFinalCallback = onFinal;
    final gate = startGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    _listening = true;
    return null;
  }

  @override
  Future<void> stopListening() async {
    _listening = false;
  }

  @override
  Future<void> cancelListening() async {
    cancelCalls++;
    _listening = false;
  }
}

class _ShellVoiceEnv {
  final repos = FakeRepos();
  final gemini = _SpyGemini();
  final speech = _ControllableSpeech();
  late final txs = TransactionProvider(repos.txs);
  late final cats = CategoryProvider(repos.categories);
  late AssistantController ctrl;

  Future<void> init() async {
    await cats.load();
    final draftService = ExpenseDraftService(gemini);
    ctrl = AssistantController(
      chats: repos.chats,
      transactions: txs,
      categories: cats,
      draftService: draftService,
      receiptPipeline: ReceiptDraftPipeline(
        scanService: ReceiptScanService(
          picker: _StubPicker(),
          ocrEngine: _StubOcr(),
          storage: _StubStorage(),
        ),
        draftService: draftService,
      ),
      speechService: speech,
      now: () => DateTime(2026, 12, 8),
    );
    await ctrl.loadHistory();
  }

  void dispose() {
    ctrl.dispose();
    txs.dispose();
    cats.dispose();
  }
}

Future<void> _pumpShell(
  WidgetTester t,
  _ShellVoiceEnv env, {
  Size size = const Size(360, 800),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await initializeDateFormatting('tr_TR');
  Intl.defaultLocale = 'tr_TR';

  await t.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ChatMessageRepository>.value(value: env.repos.chats),
        ChangeNotifierProvider.value(value: env.txs),
        ChangeNotifierProvider.value(value: env.cats),
        ChangeNotifierProvider.value(value: env.ctrl),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AppShell(
          pages: [
            Center(child: Text('Ana Sayfa İçerik')),
            AssistantScreen(),
            Center(child: Text('İşlemler İçerik')),
            Center(child: Text('Raporlar İçerik')),
          ],
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets('dar ekranda başka sekmeye geçince açık mikrofon kapatılır', (
    t,
  ) async {
    final env = _ShellVoiceEnv();
    await t.runAsync(env.init);
    addTearDown(env.dispose);

    await _pumpShell(t, env);
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Sesli komut'));
    await t.pump();
    expect(env.ctrl.isListening, isTrue);
    expect(env.speech.isListening, isTrue);

    await t.tap(find.text('İşlemler'));
    await t.pumpAndSettle();

    expect(env.ctrl.isListening, isFalse);
    expect(env.speech.isListening, isFalse);
    expect(env.speech.cancelCalls, 1);

    // Eski oturumdan gecikmeli onFinal gelirse yoksayılmalı.
    env.speech.onFinalCallback?.call('Kahveye 95 lira');
    await t.pump();
    expect(env.gemini.callCount, 0);
    expect(env.ctrl.pendingDraft, isNull);
  });

  testWidgets(
    'geniş/yatay ekranda NavigationRail ile sekme değişince mikrofon kapatılır',
    (t) async {
      final env = _ShellVoiceEnv();
      await t.runAsync(env.init);
      addTearDown(env.dispose);

      await _pumpShell(t, env, size: const Size(800, 360));
      await t.tap(find.text('Asistan').first);
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Sesli komut'));
      await t.pump();
      expect(env.ctrl.isListening, isTrue);

      await t.tap(find.text('Raporlar'));
      await t.pumpAndSettle();

      expect(env.ctrl.isListening, isFalse);
      expect(env.speech.isListening, isFalse);
      expect(env.speech.cancelCalls, 1);
    },
  );

  testWidgets('mikrofon başlatılırken sekme değiştirilirse dinleme açılmaz', (
    t,
  ) async {
    final env = _ShellVoiceEnv();
    await t.runAsync(env.init);
    addTearDown(env.dispose);
    env.speech.startGate = Completer<void>();

    await _pumpShell(t, env);
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Sesli komut'));
    await t.pump();

    await t.tap(find.text('Ana Sayfa'));
    await t.pump();

    env.speech.startGate!.complete();
    await t.pumpAndSettle();

    expect(env.ctrl.isListening, isFalse);
    expect(env.speech.isListening, isFalse);
    expect(env.speech.cancelCalls, greaterThanOrEqualTo(1));
  });

  testWidgets(
    'Asistan sekmesindeyken ekran yan çevrilince mikrofon açık kalır',
    (t) async {
      final env = _ShellVoiceEnv();
      await t.runAsync(env.init);
      addTearDown(env.dispose);

      await _pumpShell(t, env, size: const Size(360, 800));
      await t.tap(find.text('Asistan').last);
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Sesli komut'));
      await t.pump();
      expect(env.ctrl.isListening, isTrue);

      // Telefon yan çevrilir (sekme hâlâ Asistan).
      t.view.physicalSize = const Size(800, 360);
      await t.pumpAndSettle();

      expect(env.ctrl.isListening, isTrue);
      expect(env.speech.cancelCalls, 0);
    },
  );

  testWidgets('uygulama arka plana alınınca açık mikrofon kapatılır', (
    t,
  ) async {
    final env = _ShellVoiceEnv();
    await t.runAsync(env.init);
    addTearDown(env.dispose);

    await _pumpShell(t, env);
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Sesli komut'));
    await t.pump();
    expect(env.ctrl.isListening, isTrue);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pumpAndSettle();

    expect(env.ctrl.isListening, isFalse);
    expect(env.speech.isListening, isFalse);
    expect(env.speech.cancelCalls, 1);
  });

  testWidgets('mikrofon kapalıyken sekme değişimi gereksiz cancel çağırmaz', (
    t,
  ) async {
    final env = _ShellVoiceEnv();
    await t.runAsync(env.init);
    addTearDown(env.dispose);

    await _pumpShell(t, env);
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Ana Sayfa'));
    await t.pumpAndSettle();

    expect(env.speech.cancelCalls, 0);
  });

  testWidgets('AppShell.selectTab ile sekme değişince de mikrofon kapatılır', (
    t,
  ) async {
    final env = _ShellVoiceEnv();
    await t.runAsync(env.init);
    addTearDown(env.dispose);

    await _pumpShell(t, env);
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Sesli komut'));
    await t.pump();
    expect(env.ctrl.isListening, isTrue);

    final ctx = t.element(find.byType(AssistantScreen));
    AppShell.selectTab(ctx, AppShell.transactionsTab);
    await t.pumpAndSettle();

    expect(env.ctrl.isListening, isFalse);
    expect(env.speech.isListening, isFalse);
    expect(env.speech.cancelCalls, 1);
  });
}
