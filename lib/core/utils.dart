bool isSameMonth(DateTime date1, DateTime date2) {
  return date1.year == date2.year && date1.month == date2.month;
}

/// Whether [date1] and [date2] fall in the same week, weeks starting on
/// [firstWeekday] ([DateTime.monday]..[DateTime.sunday]).
///
/// The week start is built from calendar fields rather than by subtracting
/// 24-hour days: across a daylight-saving change a day isn't 24 hours, and
/// the subtraction used to land on the wrong date (e.g. Sun 23:30 after a
/// fall-back resolved its Monday to Tuesday).
bool isSameWeek(
  DateTime date1,
  DateTime date2, {
  int firstWeekday = DateTime.monday,
}) {
  DateTime weekStart(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - firstWeekday) % 7);
  return weekStart(date1) == weekStart(date2);
}

bool isSameDay(DateTime date1, DateTime date2) {
  return date1.year == date2.year &&
      date1.month == date2.month &&
      date1.day == date2.day;
}
