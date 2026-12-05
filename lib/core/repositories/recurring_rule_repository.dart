import '../models/recurring_rule.dart';
import '../models/transaction_record.dart';

/// Düzenli (aylık) işlem kuralları.
abstract class RecurringRuleRepository {
  /// Ayın gününe, sonra ada göre sıralı.
  Future<List<RecurringRule>> all();

  /// Boş ad, `amount <= 0` ya da 1–31 dışı gün için [ArgumentError].
  Future<int> add(RecurringRule r);

  /// [add] ile aynı doğrulama.
  Future<void> update(RecurringRule r);

  Future<void> delete(int id);

  /// Aktif ve vadesi [today]'e (gün olarak) kadar gelmiş her kural için
  /// işlemleri **tek veritabanı işleminde** ekler ve `nextDue`'yu bugünden
  /// sonraya ilerletir. Bir kural için en fazla 24 (en yeni) işlem eklenir.
  /// Eklenen işlemleri (id'li) vade sırasıyla döndürür.
  Future<List<TransactionRecord>> generateDue(DateTime today);
}

/// Bir kural için tek üretimde eklenecek en fazla işlem.
const maxRecurringCatchUp = 24;
