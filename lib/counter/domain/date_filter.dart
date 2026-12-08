import 'package:flutter/material.dart';

enum DateFilter {
  day(iconData: Icons.calendar_view_day),
  week(iconData: Icons.calendar_view_week),
  month(iconData: Icons.calendar_view_month),
  // quarterMonth(iconData: Icons.date_range),
  // halfMonth(iconData: Icons.calendar_month),
  year(iconData: Icons.event_available),

  /// Days the user picked; the range itself is held next to the filter.
  custom(iconData: Icons.date_range),
  all(iconData: Icons.all_inclusive);

  const DateFilter({required this.iconData});

  final IconData iconData;

  /// Parses a value persisted via [name]; unknown or missing falls back to
  /// [all]. Matching by name keeps every case (including [day]) round-tripping.
  static DateFilter fromString(String? value) =>
      values.asNameMap()[value] ?? all;

  /// The period this filter shows around [now], as `[start, end)` local
  /// times; null for [all], and for [custom] without a [customRange]. A week
  /// starts on [firstWeekday]; [customRange] covers its first through its
  /// last day. Bounds are built from calendar fields, so they stay right
  /// across a daylight-saving change; testing an entry is then two
  /// comparisons instead of taking its date apart.
  (DateTime, DateTime)? periodAround(
    DateTime now, {
    required int firstWeekday,
    DateTimeRange? customRange,
  }) {
    final y = now.year;
    final m = now.month;
    final d = now.day;
    return switch (this) {
      all => null,
      year => (DateTime(y), DateTime(y + 1)),
      month => (DateTime(y, m), DateTime(y, m + 1)),
      week => (
          DateTime(y, m, d - (now.weekday - firstWeekday) % 7),
          DateTime(y, m, d - (now.weekday - firstWeekday) % 7 + 7),
        ),
      day => (DateTime(y, m, d), DateTime(y, m, d + 1)),
      custom => customRange == null
          ? null
          : (
              DateTime(
                customRange.start.year,
                customRange.start.month,
                customRange.start.day,
              ),
              DateTime(
                customRange.end.year,
                customRange.end.month,
                customRange.end.day + 1,
              ),
            ),
    };
  }
}
