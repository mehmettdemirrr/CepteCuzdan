import 'package:cepte_cuzdan/core/format/dates.dart';
import 'package:cepte_cuzdan/core/models/budget.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/features/dashboard/dashboard_screen.dart';
import 'package:cepte_cuzdan/features/settings/budget_settings_screen.dart';
import 'package:cepte_cuzdan/core/ui/widgets/app_card.dart';
import 'package:cepte_cuzdan/core/ui/widgets/hero_card.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final now = DateTime.now();

TransactionRecord tx(
  int amount, {
  int category = 1,
  TxType type = TxType.expense,
  String? merchant,
}) => TransactionRecord(
  type: type,
  amount: amount,
  categoryId: category,
  date: now,
  merchant: merchant,
  source: TxSource.manual,
  createdAt: now,
);

void main() {
  testWidgets('bütçe yoksa Bütçe belirle düğmesi limit ekranını açar', (
    t,
  ) async {
    await pumpApp(t, const DashboardScreen(), deps: TestDeps());
    await t.pumpAndSettle();
    await t.tap(find.text('Bütçe belirle'));
    await t.pumpAndSettle();
    expect(find.byType(BudgetSettingsScreen), findsOneWidget);
  });

  testWidgets("Bütçe belirle ile kaydedince Özet'e dönülür", (t) async {
    final d = TestDeps();
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();
    await t.tap(find.text('Bütçe belirle'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('budget-overall')), '5000');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.byType(BudgetSettingsScreen), findsNothing);
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Bütçe tanımlanmadı'), findsNothing);
  });

  testWidgets('boş veride çökmez ve boş durumları gösterir', (t) async {
    await pumpApp(t, const DashboardScreen(), deps: TestDeps());
    await t.pumpAndSettle();
    expect(find.text('Bu ay henüz harcama yok'), findsOneWidget);
    expect(find.text('Bütçe tanımlanmadı'), findsOneWidget);
    expect(find.byType(PieChart), findsNothing);
    expect(find.text('Henüz işlem yok'), findsOneWidget);
  });

  testWidgets('kartlar ayın toplamlarını ve kalan bütçeyi gösterir', (t) async {
    final d = TestDeps();
    await d.txs.add(tx(500000, category: 8, type: TxType.income));
    await d.txs.add(tx(32000, merchant: 'Migros'));
    await d.txs.add(tx(30000, category: 2, merchant: 'Taksi'));
    await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();

    expect(find.text('₺5.000,00'), findsOneWidget); // gelir
    expect(find.text('₺620,00'), findsWidgets); // gider (kart + pasta toplamı)
    expect(find.text('₺380,00'), findsOneWidget); // kalan
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.text('Gelirinin %12 kadarını harcadın'), findsOneWidget);
    // Durum çubuğu payıyla son işlemler ilk ekranın altında kalır.
    await t.scrollUntilVisible(find.text('Migros'), 200);
    expect(find.text('Migros'), findsOneWidget);
  });

  testWidgets('bütçe aşılınca kalan eksi gösterilir', (t) async {
    final d = TestDeps();
    await d.txs.add(tx(150000));
    await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();
    expect(find.text('-₺500,00'), findsOneWidget);
  });

  testWidgets('limitine yaklaşan ve aşan kategoriler için rozet gösterir', (
    t,
  ) async {
    final d = TestDeps();
    await d.txs.add(tx(9000)); // Market
    await d.txs.add(tx(12000, category: 2)); // Ulaşım
    await d.txs.add(tx(1000, category: 3)); // Faturalar
    final month = monthKey(now);
    await d.budgets.upsert(
      Budget(categoryId: 1, month: month, limitAmount: 10000),
    );
    await d.budgets.upsert(
      Budget(categoryId: 2, month: month, limitAmount: 10000),
    );
    await d.budgets.upsert(
      Budget(categoryId: 3, month: month, limitAmount: 10000),
    );
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();

    expect(find.text('Market %90'), findsOneWidget);
    expect(find.text('Ulaşım aşıldı'), findsOneWidget);
    expect(find.textContaining('Faturalar %'), findsNothing);
  });

  group('yeni görünüm', () {
    testWidgets('kalan bütçe gradyanlı kahraman kartta', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(32000));
      await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
      await pumpApp(t, const DashboardScreen(), deps: d);
      await t.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.text('Kalan Bütçe'),
          matching: find.byType(HeroCard),
        ),
        findsOneWidget,
      );
      expect(find.text('₺320,00 harcandı'), findsOneWidget);
      expect(find.text('₺1.000,00 bütçe'), findsOneWidget);
    });

    testWidgets('bütçe yokken de kahraman kart ve Bütçe belirle', (t) async {
      await pumpApp(t, const DashboardScreen(), deps: TestDeps());
      await t.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.text('Bütçe belirle'),
          matching: find.byType(HeroCard),
        ),
        findsOneWidget,
      );
    });

    testWidgets('kahraman kart bütçe aşılınca beyaz tutar ve uyarı', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(150000));
      await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
      await pumpApp(t, const DashboardScreen(), deps: d);
      await t.pumpAndSettle();
      expect(find.text('Bütçe aşıldı'), findsOneWidget);
      expect(t.widget<Text>(find.text('-₺500,00')).style?.color, Colors.white);
    });

    testWidgets('son işlemler her satır ayrı kart', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(1000, merchant: 'A'));
      await d.txs.add(tx(2000, merchant: 'B'));
      await d.txs.add(tx(3000, merchant: 'C'));
      await pumpApp(t, const DashboardScreen(), deps: d);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const Key('recent-card')), 200);
      expect(
        find.descendant(
          of: find.byKey(const Key('recent-card')),
          matching: find.byType(AppCard),
        ),
        findsNWidgets(3),
      );
      // Kart içinde kart olmasın: satır kartlarının üstünde başka AppCard yok.
      expect(
        find.ancestor(
          of: find.byKey(const Key('recent-card')),
          matching: find.byType(AppCard),
        ),
        findsNothing,
      );
    });
  });

  testWidgets('kahraman karttaki tüm yazılar tam opak beyaz', (t) async {
    final d = TestDeps();
    await d.txs.add(tx(150000));
    await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();
    final texts = find.descendant(
      of: find.byType(HeroCard),
      matching: find.byType(RichText),
    );
    expect(texts, findsWidgets);
    for (final e in texts.evaluate()) {
      final color = (e.widget as RichText).text.style?.color;
      expect(
        color,
        Colors.white,
        reason: (e.widget as RichText).text.toPlainText(),
      );
    }
  });

  testWidgets('aşağı kaydırıp dönünce kahraman kart yeniden oynamaz', (
    t,
  ) async {
    final d = TestDeps();
    for (var i = 0; i < 5; i++) {
      await d.txs.add(tx(1000 + i, merchant: 'M$i'));
    }
    await d.txs.add(tx(500000, category: 8, type: TxType.income));
    await d.budgets.upsert(Budget(month: monthKey(now), limitAmount: 100000));
    await pumpApp(t, const DashboardScreen(), deps: d);
    await t.pumpAndSettle();
    final list = find.byType(Scrollable).first;
    await t.drag(list, const Offset(0, -3000));
    await t.pumpAndSettle();
    await t.drag(list, const Offset(0, 3000));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    final fade = t.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(HeroCard),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, 1);
    expect(find.text('₺949,90'), findsOneWidget); // 1.000 - 50,10 harcama
  });
}
