import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/income_expense.dart';

/// Whether an entry adds money or spends it, read from its sign.
enum EntryKind {
  income,
  expense;

  static EntryKind of(IncomeExpense entry) =>
      entry.amountCents < 0 ? expense : income;

  static EntryKind? fromName(String? name) => values.asNameMap()[name];
}

/// The list filters besides the date and the free-text search: kind,
/// categories and an amount range. Each part left unset lets everything
/// through, so [none] matches every entry.
class TransactionCriteria extends Equatable {
  const TransactionCriteria({
    this.kind,
    this.categoryUuids = const {},
    this.minCents,
    this.maxCents,
  });

  factory TransactionCriteria.fromJson(Map<String, dynamic> json) {
    return TransactionCriteria(
      kind: EntryKind.fromName(json['kind'] as String?),
      categoryUuids: {
        for (final uuid in (json['categoryUuids'] as List<dynamic>? ?? []))
          uuid as String,
      },
      minCents: json['minCents'] as int?,
      maxCents: json['maxCents'] as int?,
    );
  }

  static const none = TransactionCriteria();

  /// Income or expense only; null for both.
  final EntryKind? kind;

  /// Entries in any of these categories; empty for any category.
  final Set<String> categoryUuids;

  /// Bounds on the amount's size (an expense of 12.50 counts as 12.50), both
  /// inclusive; null for no bound.
  final int? minCents;
  final int? maxCents;

  bool get isEmpty =>
      kind == null &&
      categoryUuids.isEmpty &&
      minCents == null &&
      maxCents == null;

  bool matches(IncomeExpense entry) {
    if (kind != null && EntryKind.of(entry) != kind) return false;
    if (categoryUuids.isNotEmpty &&
        !categoryUuids.contains(entry.categoryUuid)) {
      return false;
    }
    final size = entry.amountCents.abs();
    if (minCents != null && size < minCents!) return false;
    if (maxCents != null && size > maxCents!) return false;
    return true;
  }

  /// A copy where each `clear…` flag unsets that part; a non-null argument
  /// replaces it.
  TransactionCriteria copyWith({
    EntryKind? kind,
    bool clearKind = false,
    Set<String>? categoryUuids,
    int? minCents,
    bool clearMin = false,
    int? maxCents,
    bool clearMax = false,
  }) {
    return TransactionCriteria(
      kind: clearKind ? null : kind ?? this.kind,
      categoryUuids: categoryUuids ?? this.categoryUuids,
      minCents: clearMin ? null : minCents ?? this.minCents,
      maxCents: clearMax ? null : maxCents ?? this.maxCents,
    );
  }

  /// Only the categories [exists] accepts: a deleted category's uuid would
  /// otherwise hide every entry that was moved out of it.
  TransactionCriteria withCategoriesWhere(bool Function(String uuid) exists) {
    final kept = categoryUuids.where(exists).toSet();
    return kept.length == categoryUuids.length
        ? this
        : copyWith(categoryUuids: kept);
  }

  Map<String, dynamic> toJson() => {
        if (kind != null) 'kind': kind!.name,
        if (categoryUuids.isNotEmpty) 'categoryUuids': categoryUuids.toList(),
        if (minCents != null) 'minCents': minCents,
        if (maxCents != null) 'maxCents': maxCents,
      };

  @override
  List<Object?> get props => [kind, categoryUuids, minCents, maxCents];
}

/// A named set of filters the user saved to apply again in one tap: the
/// period and the [criteria]. The search text is not part of it.
class SavedFilter extends Equatable {
  const SavedFilter({
    required this.id,
    required this.name,
    required this.dateFilter,
    this.customRange,
    this.criteria = TransactionCriteria.none,
  });

  factory SavedFilter.fromJson(Map<String, dynamic> json) {
    final dateFilter = DateFilter.fromString(json['dateFilter'] as String?);
    final range = json['customRange'] as Map<String, dynamic>?;
    return SavedFilter(
      id: json['id'] as String,
      name: json['name'] as String,
      dateFilter: dateFilter,
      customRange: range == null ? null : dateRangeFromJson(range),
      criteria: TransactionCriteria.fromJson(
        json['criteria'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }

  final String id;
  final String name;
  final DateFilter dateFilter;

  /// The days [DateFilter.custom] covers; null for the other filters.
  final DateTimeRange? customRange;
  final TransactionCriteria criteria;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'dateFilter': dateFilter.name,
        if (customRange != null) 'customRange': dateRangeToJson(customRange!),
        'criteria': criteria.toJson(),
      };

  @override
  List<Object?> get props => [id, name, dateFilter, customRange, criteria];
}

/// A range of days as `{start, end}` dates (`yyyy-MM-dd`): only the days
/// matter, and a date carries no time zone to shift it.
Map<String, String> dateRangeToJson(DateTimeRange range) => {
      'start': _day(range.start),
      'end': _day(range.end),
    };

DateTimeRange? dateRangeFromJson(Map<String, dynamic> json) {
  final start = DateTime.tryParse(json['start'] as String? ?? '');
  final end = DateTime.tryParse(json['end'] as String? ?? '');
  if (start == null || end == null || end.isBefore(start)) return null;
  return DateTimeRange(start: start, end: end);
}

String _day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
