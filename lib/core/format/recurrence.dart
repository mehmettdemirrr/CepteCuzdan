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

/// Gün değişince: henüz kaydedilmemiş ay ([currentNext]'in ayı) korunur,
/// yalnızca günü değişir. Bu ay kaydedildiyse sıradaki ay zaten sonraki aydır
/// (ikinci kez eklenmez); kaydedilmediyse yeni gün geçmiş olsa bile bu ay
/// atlanmaz, bir sonraki üretimde eklenir.
DateTime rescheduleDue(DateTime currentNext, int newDay) =>
    dueIn(currentNext.year, currentNext.month, newDay);

/// Duraklatılmış kural yeniden açılınca: kaçan aylar eklenmez ([firstDue]);
/// bu ay zaten kaydedildiyse ([storedNext] gelecek aydaysa) ikinci kez
/// eklenmesin diye o ay korunur. İkisinden ileri olan seçilir.
DateTime resumeDue(DateTime storedNext, int dayOfMonth, DateTime today) {
  final first = firstDue(dayOfMonth, today);
  final kept = rescheduleDue(storedNext, dayOfMonth);
  return kept.isAfter(first) ? kept : first;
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
