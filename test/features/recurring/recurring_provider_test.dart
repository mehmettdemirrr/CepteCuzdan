import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/recurring_rule.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/repositories/recurring_rule_repository.dart';
import 'package:cepte_cuzdan/features/recurring/recurring_provider.dart';
import 'package:cepte_cuzdan/features/transactions/transaction_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fakes/fake_repositories.dart';

void main() {
  late FakeRepos repos;
  late TransactionProvider txs;
  late List<DateTime> checked;
  late ValueNotifier<int> resets;
  late RecurringProvider p;

  setUp(() {
    repos = FakeRepos();
    checked = [];
    resets = ValueNotifier(0);
    txs = TransactionProvider(
      repos.txs,
      onChanged: (d) async => checked.add(d),
    );
    p = RecurringProvider(
      repos.recurring,
      transactions: txs,
      resets: resets,
      now: () => DateTime(2026, 12, 5, 10),
    );
  });

  Future<RecurringRule> addRule(int day) => p.add(
    name: 'Kira',
    type: TxType.expense,
    amount: 750000,
    categoryId: 3,
    dayOfMonth: day,
  );

  test('add ilk vadeyi hesaplar', () async {
    expect((await addRule(1)).nextDue, DateTime(2027, 1, 1));
    expect((await addRule(5)).nextDue, DateTime(2026, 12, 5));
    expect(p.rules, hasLength(2));
  });

  test('gün değişince aynı ay tekrar eklenmez', () async {
    final r = await addRule(1);
    await p.update(r.copyWith(dayOfMonth: 20));
    expect(p.rules.single.nextDue, DateTime(2027, 1, 20));
  });

  test("runDue işlemleri ekler ve TransactionProvider'a bildirir", () async {
    final r = await addRule(4);
    await repos.recurring.update(r.copyWith(nextDue: DateTime(2026, 11, 4)));
    final before = txs.revision;
    final added = await p.runDue();
    expect(added.map((t) => t.date), [
      DateTime(2026, 11, 4),
      DateTime(2026, 12, 4),
    ]);
    expect(txs.revision, before + 1);
    expect(checked, isNotEmpty);
    expect(p.rules.single.nextDue, DateTime(2027, 1, 4));
  });

  test('runDue iki kez beklenmeden çağrılınca çift kayıt yok', () async {
    final r = await addRule(4);
    await repos.recurring.update(r.copyWith(nextDue: DateTime(2026, 11, 4)));
    final a = p.runDue();
    final b = p.runDue();
    final results = await Future.wait([a, b]);
    expect(results.expand((x) => x), hasLength(2));
    expect(await repos.txs.query(), hasLength(2));
  });

  test('üretilecek yoksa bildirim yok', () async {
    await addRule(1);
    final before = txs.revision;
    expect(await p.runDue(), isEmpty);
    expect(txs.revision, before);
  });

  test('sıfırlamada kurallar boşalır', () async {
    await addRule(1);
    await repos.reset();
    resets.value++;
    await pumpEventQueue();
    expect(p.rules, isEmpty);
  });

  test('sil', () async {
    final r = await addRule(1);
    await p.delete(r.id!);
    expect(p.rules, isEmpty);
  });

  test('bugün vadeli kural eklenince hemen kaydedilir', () async {
    await addRule(5);
    final saved = await repos.txs.query();
    expect(saved.single.date, DateTime(2026, 12, 5));
    expect(p.rules.single.nextDue, DateTime(2027, 1, 5));
  });

  test('düzenleme üretimden sonra vadeyi geri almaz', () async {
    final stale = await addRule(5); // nextDue 5 Aralık; hemen kaydedilir
    await p.update(stale.copyWith(amount: 800000)); // eski nextDue taşıyor
    expect(p.rules.single.nextDue, DateTime(2027, 1, 5));
    expect(await p.runDue(), isEmpty);
    expect(await repos.txs.query(), hasLength(1));
  });

  test('duraklatılmış kural açılınca kaçan aylar eklenmez', () async {
    final r = await addRule(10);
    await repos.recurring.update(
      r.copyWith(active: false, nextDue: DateTime(2026, 9, 10)),
    );
    await p.load();
    await p.update(p.rules.single.copyWith(active: true));
    expect(p.rules.single.nextDue, DateTime(2026, 12, 10));
    expect(await repos.txs.query(), isEmpty);
  });

  test(
    'bu ay kaydedilen kural duraklatılıp açılınca tekrar eklenmez',
    () async {
      await addRule(5); // 5 Aralık hemen kaydedilir
      for (var i = 0; i < 2; i++) {
        await p.update(p.rules.single.copyWith(active: false));
        await p.update(p.rules.single.copyWith(active: true));
      }
      expect(p.rules.single.nextDue, DateTime(2027, 1, 5));
      expect(await repos.txs.query(), hasLength(1));
    },
  );

  test(
    'bu ay kaydedilen kural ileri bir günle açılınca gelecek aya kalır',
    () async {
      await addRule(5);
      await p.update(p.rules.single.copyWith(active: false));
      await p.update(p.rules.single.copyWith(active: true, dayOfMonth: 20));
      expect(p.rules.single.nextDue, DateTime(2027, 1, 20));
    },
  );

  test('gün öne alınınca bu ayın kaydı kaybolmaz', () async {
    final r = await addRule(20); // nextDue 20 Aralık
    await p.update(r.copyWith(dayOfMonth: 3)); // 3 Aralık geçti
    final saved = await repos.txs.query();
    expect(saved.single.date, DateTime(2026, 12, 3));
    expect(p.rules.single.nextDue, DateTime(2027, 1, 3));
  });

  test('yükleme hatası işaretlenir', () async {
    final failing = RecurringProvider(
      _FailingAll(),
      transactions: txs,
      now: () => DateTime(2026, 12, 5),
    );
    await failing.load();
    expect(failing.loadFailed, isTrue);
    expect(failing.rules, isEmpty);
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
