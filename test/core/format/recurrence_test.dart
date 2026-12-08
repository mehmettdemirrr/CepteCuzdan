import 'package:cepte_cuzdan/core/format/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dueIn kısa ayda son gün', () {
    expect(dueIn(2026, 2, 31), DateTime(2026, 2, 28));
    expect(dueIn(2028, 2, 30), DateTime(2028, 2, 29));
    expect(dueIn(2026, 4, 31), DateTime(2026, 4, 30));
    expect(dueIn(2026, 12, 15), DateTime(2026, 12, 15));
  });

  test('firstDue bugün, geçmiş ve gelecek gün', () {
    expect(firstDue(5, DateTime(2026, 12, 5, 18)), DateTime(2026, 12, 5));
    expect(firstDue(1, DateTime(2026, 12, 5)), DateTime(2027, 1, 1));
    expect(firstDue(20, DateTime(2026, 12, 5)), DateTime(2026, 12, 20));
  });

  test('nextDueAfter kısa aydan sonra asıl güne döner', () {
    expect(nextDueAfter(DateTime(2026, 1, 31), 31), DateTime(2026, 2, 28));
    expect(nextDueAfter(DateTime(2026, 2, 28), 31), DateTime(2026, 3, 31));
    expect(nextDueAfter(DateTime(2026, 12, 10), 10), DateTime(2027, 1, 10));
  });

  test('rescheduleDue henüz kaydedilmemiş ayda kalır', () {
    // Aralık kaydedildi, sıradaki Ocak: Ocak'ın 20'si.
    expect(rescheduleDue(DateTime(2027, 1, 1), 20), DateTime(2027, 1, 20));
    // Aralık henüz kaydedilmedi: gün geçmiş olsa da Aralık atlanmaz.
    expect(rescheduleDue(DateTime(2026, 12, 20), 3), DateTime(2026, 12, 3));
    expect(rescheduleDue(DateTime(2027, 2, 28), 31), DateTime(2027, 2, 28));
  });

  test('resumeDue kaçan ayları eklemez, kaydedilmiş ayı tekrarlamaz', () {
    final today = DateTime(2026, 12, 5, 18);
    expect(resumeDue(DateTime(2026, 9, 10), 10, today), DateTime(2026, 12, 10));
    expect(resumeDue(DateTime(2026, 9, 1), 1, today), DateTime(2027, 1, 1));
    expect(resumeDue(DateTime(2027, 1, 5), 5, today), DateTime(2027, 1, 5));
    expect(resumeDue(DateTime(2027, 1, 5), 20, today), DateTime(2027, 1, 20));
  });

  test('dayOfMonthLabel Türkçe ek', () {
    expect([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 20, 30, 31].map(dayOfMonthLabel), [
      "Her ayın 1'i",
      "Her ayın 2'si",
      "Her ayın 3'ü",
      "Her ayın 4'ü",
      "Her ayın 5'i",
      "Her ayın 6'sı",
      "Her ayın 7'si",
      "Her ayın 8'i",
      "Her ayın 9'u",
      "Her ayın 10'u",
      "Her ayın 20'si",
      "Her ayın 30'u",
      "Her ayın 31'i",
    ]);
  });
}
