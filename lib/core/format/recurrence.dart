/// Aylık düzenli işlemlerin vade hesabı. Tüm sonuçlar gün olarak (00:00).
library;

/// [year]/[month] ayının [dayOfMonth]'u; ay o kadar uzun değilse son günü.
DateTime dueIn(int year, int month, int dayOfMonth) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, dayOfMonth > lastDay ? lastDay : dayOfMonth);
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// İlk vade: bu ayın vadesi bugün ya da sonrasıysa o, değilse gelecek ayınki.
DateTime firstDue(int dayOfMonth, DateTime today) {
  final thisMonth = dueIn(today.year, today.month, dayOfMonth);
  return thisMonth.isBefore(_day(today))
      ? dueIn(today.year, today.month + 1, dayOfMonth)
      : thisMonth;
}

/// [due]'dan sonraki ayın vadesi (kısa ay sonrası asıl güne döner).
DateTime nextDueAfter(DateTime due, int dayOfMonth) =>
    dueIn(due.year, due.month + 1, dayOfMonth);

/// Gün değişince: aynı ayda yeni gün; bugünden önceye düşerse sonraki ay.
/// Böylece bu ayın kaydı yapıldıysa aynı ay ikinci kez eklenmez.
DateTime rescheduleDue(DateTime currentNext, int newDay, DateTime today) {
  final sameMonth = dueIn(currentNext.year, currentNext.month, newDay);
  return sameMonth.isBefore(_day(today))
      ? nextDueAfter(sameMonth, newDay)
      : sameMonth;
}

/// [nextDue]'dan başlayıp [today]'e (gün olarak) kadar gelen vadeler; en
/// fazla son [limit] tanesi. [next], bugünden sonraki ilk vadedir.
({List<DateTime> dates, DateTime next}) dueDatesUpTo(
  DateTime nextDue,
  int dayOfMonth,
  DateTime today, {
  int limit = 24,
}) {
  final end = _day(today);
  final dates = <DateTime>[];
  var d = _day(nextDue);
  while (!d.isAfter(end)) {
    dates.add(d);
    d = nextDueAfter(d, dayOfMonth);
  }
  return (
    dates: dates.length > limit ? dates.sublist(dates.length - limit) : dates,
    next: d,
  );
}

/// "Her ayın 1'i", "Her ayın 2'si", "Her ayın 10'u" …
String dayOfMonthLabel(int day) {
  final last = day % 10;
  final suffix = last == 0
      ? const {10: 'u', 20: 'si', 30: 'u'}[day]!
      : const ['', 'i', 'si', 'ü', 'ü', 'i', 'sı', 'si', 'i', 'u'][last];
  return "Her ayın $day'$suffix";
}
