import 'package:sqflite/sqflite.dart';

import '../format/dates.dart';
import '../format/recurrence.dart';
import '../models/recurring_rule.dart';
import '../models/transaction_record.dart';
import '../repositories/recurring_rule_repository.dart';

class SqliteRecurringRuleRepository implements RecurringRuleRepository {
  SqliteRecurringRuleRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Database _db;
  final DateTime Function() _clock;

  @override
  Future<List<RecurringRule>> all() async {
    final rows = await _db.query(
      'recurring_rules',
      orderBy: 'day_of_month, name',
    );
    return rows.map(RecurringRule.fromMap).toList();
  }

  @override
  Future<int> add(RecurringRule r) {
    r.validate();
    return _db.insert('recurring_rules', r.toMap()..remove('id'));
  }

  @override
  Future<void> update(RecurringRule r) async {
    r.validate();
    await _db.update(
      'recurring_rules',
      r.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [r.id],
    );
  }

  @override
  Future<void> delete(int id) =>
      _db.delete('recurring_rules', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<TransactionRecord>> generateDue(DateTime today) {
    return _db.transaction((txn) async {
      final rows = await txn.query(
        'recurring_rules',
        where: 'active = 1 AND next_due <= ?',
        whereArgs: [toDbDate(today)],
        orderBy: 'day_of_month, name',
      );
      final added = <TransactionRecord>[];
      final now = _clock();
      for (final rule in rows.map(RecurringRule.fromMap)) {
        final due = dueDatesUpTo(
          rule.nextDue,
          rule.dayOfMonth,
          today,
          limit: maxRecurringCatchUp,
        );
        for (final date in due.dates) {
          final tx = rule.toTransaction(date, createdAt: now);
          final id = await txn.insert('transactions', tx.toMap()..remove('id'));
          added.add(tx.copyWith(id: id));
        }
        await txn.update(
          'recurring_rules',
          {'next_due': toDbDate(due.next)},
          where: 'id = ?',
          whereArgs: [rule.id],
        );
      }
      added.sort((a, b) => a.date.compareTo(b.date));
      return added;
    });
  }
}
