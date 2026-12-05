import 'package:flutter/foundation.dart';

import '../../core/format/recurrence.dart';
import '../../core/models/enums.dart';
import '../../core/models/recurring_rule.dart';
import '../../core/models/transaction_record.dart';
import '../../core/repositories/recurring_rule_repository.dart';
import '../transactions/transaction_provider.dart';

/// Düzenli işlem kuralları ve vadesi gelenlerin kaydı.
class RecurringProvider extends ChangeNotifier {
  RecurringProvider(
    this._repo, {
    required this.transactions,
    this.resets,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    resets?.addListener(_onReset);
  }

  final RecurringRuleRepository _repo;
  final TransactionProvider transactions;

  /// Veri sıfırlanınca kurallar yeniden yüklenir.
  final ValueListenable<int>? resets;

  /// Bugün (testlerde sabitlenir).
  final DateTime Function() now;

  List<RecurringRule> _rules = const [];
  List<RecurringRule> get rules => _rules;

  /// Aynı anda tek üretim: açılış ve öne geliş üst üste gelse de çift kayıt
  /// olmaz (repository de tek DB işleminde çalışır).
  Future<void> _queue = Future.value();
  bool _disposed = false;

  Future<void> load() async {
    _rules = await _repo.all();
    if (!_disposed) notifyListeners();
  }

  Future<RecurringRule> add({
    required String name,
    required TxType type,
    required int amount,
    required int categoryId,
    required int dayOfMonth,
    bool active = true,
  }) async {
    final today = now();
    final rule = RecurringRule(
      name: name.trim(),
      type: type,
      amount: amount,
      categoryId: categoryId,
      dayOfMonth: dayOfMonth,
      nextDue: firstDue(dayOfMonth, today),
      active: active,
      createdAt: today,
    );
    final id = await _repo.add(rule);
    await load();
    return rule.copyWith(id: id);
  }

  /// Ad, tutar, kategori ve tür yalnızca sonraki kayıtları etkiler. Gün
  /// değişirse `nextDue` aynı ayda kalır (bu ay ikinci kez eklenmez).
  Future<void> update(RecurringRule edited) async {
    final old = _rules.where((r) => r.id == edited.id).firstOrNull;
    var next = edited;
    if (old != null && old.dayOfMonth != edited.dayOfMonth) {
      next = edited.copyWith(
        nextDue: rescheduleDue(old.nextDue, edited.dayOfMonth, now()),
      );
    }
    await _repo.update(next.copyWith(name: next.name.trim()));
    await load();
  }

  Future<void> delete(int id) async {
    await _repo.delete(id);
    await load();
  }

  /// Vadesi gelenleri kaydeder ve eklenen işlemleri döndürür. Hata olursa
  /// loglanır ve boş liste döner (açılış etkilenmez).
  Future<List<TransactionRecord>> runDue() {
    final result = _queue.then((_) => _run());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<List<TransactionRecord>> _run() async {
    try {
      final added = await _repo.generateDue(now());
      if (added.isEmpty) return added;
      await transactions.addedExternally([for (final t in added) t.date]);
      if (!_disposed) await load();
      return added;
    } catch (e) {
      debugPrint('Düzenli işlemler üretilemedi (${e.runtimeType})');
      return const [];
    }
  }

  void _onReset() {
    _rules = const [];
    if (!_disposed) notifyListeners();
    load();
  }

  @override
  void dispose() {
    _disposed = true;
    resets?.removeListener(_onReset);
    super.dispose();
  }
}
