import 'package:cepte_cuzdan/core/format/dates.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/ui/widgets/hero_card.dart';
import 'package:cepte_cuzdan/features/reports/report_screen.dart';
import 'package:cepte_cuzdan/features/settings/settings_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final today = DateTime.now();
final thisWeek = weekOf(today);
final lastWeekDay = thisWeek.start.subtract(const Duration(days: 3));

TransactionRecord tx(
  int amount,
  DateTime date, {
  int category = 1,
  String? merchant,
}) => TransactionRecord(
  type: TxType.expense,
  amount: amount,
  categoryId: category,
  date: date,
  merchant: merchant,
  source: TxSource.manual,
  createdAt: date,
);

void main() {
  testWidgets('Ayarlar düğmesi Ayarlar ekranını açar', (t) async {
    await pumpApp(t, const ReportScreen(), deps: TestDeps());
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Ayarlar'));
    await t.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('boş dönemde boş durum gösterir, grafik çizmez', (t) async {
    await pumpApp(t, const ReportScreen(), deps: TestDeps());
    await t.pumpAndSettle();
    expect(find.text('Bu dönemde harcama yok'), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('kategori dökümünde değişim rozetleri gösterir', (t) async {
    final d = TestDeps();
    await d.txs.add(
      tx(12000, thisWeek.start, merchant: 'Migros'),
    ); // Market bu hafta
    await d.txs.add(tx(10000, lastWeekDay)); // Market geçen hafta
    await d.txs.add(tx(5000, thisWeek.start, category: 2)); // Ulaşım yeni
    await pumpApp(t, const ReportScreen(), deps: d);
    await t.pumpAndSettle();

    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('▲ %20'), findsOneWidget);
    expect(find.text('Yeni'), findsOneWidget);
    expect(find.text('₺170,00'), findsWidgets); // toplam gider
    await t.scrollUntilVisible(find.text('Migros'), 200);
    expect(find.text('Migros'), findsOneWidget);
  });

  testWidgets(
    'Aylık seçilince ay etiketi gösterilir, ok ile önceki aya geçilir',
    (t) async {
      await pumpApp(t, const ReportScreen(), deps: TestDeps());
      await t.pumpAndSettle();
      await t.tap(find.text('Aylık'));
      await t.pumpAndSettle();
      expect(find.text(rangeLabelForTest(monthOf(today))), findsOneWidget);

      await t.tap(find.byKey(const Key('report-prev')));
      await t.pumpAndSettle();
      final prev = monthOf(DateTime(today.year, today.month - 1, 1));
      expect(find.text(rangeLabelForTest(prev)), findsOneWidget);
    },
  );
  group('yeni görünüm', () {
    testWidgets('toplam gider kahraman kartta', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(12000, today));
      await pumpApp(t, const ReportScreen(), deps: d);
      await t.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.text('Toplam gider'),
          matching: find.byType(HeroCard),
        ),
        findsOneWidget,
      );
    });

    testWidgets('çubuklar: bu dönem birincil, önceki %30, köşeler yuvarlak', (
      t,
    ) async {
      final d = TestDeps();
      await d.txs.add(tx(12000, today));
      await d.txs.add(tx(5000, lastWeekDay));
      await pumpApp(t, const ReportScreen(), deps: d);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byType(BarChart),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      final primary = Theme.of(t.element(find.byType(BarChart)))
          .colorScheme
          .primary;
      final rods = t
          .widget<BarChart>(find.byType(BarChart))
          .data
          .barGroups
          .first
          .barRods;
      expect(rods[0].color, primary.withValues(alpha: 0.3)); // önceki
      expect(rods[1].color, primary); // bu dönem
      for (final r in rods) {
        expect(r.borderRadius, isNot(BorderRadius.zero));
        expect(r.borderRadius, isNotNull);
      }
    });
  });
}

/// Ay etiketi: "Kasım 2026".
String rangeLabelForTest(DateRange r) {
  const months = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];
  return '${months[r.start.month - 1]} ${r.start.year}';
}
