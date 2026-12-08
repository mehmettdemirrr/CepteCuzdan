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

  bool _loadFailed = false;

  /// Son yükleme hata verdiyse `true` (ekran "yüklenemedi" gösterir).
  bool get loadFailed => _loadFailed;

  Future<void> load() async {
    try {
      _rules = await _repo.all();
      _loadFailed = false;
    } catch (e) {
      debugPrint('Düzenli işlemler yüklenemedi (${e.runtimeType})');
      _loadFailed = true;
    }
    if (!_disposed) notifyListeners();
  }

  /// [job]'u üretimle aynı sıraya koyar: bir üretim sürerken kural yazılmaz.
  Future<T> _enqueue<T>(Future<T> Function() job) {
    final result = _queue.then((_) => job());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Kuralı kaydeder; vadesi bugünse hemen işlem olarak eklenir.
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
    final id = await _enqueue(() => _repo.add(rule));
    await runDue();
    await load();
    return rule.copyWith(id: id);
  }

  /// Ad, tutar, kategori ve tür yalnızca sonraki kayıtları etkiler. `nextDue`
  /// ekrandan değil kayıttan alınır (form açıkken üretim olduysa geri
  /// alınmasın): gün değişirse aynı ayda kalır, duraklatılmış kural yeniden
  /// açılırsa kaçan aylar eklenmez, kaydedilmiş ay da tekrarlanmaz.
  Future<void> update(RecurringRule edited) async {
    await _enqueue(() async {
      final stored = (await _repo.all())
          .where((r) => r.id == edited.id)
          .firstOrNull;
      if (stored == null) return;
      var nextDue = stored.nextDue;
      if (edited.active && !stored.active) {
        nextDue = resumeDue(stored.nextDue, edited.dayOfMonth, now());
      } else if (edited.dayOfMonth != stored.dayOfMonth) {
        nextDue = rescheduleDue(stored.nextDue, edited.dayOfMonth);
      }
      await _repo.update(
        edited.copyWith(name: edited.name.trim(), nextDue: nextDue),
      );
    });
    await runDue();
    await load();
  }

  Future<void> delete(int id) async {
    await _enqueue(() => _repo.delete(id));
    await load();
  }

  /// Vadesi gelenleri kaydeder ve eklenen işlemleri döndürür. Hata olursa
  /// loglanır ve boş liste döner (açılış etkilenmez).
  Future<List<TransactionRecord>> runDue() => _enqueue(_run);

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
