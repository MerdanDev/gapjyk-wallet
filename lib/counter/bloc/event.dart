part of 'bloc.dart';

abstract class CounterEvent extends Equatable {}

class InitEvent extends CounterEvent {
  @override
  List<Object?> get props => [true];
}

class IncomeExpenseEvent extends CounterEvent {
  IncomeExpenseEvent({
    required this.amountCents,
    this.category,
    this.description,
    this.updatedAt,
    this.receiptImage,
  }) : uuid = const Uuid().v1();

  final String uuid;

  /// Whole cents: negative for an expense.
  final int amountCents;
  final String? description;
  final CounterCategory? category;

  /// Optional user-picked timestamp. When null the handler stamps `now`.
  final DateTime? updatedAt;

  /// File name of the attached receipt photo.
  final String? receiptImage;

  @override
  List<Object?> get props => [uuid];
}

/// Adds the transactions a recurring rule has come due for. One already
/// there, or deleted since, is skipped.
class PostRecurringEvent extends CounterEvent {
  PostRecurringEvent(this.entries);

  final List<IncomeExpense> entries;
  final Completer<void> _saved = Completer<void>();

  /// Completes once the entries are handed to the database's write queue.
  Future<void> get saved => _saved.future;

  @override
  List<Object?> get props => [entries];
}

class UpdateIncomeExpenseEvent extends CounterEvent {
  UpdateIncomeExpenseEvent({
    required this.uuid,
    this.amountCents,
    this.category,
    this.description,
    this.updatedAt,
    this.receiptImage,
  });

  final String uuid;

  /// Whole cents. `null` keeps the current amount.
  final int? amountCents;

  /// The new description. `null` keeps the current one; an empty (or
  /// whitespace-only) string clears it.
  final String? description;
  final CounterCategory? category;

  /// Optional user-picked timestamp. When null the handler stamps `now`.
  final DateTime? updatedAt;

  /// The new receipt photo's file name. `null` keeps the current photo; an
  /// empty string removes it.
  final String? receiptImage;

  @override
  List<Object?> get props => [uuid];
}

class SelectUpdateCategory extends CounterEvent {
  SelectUpdateCategory({
    required this.uuids,
    required this.category,
  });

  final List<String> uuids;
  final CounterCategory category;
  @override
  List<Object?> get props => [uuids];
}

class RemoveEvent extends CounterEvent {
  RemoveEvent(this.uuid, {this.undoable = false});
  final String uuid;

  /// Leaves the receipt photo for [UndoRemoveEvent]; a [RemoveFinalEvent]
  /// follows when the offer to undo is over.
  final bool undoable;

  @override
  List<Object?> get props => [uuid, undoable];
}

/// Puts back an entry removed with [RemoveEvent].
class UndoRemoveEvent extends CounterEvent {
  UndoRemoveEvent(this.entry);
  final IncomeExpense entry;

  @override
  List<Object?> get props => [entry];
}

/// Deletes the photo an undoable [RemoveEvent] left behind.
class RemoveFinalEvent extends CounterEvent {
  RemoveFinalEvent(this.entry);
  final IncomeExpense entry;

  @override
  List<Object?> get props => [entry];
}

/// The category list changed. Entries of a deleted category move to the
/// fallback.
class CategoriesChanged extends CounterEvent {
  @override
  List<Object?> get props => [];
}

class RestoreBackUp extends CounterEvent {
  RestoreBackUp({
    required this.list,
    this.deletions = const [],
    this.replace = false,
  });
  final List<IncomeExpense> list;

  /// The backup's delete markers. In a merge they delete local entries not
  /// edited since; either way our own markers are kept, so a merge never
  /// brings back an entry deleted after the backup was taken.
  final List<EntryDeletion> deletions;

  /// Whether [list] replaces every current entry instead of being merged in
  /// (the most recent change wins per uuid). Restore the backup's categories
  /// first: an entry whose category is unknown gets the fallback one.
  final bool replace;

  @override
  List<Object?> get props => [list, deletions, replace];
}

/// Replaces the current entries with the one-time snapshot taken before the
/// title→category migration. A recovery path for upgrading users.
class RestorePreUpdateBackup extends CounterEvent {
  @override
  List<Object?> get props => [true];
}
