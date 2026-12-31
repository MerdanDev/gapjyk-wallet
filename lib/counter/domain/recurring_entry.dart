import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

/// How often a [RecurringEntry] repeats.
enum Recurrence {
  daily,
  weekly,
  monthly,
  yearly;

  /// The value stored as [name], or null for one this version doesn't know.
  static Recurrence? tryParse(String? name) =>
      values.where((r) => r.name == name).firstOrNull;

  /// Never less than the days between two occurrences.
  int get _mostDays => switch (this) {
        daily => 1,
        weekly => 7,
        monthly => 31,
        yearly => 366,
      };
}

/// A rule that adds the same transaction again and again (rent, a salary).
///
/// The occurrences are counted from [anchorAt], not from one another, so a
/// rule for the 31st falls on the last day of a shorter month and is back on
/// the 31st after it. [nextAt] is the first one not added yet.
class RecurringEntry extends Equatable {
  const RecurringEntry({
    required this.uuid,
    required this.amountCents,
    required this.repeats,
    required this.anchorAt,
    required this.nextAt,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.categoryUuid,
    this.paused = false,
    this.deleted = false,
  });

  final String uuid;

  /// Whole cents: negative for an expense, positive for an income.
  final int amountCents;
  final String? description;
  final String? categoryUuid;
  final Recurrence repeats;
  final DateTime anchorAt;
  final DateTime nextAt;
  final bool paused;

  /// A deleted rule stays as a marker, so that merging an older backup
  /// doesn't bring it back.
  final bool deleted;
  final DateTime createdAt;

  /// When the user last changed the rule, which decides a merge. Adding an
  /// occurrence moves [nextAt] and leaves this alone.
  final DateTime updatedAt;

  /// The first occurrence later than [time].
  DateTime firstAfter(DateTime time) {
    final days = time.difference(anchorAt).inDays;
    var n = days <= 0 ? 0 : days ~/ repeats._mostDays;
    // One back: a clock change can round the days up.
    if (n > 0) n--;
    while (!_occurrence(n).isAfter(time)) {
      n++;
    }
    return _occurrence(n);
  }

  /// The occurrences to add at [now], oldest first.
  List<DateTime> dueAt(DateTime now) {
    if (paused || deleted) return const [];
    final due = <DateTime>[];
    for (var at = nextAt; !at.isAfter(now); at = firstAfter(at)) {
      due.add(at);
    }
    return due;
  }

  /// The uuid of the transaction added for [occurrence]. Always the same, so
  /// one already added (or added and deleted) is recognised after a restore.
  String entryUuid(DateTime occurrence) => const Uuid().v5(
        Namespace.url.value,
        '$uuid/${occurrence.year}-${occurrence.month}-${occurrence.day}',
      );

  DateTime _occurrence(int n) {
    final a = anchorAt;
    DateTime on(int year, int month, int day) => DateTime(
          year,
          month,
          day,
          a.hour,
          a.minute,
          a.second,
          a.millisecond,
          a.microsecond,
        );
    DateTime inMonth(int year, int month) {
      final lastDay = DateTime(year, month + 1, 0).day;
      return on(year, month, a.day < lastDay ? a.day : lastDay);
    }

    return switch (repeats) {
      Recurrence.daily => on(a.year, a.month, a.day + n),
      Recurrence.weekly => on(a.year, a.month, a.day + 7 * n),
      Recurrence.monthly => inMonth(a.year, a.month + n),
      Recurrence.yearly => inMonth(a.year + n, a.month),
    };
  }

  RecurringEntry copyWith({
    String? categoryUuid,
    DateTime? nextAt,
    bool? paused,
    bool? deleted,
    DateTime? updatedAt,
  }) =>
      RecurringEntry(
        uuid: uuid,
        amountCents: amountCents,
        description: description,
        categoryUuid: categoryUuid ?? this.categoryUuid,
        repeats: repeats,
        anchorAt: anchorAt,
        nextAt: nextAt ?? this.nextAt,
        paused: paused ?? this.paused,
        deleted: deleted ?? this.deleted,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  List<Object?> get props => [
        uuid,
        amountCents,
        description,
        categoryUuid,
        repeats,
        anchorAt,
        nextAt,
        paused,
        deleted,
        createdAt,
        updatedAt,
      ];
}
