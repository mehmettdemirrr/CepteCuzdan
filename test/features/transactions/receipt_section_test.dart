import 'dart:convert';
import 'dart:io';

import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/receipt_item.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/features/transactions/receipt_section.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fakes/failing_transaction_repository.dart';
import '../../helpers/pump_app.dart';

const _items = [
  ReceiptItem(name: 'Süt 1L', quantity: 2, price: 7000),
  ReceiptItem(name: 'Domates', quantity: 1.5, price: 9000),
  ReceiptItem(name: 'Ekmek', price: 1500),
];

/// 1×1 saydam PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

TransactionRecord _tx({
  int? id,
  TxSource source = TxSource.receipt,
  String? receiptPath,
}) => TransactionRecord(
  id: id,
  type: TxType.expense,
  amount: 17500,
  categoryId: 1,
  date: DateTime(2026, 12, 8),
  merchant: 'Migros',
  source: source,
  receiptPath: receiptPath,
  createdAt: DateTime(2026, 12, 8, 14),
);

Future<TestDeps> _open(
  WidgetTester t, {
  List<ReceiptItem> items = _items,
  TxSource source = TxSource.receipt,
  String? receiptPath,
  ScreenCase screen = ScreenCase.phone,
  ThemeMode themeMode = ThemeMode.light,
}) async {
  final d = TestDeps();
  final id = await d.txs.add(
    _tx(source: source, receiptPath: receiptPath),
    items: items,
  );
  await pumpApp(
    t,
    TransactionFormScreen(initial: (await d.txs.getById(id))!),
    deps: d,
    screen: screen,
    themeMode: themeMode,
  );
  await t.pumpAndSettle();
  return d;
}

Future<void> _scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 120, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
}

/// Gerçek dosya okuması sahte zamanda bitmez.
Future<void> _loadImage(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
}

void main() {
  testScreens('kayıtlı fişin kalemleri görünür', (t, screen) async {
    await _open(t, receiptPath: '/fis.jpg', screen: screen);
    await _scrollTo(t, find.text('Ürün kalemleri (3)'));
    await _scrollTo(t, find.text('Süt 1L'));
    expect(find.text('2 × ₺35,00'), findsOneWidget);
    expect(find.text('₺70,00'), findsOneWidget);
    await _scrollTo(t, find.text('Domates'));
    expect(find.text('1,5 × ₺60,00'), findsOneWidget);
    await _scrollTo(t, find.text('Ekmek'));
    expect(find.text('₺15,00'), findsOneWidget);
    expect(find.textContaining('1 × '), findsNothing);
    await _scrollTo(t, find.text('Fiş fotoğrafını göster'));
  });

  testWidgets('sohbetten gelen kalemli kayıtta da görünür, fotoğraf yoktur', (
    t,
  ) async {
    await _open(t, source: TxSource.chat);
    await _scrollTo(t, find.text('Ürün kalemleri (3)'));
    expect(find.text('Fiş fotoğrafını göster'), findsNothing);
  });

  testWidgets('kalemsiz ve fotoğrafsız kayıtta bölüm çıkmaz', (t) async {
    await _open(t, items: const [], source: TxSource.voice);
    expect(find.textContaining('Ürün kalemleri'), findsNothing);
    expect(find.text('Fiş fotoğrafını göster'), findsNothing);
  });

  testWidgets('kalemsiz fişte yalnızca fotoğraf düğmesi çıkar', (t) async {
    await _open(t, items: const [], receiptPath: '/fis.jpg');
    await _scrollTo(t, find.text('Fiş fotoğrafını göster'));
    expect(find.textContaining('Ürün kalemleri'), findsNothing);
  });

  testWidgets('yeni ve elle girilen işlemde bölüm yoktur', (t) async {
    await pumpApp(t, const TransactionFormScreen(), deps: TestDeps());
    expect(find.byType(ReceiptSection), findsNothing);
    await _open(t, items: const [], source: TxSource.manual);
    expect(find.byType(ReceiptSection), findsNothing);
  });

  testWidgets('kaydetmek kalemleri değiştirmez', (t) async {
    final d = await _open(t);
    await t.enterText(find.byKey(const Key('note-field')), 'haftalık');
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    final tx = d.txs.records.single;
    expect(tx.note, 'haftalık');
    expect(await d.txs.itemsOf(tx.id!), hasLength(3));
  });

  testWidgets('kalemler okunamazsa form çalışır, Tekrar dene çıkar', (t) async {
    final repo = _FlakyItems();
    final d = TestDeps(txsOverride: repo);
    await pumpApp(
      t,
      TransactionFormScreen(initial: _tx(id: 1, receiptPath: '/fis.jpg')),
      deps: d,
    );
    await t.pumpAndSettle();
    await _scrollTo(t, find.text('Ürün kalemleri yüklenemedi'));
    await _scrollTo(t, find.text('Fiş fotoğrafını göster'));
    expect(find.text('Migros'), findsOneWidget);

    repo.fail = false;
    await t.tap(find.text('Tekrar dene'));
    await t.pumpAndSettle();
    expect(find.text('Ürün kalemleri (3)'), findsOneWidget);
    expect(find.text('Ürün kalemleri yüklenemedi'), findsNothing);
  });

  testWidgets('fotoğraf tam ekran açılır; geri dönünce form değerleri durur', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('fis');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/fis.png')..writeAsBytesSync(_png);
    await _open(t, receiptPath: file.path);
    await t.enterText(find.byKey(const Key('note-field')), 'haftalık');
    await _scrollTo(t, find.text('Fiş fotoğrafını göster'));
    await t.tap(find.text('Fiş fotoğrafını göster'));
    await t.pumpAndSettle();
    await _loadImage(t);

    expect(find.text('Fiş fotoğrafı'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    expect(find.text('Fiş fotoğrafı bulunamadı'), findsNothing);

    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('haftalık'), findsOneWidget);
  });

  testScreens('silinmiş fotoğraf için açıklama gösterilir', (t, screen) async {
    await pumpApp(
      t,
      const ReceiptPhotoScreen(path: '/olmayan/fis.jpg'),
      screen: screen,
    );
    await _loadImage(t);
    expect(find.text('Fiş fotoğrafı bulunamadı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('erişilebilirlik (${mode.name})', (t) async {
      final h = t.ensureSemantics();
      await _open(t, receiptPath: '/fis.jpg', themeMode: mode);
      await _scrollTo(t, find.text('Fiş fotoğrafını göster'));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      // Satır tek parça okunur; "₺" ve "×" kelimeyle söylenir.
      expect(
        find.bySemanticsLabel('Süt 1L\n2 çarpı 35,00 lira\n70,00 lira'),
        findsOneWidget,
      );
      h.dispose();
    });
  }
}

class _FlakyItems extends FailingTransactionRepository {
  bool fail = true;

  @override
  Future<List<ReceiptItem>> itemsOf(int transactionId) =>
      fail ? super.itemsOf(transactionId) : Future.value(_items);
}
