part of 'bloc.dart';

abstract class CounterEvent extends Equatable {}

class InitEvent extends CounterEvent {
  @override
  List<Object?> get props => [true];
}

class IncomeExpenseEvent extends CounterEvent {
  IncomeExpenseEvent({
    required this.amount,
    this.category,
    this.description,
    this.updatedAt,
  }) : uuid = const Uuid().v1();

  final String uuid;
  final double amount;
  final String? description;
  final CounterCategory? category;

  /// Optional user-picked timestamp. When null the handler stamps `now`.
  final DateTime? updatedAt;
  @override
  List<Object?> get props => [uuid];
}

class UpdateIncomeExpenseEvent extends CounterEvent {
  UpdateIncomeExpenseEvent({
    required this.uuid,
    this.amount,
    this.category,
    this.description,
    this.updatedAt,
  });

  final String uuid;
  final double? amount;

  /// The new description. `null` keeps the current one; an empty (or
  /// whitespace-only) string clears it.
  final String? description;
  final CounterCategory? category;

  /// Optional user-picked timestamp. When null the handler stamps `now`.
  final DateTime? updatedAt;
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
  RemoveEvent(this.uuid);
  final String uuid;

  @override
  List<Object?> get props => [uuid];
}

class ChangeDateFilter extends CounterEvent {
  ChangeDateFilter(this.dateFilter);
  final DateFilter dateFilter;

  @override
  List<Object?> get props => [dateFilter];
}

/// Sets the free-text search query used to filter the transaction list by
/// description, category name, amount or date. An empty query clears the
/// search.
class ChangeSearchQuery extends CounterEvent {
  ChangeSearchQuery(this.query);
  final String query;

  @override
  List<Object?> get props => [query];
}

/// A category was edited. Entries only hold its uuid, so nothing is
/// rewritten; the filtered list is rebuilt because search matches names.
class CategoriesChanged extends CounterEvent {
  @override
  List<Object?> get props => [];
}

class CategoryDelete extends CounterEvent {
  CategoryDelete({required this.uuid});
  final String uuid;

  @override
  List<Object?> get props => [uuid];
}

class RestoreBackUp extends CounterEvent {
  RestoreBackUp({required this.list, this.replace = false});
  final List<IncomeExpense> list;

  /// Whether [list] replaces every current entry instead of being merged in
  /// (the more recent edit wins per uuid). Restore the backup's categories
  /// first: an entry whose category is unknown gets the fallback one.
  final bool replace;

  @override
  List<Object?> get props => [list, replace];
}

/// Replaces the current entries with the one-time snapshot taken before the
/// title→category migration. A recovery path for upgrading users.
class RestorePreUpdateBackup extends CounterEvent {
  @override
  List<Object?> get props => [true];
}
