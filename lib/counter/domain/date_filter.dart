import 'package:flutter/material.dart';

enum DateFilter {
  day(iconData: Icons.calendar_view_day),
  week(iconData: Icons.calendar_view_week),
  month(iconData: Icons.calendar_view_month),
  // quarterMonth(iconData: Icons.date_range),
  // halfMonth(iconData: Icons.calendar_month),
  year(iconData: Icons.event_available),
  all(iconData: Icons.all_inclusive);

  const DateFilter({required this.iconData});

  final IconData iconData;

  /// Parses a value persisted via [name]; unknown or missing falls back to
  /// [all]. Matching by name keeps every case (including [day]) round-tripping.
  static DateFilter fromString(String? value) =>
      values.asNameMap()[value] ?? all;
}
