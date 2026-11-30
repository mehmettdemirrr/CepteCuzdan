// Kilometre taşı 1 · uçtan uca fiş kaydı:
// Fiş tarama → onay kartı → TransactionProvider.add →
//   1. İşlemler'de "Fiş" (receipt) kaynağı ve fiş kalemleri DB'de kayıtlı,
//   2. Ana Sayfa hemen güncellenir (kalan bütçe & son işlemler),
//   3. Bütçe uyarısı (%80+) hemen tetiklenir.
import 'package:cepte_cuzdan/app/shell.dart';
import 'package:cepte_cuzdan/core/format/dates.dart';
import 'package:cepte_cuzdan/core/models/budget.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/repositories/chat_message_repository.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/ocr_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/query/budget_query_service.dart';
import 'package:cepte_cuzdan/features/assistant/state/assistant_controller.dart';
import 'package:cepte_cuzdan/features/assistant/ui/assistant_screen.dart';
import 'package:cepte_cuzdan/features/dashboard/dashboard_screen.dart';
import 'package:cepte_cuzdan/features/reports/report_screen.dart';
import 'package:cepte_cuzdan/features/transactions/category_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transactions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../helpers/pump_app.dart';

class _ReceiptGemini implements GeminiClient {
  _ReceiptGemini(this.dateIso);

  final String dateIso;

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async =>
      '''
{
  "type": "expense",
  "amount": 320.00,
  "merchant": "Migros",
  "date": "$dateIso",
  "category": "Market",
  "items": [
    {"name": "Süt 1L", "quantity": 2, "price": 70.00},
    {"name": "Peynir", "quantity": 1, "price": 250.00}
  ]
}
''';
}

class _ReceiptPicker implements ReceiptImagePicker {
  @override
  Future<String?> pickImage(ReceiptImageSource source) async => '/tmp/fis.jpg';
}

class _ReceiptOcr implements TextOcrEngine {
  @override
  Future<String> recognizeText(String imagePath) async =>
      'MIGROS\nSUT 1L x2 70,00\nPEYNIR 250,00\nTOPLAM 320,00';
}

class _ReceiptStorage implements ReceiptImageStorage {
  @override
  Future<String> copyToPermanentStorage(String sourcePath) async =>
      '/app/receipts/migros_01.jpg';
  @override
  Future<void> deleteReceipt(String path) async {}
  @override
  Future<void> deleteAllReceipts() async {}
  @override
  Future<void> deleteOrphanReceipts(Set<String> activePaths) async {}
}

void main() {
  testWidgets(
    'fişten uçtan uca kayıt: onay kartı → TransactionProvider.add → Ana Sayfa, İşlemler ve bütçe bildirimi güncellenir',
    (t) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final deps = TestDeps();
      // Genel bütçe 350 TL → 320 TL fiş kaydı %91 ile %80 uyarısını tetikler.
      await deps.budgets.upsert(
        Budget(month: monthKey(today), limitAmount: 35000),
      );

      final draftService = ExpenseDraftService(_ReceiptGemini(toDbDate(today)));

      await pumpApp(
        t,
        Builder(
          builder: (context) => ChangeNotifierProvider<AssistantController>(
            create: (_) => AssistantController(
              chats: context.read<ChatMessageRepository>(),
              transactions: context.read<TransactionProvider>(),
              categories: context.read<CategoryProvider>(),
              draftService: draftService,
              receiptPipeline: ReceiptDraftPipeline(
                scanService: ReceiptScanService(
                  picker: _ReceiptPicker(),
                  ocrEngine: _ReceiptOcr(),
                  storage: _ReceiptStorage(),
                ),
                draftService: draftService,
              ),
              budgetQueryService: BudgetQueryService(
                transactions: deps.txs,
                categories: deps.categories,
              ),
              now: () => today,
            )..loadHistory(),
            child: const AppShell(
              pages: [
                DashboardScreen(),
                AssistantScreen(),
                TransactionsScreen(),
                ReportScreen(),
              ],
            ),
          ),
        ),
        deps: deps,
      );
      await t.pumpAndSettle();

      // Başlangıçta hiç işlem yok ve bütçe bildirimi gitmedi.
      expect(await deps.txs.query(), isEmpty);
      expect(deps.notifier.shown, isEmpty);

      // 1. Asistan sekmesine geç ve kameradan fiş tara.
      await t.tap(find.text('Asistan'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Fiş fotoğrafı ekle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Kamera ile çek'));
      await t.pumpAndSettle();

      // Onay öncesi veritabanına yazılmaz; kartta Fiş ve kalemler görünür.
      expect(await deps.txs.query(), isEmpty);
      expect(find.textContaining('Onay bekleyen Gider (Fiş)'), findsOneWidget);
      expect(find.textContaining('Süt 1L'), findsOneWidget);
      expect(find.textContaining('Peynir'), findsOneWidget);

      // 2. Kaydet'e dokun → TransactionProvider.add üzerinden yazılır.
      await t.ensureVisible(find.text('Kaydet'));
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();

      expect(find.text('Kaydedildi'), findsOneWidget);
      expect(find.text('İşlem kaydedildi.'), findsOneWidget);

      // DB'de receipt kaynağı, fiş görseli ve 2 fiş kalemi kayıtlı.
      final allTxs = await deps.txs.query();
      expect(allTxs, hasLength(1));
      final savedTx = allTxs.single;
      expect(savedTx.source, TxSource.receipt);
      expect(savedTx.amount, 32000);
      expect(savedTx.merchant, 'Migros');
      expect(savedTx.receiptPath, '/app/receipts/migros_01.jpg');

      final items = await deps.txs.itemsOf(savedTx.id!);
      expect(items, hasLength(2));
      expect(items.map((i) => i.name), ['Süt 1L', 'Peynir']);
      expect(items.map((i) => i.price), [7000, 25000]);

      // Bütçe %80+ uyarısı hemen tetiklendi.
      expect(deps.notifier.shown, isNotEmpty);

      // SnackBar'ın kapanmasını bekle (pumpApp'in dış Scaffold'u NavigationBar'ı
      // örttüğü için); sonra Ana Sayfa sekmesine geç.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();

      // 3. Ana Sayfa sekmesi hemen güncellenmiş olmalı (₺30,00 kalan, Migros son işlemlerde).
      await t.tap(find.text('Ana Sayfa'));
      await t.pumpAndSettle();
      expect(find.textContaining('30,00'), findsWidgets);
      expect(find.text('Migros'), findsWidgets);

      // 4. İşlemler sekmesinde "Fiş" kaynağı ile görünmeli.
      await t.tap(find.text('İşlemler'));
      await t.pumpAndSettle();
      expect(find.text('Migros'), findsWidgets);
      expect(find.textContaining('Fiş'), findsWidgets);
    },
  );
}
