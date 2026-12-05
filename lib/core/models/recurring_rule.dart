import '../format/dates.dart';
import 'enums.dart';
import 'transaction_record.dart';

/// Her ayın [dayOfMonth]'unda kendiliğinden kaydedilen gelir/gider.
class RecurringRule {
  const RecurringRule({
    this.id,
    required this.name,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.dayOfMonth,
    required this.nextDue,
    this.active = true,
    required this.createdAt,
  });

  final int? id;

  /// "Kira"; üretilen işlemin `merchant`'ı olur.
  final String name;
  final TxType type;

  /// Kuruş, > 0.
  final int amount;
  final int categoryId;

  /// 1–31; kısa aylarda ayın son günü.
  final int dayOfMonth;

  /// Bir sonraki eklenecek işlemin günü.
  final DateTime nextDue;

  /// `false` ise üretim yapılmaz (duraklatıldı).
  final bool active;
  final DateTime createdAt;

  /// Üretilen işlemlerin `note` alanı; işlem listesinde alt satırda görünür.
  static const note = 'Düzenli';

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'type': type.name,
    'amount': amount,
    'category_id': categoryId,
    'day_of_month': dayOfMonth,
    'next_due': toDbDate(nextDue),
    'active': active ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };

  factory RecurringRule.fromMap(Map<String, Object?> m) => RecurringRule(
    id: m['id'] as int?,
    name: m['name'] as String,
    type: TxType.values.byName(m['type'] as String),
    amount: m['amount'] as int,
    categoryId: m['category_id'] as int,
    dayOfMonth: m['day_of_month'] as int,
    nextDue: fromDbDate(m['next_due'] as String),
    active: (m['active'] as int) == 1,
    createdAt: DateTime.parse(m['created_at'] as String),
  );

  RecurringRule copyWith({
    int? id,
    String? name,
    TxType? type,
    int? amount,
    int? categoryId,
    int? dayOfMonth,
    DateTime? nextDue,
    bool? active,
    DateTime? createdAt,
  }) => RecurringRule(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    categoryId: categoryId ?? this.categoryId,
    dayOfMonth: dayOfMonth ?? this.dayOfMonth,
    nextDue: nextDue ?? this.nextDue,
    active: active ?? this.active,
    createdAt: createdAt ?? this.createdAt,
  );

  /// [date] günü için üretilen işlem.
  TransactionRecord toTransaction(
    DateTime date, {
    required DateTime createdAt,
  }) => TransactionRecord(
    type: type,
    amount: amount,
    categoryId: categoryId,
    date: date,
    merchant: name,
    note: note,
    source: TxSource.manual,
    createdAt: createdAt,
  );

  /// Geçersizse [ArgumentError] (repository'ler kaydetmeden önce çağırır).
  void validate() {
    if (name.trim().isEmpty) throw ArgumentError.value(name, 'name');
    if (amount <= 0) throw ArgumentError.value(amount, 'amount');
    if (dayOfMonth < 1 || dayOfMonth > 31) {
      throw ArgumentError.value(dayOfMonth, 'dayOfMonth');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is RecurringRule &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.amount == amount &&
      other.categoryId == categoryId &&
      other.dayOfMonth == dayOfMonth &&
      other.nextDue == nextDue &&
      other.active == active &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    amount,
    categoryId,
    dayOfMonth,
    nextDue,
    active,
    createdAt,
  );
}
