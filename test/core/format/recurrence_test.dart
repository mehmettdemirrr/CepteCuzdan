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

  test('rescheduleDue aynı ayı korur, geçmişe düşerse sonraki aya geçer', () {
    expect(
      rescheduleDue(DateTime(2027, 1, 1), 20, DateTime(2026, 12, 5)),
      DateTime(2027, 1, 20),
    );
    expect(
      rescheduleDue(DateTime(2026, 12, 20), 3, DateTime(2026, 12, 5)),
      DateTime(2027, 1, 3),
    );
  });
}
