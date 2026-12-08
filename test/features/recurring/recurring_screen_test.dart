import 'package:cepte_cuzdan/core/format/money.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/recurring_rule.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/repositories/recurring_rule_repository.dart';
import 'package:cepte_cuzdan/features/recurring/recurring_form_screen.dart';
import 'package:cepte_cuzdan/features/recurring/recurring_screen.dart';
import 'package:cepte_cuzdan/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

TestDeps _deps() => TestDeps(now: () => DateTime(2026, 12, 5, 10));

RecurringRule _rule({bool active = true}) => RecurringRule(
  name: 'Kira',
  type: TxType.expense,
  amount: 750000,
  categoryId: 3,
  dayOfMonth: 1,
  nextDue: DateTime(2027, 1, 1),
  active: active,
  createdAt: DateTime(2026, 11, 1),
);

Future<void> _open(WidgetTester t, TestDeps d) async {
  await pumpApp(t, const RecurringScreen(), deps: d);
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, Key field, String text) async {
  await t.ensureVisible(find.byKey(field));
  await t.tap(find.byKey(field));
  await t.pumpAndSettle();
  // Açılır liste tembel çizilir: seçenek görünene kadar menüyü kaydır.
  if (find.text(text).evaluate().length < 2) {
    await t.scrollUntilVisible(
      find.text(text),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await t.pumpAndSettle();
  }
  await t.tap(find.text(text).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets("Ayarlar'dan açılır", (t) async {
    await pumpApp(t, const SettingsScreen(), deps: _deps());
    await t.pumpAndSettle();
    await t.tap(find.text('Düzenli işlemler'));
    await t.pumpAndSettle();
    expect(find.byType(RecurringScreen), findsOneWidget);
  });

  testWidgets('boşken boş durum ve ekle düğmesi', (t) async {
    await _open(t, _deps());
    expect(find.text('Henüz düzenli işlem yok'), findsOneWidget);
    expect(find.text('Düzenli işlem ekle'), findsWidgets);
  });

  testWidgets('kural ekle', (t) async {
    final d = _deps();
    await _open(t, d);
    await t.tap(find.text('Düzenli işlem ekle').last);
    await t.pumpAndSettle();
    expect(find.byType(RecurringFormScreen), findsOneWidget);
    await t.enterText(find.byKey(const Key('recurring-name')), 'Kira');
    await t.enterText(find.byKey(const Key('recurring-amount')), '7500');
    await _pick(t, const Key('recurring-category'), 'Faturalar');
    await _pick(t, const Key('recurring-day'), "Her ayın 1'i");
    expect(find.text('İlk kayıt: 1 Ocak 2027'), findsOneWidget);
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();

    expect(find.byType(RecurringFormScreen), findsNothing);
    expect(find.text('Kira'), findsOneWidget);
    expect(find.text("Her ayın 1'i · sonraki: 1 Ocak"), findsOneWidget);
    expect(find.text('-₺7.500,00'), findsOneWidget);
    expect(await d.recurring.all(), hasLength(1));
  });

  testWidgets('29–31 seçilince not görünür', (t) async {
    await _open(t, _deps());
    await t.tap(find.text('Düzenli işlem ekle').last);
    await t.pumpAndSettle();
    expect(find.text('Kısa aylarda ayın son günü'), findsNothing);
    await _pick(t, const Key('recurring-day'), "Her ayın 31'i");
    expect(find.text('Kısa aylarda ayın son günü'), findsOneWidget);
  });

  testWidgets('düzenle', (t) async {
    final d = _deps();
    await d.recurring.add(_rule());
    await _open(t, d);
    await t.tap(find.text('Kira'));
    await t.pumpAndSettle();
    expect(find.text(formatKurusInput(750000)), findsOneWidget); // dolu gelir
    await t.enterText(find.byKey(const Key('recurring-amount')), '8000');
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('-₺8.000,00'), findsOneWidget);
  });

  testWidgets('kaydırınca onaylı sil', (t) async {
    final d = _deps();
    await d.recurring.add(_rule());
    await _open(t, d);
    await t.drag(find.text('Kira'), const Offset(-500, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    expect(find.text('Kira'), findsOneWidget);

    await t.drag(find.text('Kira'), const Offset(-500, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Kira'), findsNothing);
    expect(await d.recurring.all(), isEmpty);
  });

  testWidgets('bu ay kaydedilmiş kural açılırken sonraki ayı gösterir', (
    t,
  ) async {
    final d = _deps();
    await d.recurring.add(
      _rule(active: false)
          .copyWith(dayOfMonth: 5, nextDue: DateTime(2027, 1, 5)),
    );
    await _open(t, d);
    await t.tap(find.text('Kira'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('recurring-active')));
    await t.tap(find.byKey(const Key('recurring-active')));
    await t.pumpAndSettle();
    expect(find.text('Sonraki kayıt: 5 Ocak 2027'), findsOneWidget);
  });

  testWidgets('duraklatılmış satır', (t) async {
    final d = _deps();
    await d.recurring.add(_rule(active: false));
    await _open(t, d);
    expect(find.textContaining('Duraklatıldı'), findsOneWidget);
  });

  testWidgets('geçersiz form kaydedilmez', (t) async {
    final d = _deps();
    await _open(t, d);
    await t.tap(find.text('Düzenli işlem ekle').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('recurring-name')), 'Kira');
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Tutar giriniz'), findsOneWidget);
    expect(find.byType(RecurringFormScreen), findsOneWidget);
    expect(await d.recurring.all(), isEmpty);
  });

  testWidgets('gün seçilmeden kaydedilmez', (t) async {
    final d = _deps();
    await _open(t, d);
    await t.tap(find.text('Düzenli işlem ekle').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('recurring-name')), 'Kira');
    await t.enterText(find.byKey(const Key('recurring-amount')), '7500');
    await _pick(t, const Key('recurring-category'), 'Faturalar');
    expect(find.textContaining('İlk kayıt'), findsNothing);
    await t.ensureVisible(find.text('Kaydet'));
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Gün seçiniz'), findsOneWidget);
    expect(await d.recurring.all(), isEmpty);
  });

  testWidgets('tür değişince kategori sıfırlanır, çökmez', (t) async {
    await _open(t, _deps());
    await t.tap(find.text('Düzenli işlem ekle').last);
    await t.pumpAndSettle();
    await _pick(t, const Key('recurring-category'), 'Faturalar');
    await t.tap(find.text('Gelir'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Faturalar'), findsNothing);
    await _pick(t, const Key('recurring-category'), 'Maaş');
    expect(t.takeException(), isNull);
  });

  testWidgets('düzenleme formundan silinir (kaydırmadan)', (t) async {
    final d = _deps();
    await d.recurring.add(_rule());
    await _open(t, d);
    await t.tap(find.text('Kira'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Sil'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await t.pumpAndSettle();
    expect(find.byType(RecurringFormScreen), findsNothing);
    expect(find.text('Kira'), findsNothing);
    expect(await d.recurring.all(), isEmpty);
  });

  testWidgets('yüklenemezse hata ve Tekrar dene', (t) async {
    await pumpApp(
      t,
      const RecurringScreen(),
      deps: TestDeps(recurringOverride: _FailingAll()),
    );
    await t.pumpAndSettle();
    expect(find.text('Düzenli işlemler yüklenemedi'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(find.text('Henüz düzenli işlem yok'), findsNothing);
  });
}

class _FailingAll implements RecurringRuleRepository {
  @override
  Future<List<RecurringRule>> all() => Future.error(StateError('db'));
  @override
  Future<int> add(RecurringRule r) async => 1;
  @override
  Future<void> update(RecurringRule r) async {}
  @override
  Future<void> delete(int id) async {}
  @override
  Future<List<TransactionRecord>> generateDue(DateTime today) async => [];
}
