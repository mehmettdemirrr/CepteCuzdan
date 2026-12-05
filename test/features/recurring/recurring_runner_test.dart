import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/recurring_rule.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/repositories/recurring_rule_repository.dart';
import 'package:cepte_cuzdan/features/recurring/recurring_runner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _today = DateTime(2026, 12, 5, 10);

RecurringRule _rule(String name, {DateTime? nextDue}) => RecurringRule(
  name: name,
  type: TxType.expense,
  amount: 750000,
  categoryId: 3,
  dayOfMonth: 5,
  nextDue: nextDue ?? DateTime(2026, 12, 5),
  createdAt: DateTime(2026, 11, 1),
);

class _FailingRules implements RecurringRuleRepository {
  @override
  Future<List<RecurringRule>> all() async => const [];
  @override
  Future<int> add(RecurringRule r) async => 1;
  @override
  Future<void> update(RecurringRule r) async {}
  @override
  Future<void> delete(int id) async {}
  @override
  Future<List<TransactionRecord>> generateDue(DateTime today) =>
      Future.error(StateError('db'));
}

Widget _app() =>
    const RecurringRunner(child: Scaffold(body: Text('ana ekran')));

void main() {
  testWidgets('açılışta vadesi gelen kaydedilir ve tek işlemde ad söylenir', (
    t,
  ) async {
    final d = TestDeps(now: () => _today);
    await d.recurring.add(_rule('Kira'));
    await pumpApp(t, _app(), deps: d);
    await t.pumpAndSettle();
    expect(find.text('Kira eklendi'), findsOneWidget);
    expect(await d.txs.query(), hasLength(1));
  });

  testWidgets('birden çok işlemde sayı söylenir', (t) async {
    final d = TestDeps(now: () => _today);
    await d.recurring.add(_rule('Kira'));
    await d.recurring.add(_rule('Aidat'));
    await pumpApp(t, _app(), deps: d);
    await t.pumpAndSettle();
    expect(find.text('2 düzenli işlem eklendi'), findsOneWidget);
  });

  testWidgets('öne gelince tekrar çalışır', (t) async {
    final d = TestDeps(now: () => _today);
    final id = await d.recurring.add(
      _rule('Kira', nextDue: DateTime(2027, 1, 5)),
    );
    await pumpApp(t, _app(), deps: d);
    await t.pumpAndSettle();
    expect(await d.txs.query(), isEmpty);

    final r = (await d.recurring.all()).single;
    await d.recurring.update(
      r.copyWith(id: id, nextDue: DateTime(2026, 12, 5)),
    );
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(await d.txs.query(), hasLength(1));
    expect(find.text('Kira eklendi'), findsOneWidget);
  });

  testWidgets('üretim hatası açılışı bozmaz', (t) async {
    final d = TestDeps(now: () => _today, recurringOverride: _FailingRules());
    await pumpApp(t, _app(), deps: d);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('ana ekran'), findsOneWidget);
  });
}
