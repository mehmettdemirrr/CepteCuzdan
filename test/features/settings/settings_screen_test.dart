import 'dart:async';

import 'package:cepte_cuzdan/core/models/budget.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/repositories/budget_repository.dart';
import 'package:cepte_cuzdan/core/ui/widgets/amount_text.dart';
import 'package:cepte_cuzdan/core/ui/widgets/app_card.dart';
import 'package:cepte_cuzdan/features/settings/budget_settings_screen.dart';
import 'package:cepte_cuzdan/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_app.dart';

final now = DateTime.now();
String get thisMonth => '${now.year}-${now.month.toString().padLeft(2, '0')}';

TransactionRecord tx(int amount) => TransactionRecord(
  type: TxType.expense,
  amount: amount,
  categoryId: 1,
  date: now,
  source: TxSource.manual,
  createdAt: now,
);

/// [fail] iken okuma hata verir; [write] verilirse yazma onu bekler.
class _FlakyBudgets implements BudgetRepository {
  bool fail = true;
  Completer<void>? write;

  @override
  Future<List<Budget>> forMonth(String month) async => fail
      ? throw StateError('okunamadı')
      : [Budget(id: 1, month: month, limitAmount: 75000)];
  @override
  Future<void> upsert(Budget b) async => write?.future;
  @override
  Future<void> delete(int id) async {}
}

