// Asistan ekranı, onay kartı, ses/hata bantları, kamera alt sayfası ve
// taslak düzenleme alt sayfası: beş ekran durumu (testScreens) ve
// erişilebilirlik kontrolleri (dokunma alanı, etiket, açık/koyu kontrast,
// ekran okuyucu sözlü tutarları).
import 'dart:io';

import 'package:cepte_cuzdan/app/shell.dart';
import 'package:cepte_cuzdan/core/format/money.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/repositories/chat_message_repository.dart';
import 'package:cepte_cuzdan/core/ui/widgets/amount_text.dart';
import 'package:cepte_cuzdan/core/ui/widgets/app_card.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/parsed_expense_draft.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/ocr_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/query/budget_query_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/speech/speech_service.dart';
import 'package:cepte_cuzdan/features/assistant/state/assistant_controller.dart';
import 'package:cepte_cuzdan/features/assistant/ui/assistant_screen.dart';
import 'package:cepte_cuzdan/features/assistant/ui/confirmation_card.dart';
import 'package:cepte_cuzdan/features/assistant/ui/draft_edit_sheet.dart';
import 'package:cepte_cuzdan/features/transactions/category_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../helpers/pump_app.dart';

const _receiptDraftJson = '''
{
  "type": "expense",
  "amount": 320.00,
  "merchant": "Migros Ataşehir Şubesi",
  "date": "2026-11-26",
  "category": "Bilinmeyen",
  "items": [
    {"name": "Süt 1L", "quantity": 2, "price": 70.00},
    {"name": "Beyaz Peynir", "quantity": 1, "price": 250.00}
  ]
}
''';

class _FakeGemini implements GeminiClient {
  String response = _receiptDraftJson;
  Object? error;

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async {
    if (error case final e?) throw e;
    return response;
  }
}

class _FakePicker implements ReceiptImagePicker {
  @override
  Future<String?> pickImage(ReceiptImageSource source) async => null;
}

class _FakeOcr implements TextOcrEngine {
  @override
  Future<String> recognizeText(String imagePath) async => '';
}

class _FakeStorage implements ReceiptImageStorage {
  @override
  Future<String> copyToPermanentStorage(String sourcePath) async => sourcePath;
  @override
  Future<void> deleteReceipt(String path) async {}
  @override
  Future<void> deleteAllReceipts() async {}
  @override
  Future<void> deleteOrphanReceipts(Set<String> activePaths) async {}
}

class _FakeSpeech implements SpeechService {
  bool _listening = false;
  void Function(String)? _onPartial;

  @override
  bool get isListening => _listening;

  @override
  Future<SpeechError?> startListening({
    required void Function(String partialText) onPartial,
    required void Function(String finalText) onFinal,
    required void Function(SpeechError error) onError,
  }) async {
    _listening = true;
    _onPartial = onPartial;
    return null;
  }

  void emitPartial(String text) => _onPartial?.call(text);

  @override
  Future<void> stopListening() async {
    _listening = false;
  }

  @override
  Future<void> cancelListening() async {
    _listening = false;
  }
}

class _AssistantHarness {
  _AssistantHarness({bool withVoice = true})
    : speech = withVoice ? _FakeSpeech() : null;

  final deps = TestDeps();
  final gemini = _FakeGemini();
  final _FakeSpeech? speech;
  late AssistantController controller;

  Widget wrap(Widget child) {
    return Builder(
      builder: (context) {
        final draftService = ExpenseDraftService(gemini);
        controller = AssistantController(
          chats: context.read<ChatMessageRepository>(),
          transactions: context.read<TransactionProvider>(),
          categories: context.read<CategoryProvider>(),
          draftService: draftService,
          receiptPipeline: ReceiptDraftPipeline(
            scanService: ReceiptScanService(
              picker: _FakePicker(),
              ocrEngine: _FakeOcr(),
              storage: _FakeStorage(),
            ),
            draftService: draftService,
          ),
          speechService: speech,
          budgetQueryService: BudgetQueryService(
            transactions: deps.txs,
            categories: deps.categories,
          ),
          now: () => DateTime(2026, 11, 26),
        )..loadHistory();
        return ChangeNotifierProvider<AssistantController>.value(
          value: controller,
          child: child,
        );
      },
    );
  }
}

Future<void> _pumpAssistant(
  WidgetTester t,
  _AssistantHarness h, {
  ScreenCase screen = ScreenCase.phone,
  ThemeMode themeMode = ThemeMode.light,
  bool inShell = false,
}) async {
  final child = inShell
      ? const AppShell(
          pages: [
            SizedBox.expand(),
            AssistantScreen(),
            SizedBox.expand(),
            SizedBox.expand(),
          ],
        )
      : const AssistantScreen();
  await pumpApp(
    t,
    h.wrap(child),
    deps: h.deps,
    screen: screen,
    themeMode: themeMode,
  );
  await t.pumpAndSettle();
  if (inShell) {
    await t.tap(find.text('Asistan').last);
    await t.pumpAndSettle();
  }
}