void main() {
  group('Ayarlar', () {
    testWidgets('Koyu tema seçimi kaydedilir', (t) async {
      await pumpApp(t, const SettingsScreen(), deps: TestDeps());
      await t.tap(find.text('Koyu'));
      await t.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), 'dark');
    });

    testWidgets('para birimi görünümü tutarlara yansır', (t) async {
      await pumpApp(t, const SettingsScreen(), deps: TestDeps());
      await t.tap(find.text('1.234,50 TL'));
      await t.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('currency_style'), 'code');
    });

    testWidgets('Vazgeç denince veriler silinmez', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(5000));
      await pumpApp(t, const SettingsScreen(), deps: d);
      await t.scrollUntilVisible(find.text('Verileri sıfırla'), 100);
      await t.tap(find.text('Verileri sıfırla'));
      await t.pumpAndSettle();
      expect(find.textContaining('geri alınamaz'), findsOneWidget);
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(d.txs.records, hasLength(1));
    });

    testWidgets('Sıfırla onaylanınca veriler ve uyarı kayıtları silinir', (
      t,
    ) async {
      final d = TestDeps(
        initialPrefs: {'alert_2026-11_1_warning': true, 'theme_mode': 'dark'},
      );
      await d.txs.add(tx(5000));
      await d.budgets.upsert(Budget(month: thisMonth, limitAmount: 100000));
      await pumpApp(t, const SettingsScreen(), deps: d);
      await t.scrollUntilVisible(find.text('Verileri sıfırla'), 100);
      await t.tap(find.text('Verileri sıfırla'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sıfırla'));
      await t.pumpAndSettle();

      expect(d.txs.records, isEmpty);
      expect(await d.budgets.forMonth(thisMonth), isEmpty);
      expect(await d.categories.all(), hasLength(9));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('alert_2026-11_1_warning'), isFalse);
      expect(prefs.getString('theme_mode'), 'dark', reason: 'ayarlar korunur');
      expect(find.text('Veriler sıfırlandı'), findsOneWidget);
    });
  });

  group('Verileri sıfırla', () {
    Future<void> confirmReset(WidgetTester t) async {
      await t.scrollUntilVisible(find.text('Verileri sıfırla'), 100);
      await t.tap(find.text('Verileri sıfırla'));
      await t.pumpAndSettle();
    }

    testWidgets('gösterilmiş bütçe bildirimlerini de kaldırır', (t) async {
      final d = TestDeps();
      await d.notifier.show(id: 2, title: 'Bütçe aşıldı', body: 'x');
      await pumpApp(t, const SettingsScreen(), deps: d);
      await confirmReset(t);
      await t.tap(find.text('Sıfırla'));
      await t.pumpAndSettle();
      expect(d.notifier.shown, isEmpty);
      expect(find.text('Veriler sıfırlandı'), findsOneWidget);
    });

    testWidgets('bildirim kaldırılamazsa sıfırlama yine tamamlanır', (t) async {
      final d = TestDeps()..notifier.failCancel = true;
      await d.txs.add(tx(5000));
      await pumpApp(t, const SettingsScreen(), deps: d);
      await confirmReset(t);
      await t.tap(find.text('Sıfırla'));
      await t.pumpAndSettle();
      expect(d.txs.records, isEmpty);
      expect(find.text('Veriler sıfırlandı'), findsOneWidget);
    });

    testWidgets('onay, silinecek her şeyi söyler', (t) async {
      await pumpApp(t, const SettingsScreen(), deps: TestDeps());
      await confirmReset(t);
      final dialog = find.byType(AlertDialog);
      for (final part in [
        'işlemler',
        'düzenli işlemler',
        'bütçeler',
        'eklediğin kategoriler',
        'fiş fotoğrafları',
        'sohbet geçmişi',
      ]) {
        expect(
          find.descendant(of: dialog, matching: find.textContaining(part)),
          findsOneWidget,
          reason: part,
        );
      }
    });
  });

  group('Bütçe limitleri', () {
    testWidgets('genel bütçe ve kategori limiti kaydedilir', (t) async {
      final d = TestDeps();
      await pumpApp(t, const BudgetSettingsScreen(), deps: d);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('budget-overall')), '5.000');
      await t.enterText(find.byKey(const Key('budget-cat-1')), '1000');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();

      final list = await d.budgets.forMonth(thisMonth);
      expect(list, hasLength(2));
      expect(list.firstWhere((b) => b.isOverall).limitAmount, 500000);
      expect(list.firstWhere((b) => b.categoryId == 1).limitAmount, 100000);
      expect(find.text('Bütçe kaydedildi'), findsOneWidget);
    });

    testWidgets('kaydedince Ayarlar ekranına dönülür', (t) async {
      final d = TestDeps();
      await pumpApp(t, const SettingsScreen(), deps: d);
      await t.pumpAndSettle();
      await t.tap(find.text('Bütçe limitleri'));
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsOneWidget);

      await t.enterText(find.byKey(const Key('budget-overall')), '5000');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();

      expect(find.byType(BudgetSettingsScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Bütçe kaydedildi'), findsOneWidget);
      expect(await d.budgets.forMonth(thisMonth), hasLength(1));
    });

    Future<void> openFromSettings(WidgetTester t, TestDeps d) async {
      await pumpApp(t, const SettingsScreen(), deps: d);
      await t.pumpAndSettle();
      await t.tap(find.text('Bütçe limitleri'));
      await t.pumpAndSettle();
    }

    testWidgets('kaydedilmemiş değişiklikle geri basınca sorar', (t) async {
      await openFromSettings(t, TestDeps());
      await t.enterText(find.byKey(const Key('budget-overall')), '5000');
      await t.pump();
      await t.tap(find.byTooltip('Geri'));
      await t.pumpAndSettle();
      expect(
        find.text('Kaydedilmemiş değişiklikler silinsin mi?'),
        findsOneWidget,
      );
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsOneWidget);
      expect(find.text('5000'), findsOneWidget);

      // Telefonun geri tuşu da sorar.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Sil ve çık'));
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('değişiklik yokken geri basınca sormaz', (t) async {
      await openFromSettings(t, TestDeps());
      await t.tap(find.byTooltip('Geri'));
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('kayıt sürerken geri basınca yalnızca bu ekran kapanır', (
      t,
    ) async {
      final slow = _FlakyBudgets()
        ..fail = false
        ..write = Completer<void>();
      await pumpApp(
        t,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            child: const Text('aç'),
          ),
        ),
        deps: TestDeps(budgetsOverride: slow),
      );
      await t.tap(find.text('aç'));
      await t.pumpAndSettle();
      await t.tap(find.text('Bütçe limitleri'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('budget-overall')), '5000');
      await t.tap(find.text('Kaydet'));
      await t.pump();
      await t.tap(find.byTooltip('Geri'));
      await t.pump(); // kapanma animasyonu sürüyor
      slow.write!.complete();
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('limitler okunamazsa hata ve Tekrar dene gösterir', (t) async {
      final flaky = _FlakyBudgets();
      await openFromSettings(t, TestDeps(budgetsOverride: flaky));
      expect(t.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Bütçe limitleri yüklenemedi'), findsOneWidget);
      // Okunamayan limitlerin üzerine boş değer yazılmasın.
      expect(
        t
            .widget<TextButton>(find.widgetWithText(TextButton, 'Kaydet'))
            .onPressed,
        isNull,
      );

      flaky.fail = false;
      await t.tap(find.text('Tekrar dene'));
      await t.pumpAndSettle();
      expect(find.text('750,00'), findsOneWidget);
    });

    testWidgets('geçersiz tutarda ekranda kalınır', (t) async {
      await pumpApp(t, const SettingsScreen(), deps: TestDeps());
      await t.pumpAndSettle();
      await t.tap(find.text('Bütçe limitleri'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('budget-overall')), 'abc');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(find.byType(BudgetSettingsScreen), findsOneWidget);
    });

    testWidgets('mevcut limit alana yazılır, alan boşaltılınca silinir', (
      t,
    ) async {
      final d = TestDeps();
      await d.budgets.upsert(
        Budget(categoryId: 1, month: thisMonth, limitAmount: 75000),
      );
      await pumpApp(t, const BudgetSettingsScreen(), deps: d);
      await t.pumpAndSettle();
      expect(find.text('750,00'), findsOneWidget);

      await t.enterText(find.byKey(const Key('budget-cat-1')), '');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(await d.budgets.forMonth(thisMonth), isEmpty);
    });

    testWidgets('geçersiz tutar kaydedilmez', (t) async {
      final d = TestDeps();
      await pumpApp(t, const BudgetSettingsScreen(), deps: d);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('budget-overall')), 'abc');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(find.text('Geçerli bir tutar giriniz'), findsOneWidget);
      expect(await d.budgets.forMonth(thisMonth), isEmpty);
    });

    testWidgets('kaydedilen limit aşılmışsa bildirim gelir', (t) async {
      final d = TestDeps();
      await d.txs.add(tx(90000));
      await pumpApp(t, const BudgetSettingsScreen(), deps: d);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('budget-cat-1')), '500');
      await t.tap(find.text('Kaydet'));
      await t.pumpAndSettle();
      expect(d.notifier.shown.single.title, 'Bütçe aşıldı');
    });
  });

  testWidgets('AmountText kayıtlı para birimi görünümünü kullanır', (t) async {
    await pumpApp(
      t,
      const AmountText(123450),
      deps: TestDeps(initialPrefs: {'currency_style': 'code'}),
    );
    expect(find.text('1.234,50 TL'), findsOneWidget);
  });

  group('kart grupları', () {
    Element cardOf(WidgetTester t, String text) => t.element(
      find.ancestor(of: find.text(text), matching: find.byType(AppCard)),
    );

    testWidgets('Ayarlar üç kart grubunda', (t) async {
      await pumpApp(t, const SettingsScreen(), deps: TestDeps());
      await t.pumpAndSettle();
      final theme = cardOf(t, 'Tema');
      expect(cardOf(t, 'Tutar görünümü'), same(theme));
      final links = cardOf(t, 'Bütçe limitleri');
      expect(cardOf(t, 'Kategoriler'), same(links));
      expect(links, isNot(same(theme)));
      await t.scrollUntilVisible(find.text('Verileri sıfırla'), 100);
      final reset = cardOf(t, 'Verileri sıfırla');
      expect(reset, isNot(same(links)));
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('Bütçe limitlerinde genel bütçe kartta', (t) async {
      await pumpApp(t, const BudgetSettingsScreen(), deps: TestDeps());
      await t.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.byKey(const Key('budget-overall')),
          matching: find.byType(AppCard),
        ),
        findsOneWidget,
      );
    });
  });
}