PendingDraft _samplePending({
  TxType type = TxType.expense,
  double amountTl = 320.0,
  bool isSaved = false,
  bool usedDefaultDate = true,
  bool usedFallbackCategory = true,
}) {
  return PendingDraft(
    draftId: 'draft-a11y',
    isSaved: isSaved,
    draft: ParsedExpenseDraft(
      type: type,
      amountTl: amountTl,
      merchant: 'Migros',
      date: DateTime(2026, 11, 26),
      categoryName: type == TxType.income ? 'Maaş' : 'Market',
      source: TxSource.receipt,
      usedDefaultDate: usedDefaultDate,
      usedFallbackCategory: usedFallbackCategory,
      items: type == TxType.expense
          ? const [
              ParsedReceiptItem(name: 'Süt 1L', quantity: 2, priceTl: 70.0),
              ParsedReceiptItem(
                name: 'Beyaz Peynir',
                quantity: 1,
                priceTl: 250.0,
              ),
            ]
          : const [],
    ),
  );
}

void main() {
  group('Asistan beş ekran durumu (testScreens)', () {
    testScreens('boş Asistan ekranı taşmaz ve çentik altında kalmaz', (
      t,
      screen,
    ) async {
      final h = _AssistantHarness();
      await _pumpAssistant(t, h, screen: screen, inShell: true);
      expect(t.takeException(), isNull);
      expect(find.byTooltip('Fiş fotoğrafı ekle'), findsOneWidget);
      expect(find.byTooltip('Sesli komut'), findsOneWidget);
      expect(find.byTooltip('Gönder'), findsOneWidget);
      // Yatayda sol çentik (32 dp) altında giriş çubuğu düğmesi kalmamalı.
      if (screen.padding.left > 0) {
        final cameraLeft = t
            .getTopLeft(find.byTooltip('Fiş fotoğrafı ekle'))
            .dx;
        expect(cameraLeft, greaterThanOrEqualTo(screen.padding.left));
      }
    });

    testScreens('sohbet + onay kartı + hata bandı taşmaz', (t, screen) async {
      final h = _AssistantHarness();
      await _pumpAssistant(t, h, screen: screen, inShell: true);
      await h.controller.sendText('Migros 320 TL');
      h.gemini.error = const SocketException('No internet');
      await h.controller.sendText('Kahve 90 TL');
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.text('Manuel ekle').hitTestable(), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testScreens('ses dinleme bandı taşmaz', (t, screen) async {
      final h = _AssistantHarness();
      await _pumpAssistant(t, h, screen: screen, inShell: true);
      await h.controller.toggleVoiceInput();
      h.speech!.emitPartial('Markete yüz elli lira verdim bugün');
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.text('Bitir'), findsOneWidget);
      expect(find.byTooltip('Dinlemeyi iptal et'), findsOneWidget);
    });

    testScreens('kamera/galeri alt sayfası taşmaz', (t, screen) async {
      final h = _AssistantHarness();
      await _pumpAssistant(t, h, screen: screen, inShell: true);
      await t.tap(find.byTooltip('Fiş fotoğrafı ekle'));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.text('Kamera ile çek'), findsOneWidget);
      expect(find.text('Galeriden seç'), findsOneWidget);
    });

    testScreens('taslak düzenleme alt sayfası taşmaz', (t, screen) async {
      final h = _AssistantHarness();
      await _pumpAssistant(t, h, screen: screen);
      await h.controller.sendText('Migros 320 TL');
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Düzenle'));
      await t.tap(find.text('Düzenle'));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.text('Taslağı düzenle'), findsOneWidget);
      // Gider → Gelir geçişinde kategori açılır menüsü çökmemeli.
      await t.tap(find.text('Gelir'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  group(
    'Asistan erişilebilirlik (dokunma alanı, etiket, açık/koyu kontrast)',
    () {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final label = mode == ThemeMode.light ? 'açık' : 'koyu';

        testWidgets('boş ekran: a11y + kontrast ($label tema)', (t) async {
          final h = _AssistantHarness();
          final sem = t.ensureSemantics();
          await _pumpAssistant(t, h, themeMode: mode);
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(t, meetsGuideline(textContrastGuideline));
          sem.dispose();
        });

        testWidgets(
          'sohbet + onay kartı + hata bandı: a11y + kontrast ($label tema)',
          (t) async {
            final h = _AssistantHarness();
            final sem = t.ensureSemantics();
            await _pumpAssistant(t, h, themeMode: mode);
            await h.controller.sendText('Migros 320 TL');
            h.gemini.error = const SocketException('No internet');
            await h.controller.sendText('Kahve 90 TL');
            await t.pumpAndSettle();

            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(t, meetsGuideline(textContrastGuideline));
            sem.dispose();
          },
        );

        testWidgets('kaydedildi onay kartı: a11y + kontrast ($label tema)', (
          t,
        ) async {
          final h = _AssistantHarness();
          final sem = t.ensureSemantics();
          await _pumpAssistant(t, h, themeMode: mode);
          await h.controller.sendText('Migros 320 TL');
          await h.controller.confirmAndSavePendingDraft();
          await t.pumpAndSettle();

          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(t, meetsGuideline(textContrastGuideline));
          sem.dispose();
        });

        testWidgets('ses dinleme bandı: a11y + kontrast ($label tema)', (
          t,
        ) async {
          final h = _AssistantHarness();
          final sem = t.ensureSemantics();
          await _pumpAssistant(t, h, themeMode: mode);
          await h.controller.toggleVoiceInput();
          h.speech!.emitPartial('Taksiye yüz elli lira');
          await t.pumpAndSettle();

          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(t, meetsGuideline(textContrastGuideline));
          sem.dispose();
        });

        testWidgets(
          'kamera/galeri alt sayfası: a11y + kontrast ($label tema)',
          (t) async {
            final h = _AssistantHarness();
            final sem = t.ensureSemantics();
            await _pumpAssistant(t, h, themeMode: mode);
            await t.tap(find.byTooltip('Fiş fotoğrafı ekle'));
            await t.pumpAndSettle();

            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(t, meetsGuideline(textContrastGuideline));
            sem.dispose();
          },
        );

        testWidgets(
          'taslak düzenleme alt sayfası: a11y + kontrast ($label tema)',
          (t) async {
            final sem = t.ensureSemantics();
            await pumpApp(
              t,
              Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () => showDraftEditSheet(
                      context,
                      initial: _samplePending().draft,
                      categoriesByType: const {
                        TxType.expense: ['Market', 'Ulaşım', 'Diğer'],
                        TxType.income: ['Maaş', 'Diğer'],
                      },
                    ),
                    child: const Text('Aç'),
                  ),
                ),
              ),
              themeMode: mode,
            );
            await t.tap(find.text('Aç'));
            await t.pumpAndSettle();

            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(t, meetsGuideline(textContrastGuideline));
            sem.dispose();
          },
        );
      }
    },
  );

  group('Onay kartı modern görünüm (AppCard) ve ekran okuyucu tutarları', () {
    testWidgets(
      'AppCard kullanır ve gider/kalem tutarlarını AmountText ile okutur',
      (t) async {
        final sem = t.ensureSemantics();
        await pumpApp(
          t,
          ConfirmationCard(
            pending: _samplePending(type: TxType.expense, amountTl: 320.0),
            isSaving: false,
            onSave: () {},
            onEdit: () {},
            onCancel: () {},
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(AppCard), findsOneWidget);
        expect(find.byType(AmountText), findsNWidgets(3));
        expect(find.bySemanticsLabel('320,00 lira gider'), findsOneWidget);
        expect(find.bySemanticsLabel('70,00 lira'), findsOneWidget);
        expect(find.bySemanticsLabel('250,00 lira'), findsOneWidget);
        sem.dispose();
      },
    );

    testWidgets('gelir tutarını sözlü ve CurrencyStyle.code ile gösterir', (
      t,
    ) async {
      final sem = t.ensureSemantics();
      await pumpApp(
        t,
        ConfirmationCard(
          pending: _samplePending(type: TxType.income, amountTl: 5000.0),
          isSaving: false,
          currencyStyle: CurrencyStyle.code,
          onSave: () {},
          onEdit: () {},
          onCancel: () {},
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('+5.000,00 TL'), findsOneWidget);
      expect(find.bySemanticsLabel('5.000,00 lira gelir'), findsOneWidget);
      sem.dispose();
    });

    testWidgets('DraftEditSheet eski tarihli taslakta tarih seçicide çökmez', (
      t,
    ) async {
      final oldDraft = ParsedExpenseDraft(
        type: TxType.expense,
        amountTl: 50.0,
        merchant: 'Eski Market',
        date: DateTime(2015, 3, 1),
        categoryName: 'Market',
        source: TxSource.chat,
        items: const [],
        usedDefaultDate: false,
        usedFallbackCategory: false,
      );
      await pumpApp(
        t,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showDraftEditSheet(
                context,
                initial: oldDraft,
                categoriesByType: const {
                  TxType.expense: ['Market', 'Diğer'],
                  TxType.income: ['Maaş', 'Diğer'],
                },
              ),
              child: const Text('Aç'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Aç'));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Tarih: 2015-03-01'));
      await t.tap(find.text('Tarih: 2015-03-01'));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });
  });
}
