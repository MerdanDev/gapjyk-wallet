import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// Holds the per-category monthly spending limits.
///
/// Budgets are keyed by category uuid; a category has at most one budget.
/// Deleting a category drops its budget: it watches the category cubit.
class BudgetCubit extends Cubit<List<CategoryBudget>> {
  BudgetCubit(this._repository, CounterCategoryCubit categories)
      : super(_repository.getCategoryBudgetList()) {
    _categories = categories.stream.listen(pruneOrphans);
  }

  final CounterRepository _repository;
  late final StreamSubscription<List<CounterCategory>> _categories;

  @override
  Future<void> close() async {
    await _categories.cancel();
    return super.close();
  }

  /// The budget for [categoryUuid], or null if none is set.
  CategoryBudget? budgetFor(String categoryUuid) {
    for (final b in state) {
      if (b.categoryUuid == categoryUuid) return b;
    }
    return null;
  }

  /// Creates or updates the monthly limit for [categoryUuid], in cents. A
  /// non-positive limit clears the budget instead (treated as "no limit").
  void setBudget({required String categoryUuid, required int limitCents}) {
    if (limitCents <= 0) {
      removeBudget(categoryUuid);
      return;
    }
    final now = DateTime.now();
    final existing = budgetFor(categoryUuid);
    final update = [...state];
    if (existing == null) {
      update.add(
        CategoryBudget(
          categoryUuid: categoryUuid,
          limitCents: limitCents,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } else {
      final index = update.indexWhere((b) => b.categoryUuid == categoryUuid);
      update[index] = existing.copyWith(
        limitCents: limitCents,
        updatedAt: now,
      );
    }
    _repository.setCategoryBudgetList(update);
    emit(update);
  }

  void removeBudget(String categoryUuid) {
    final update = [...state]
      ..removeWhere((b) => b.categoryUuid == categoryUuid);
    if (update.length == state.length) return;
    _repository.setCategoryBudgetList(update);
    emit(update);
  }

  /// Merges the budgets from a restored backup into the current set. Matched by
  /// category uuid, keeping whichever record was updated more recently
  /// (last-write-wins), and appending budgets for categories not yet present.
  /// Replaces every budget with [incoming] (a restore in "replace" mode).
  void replaceAll(List<CategoryBudget> incoming) {
    final update = [...incoming];
    _repository.setCategoryBudgetList(update);
    emit(update);
  }

  void restoreBackup(List<CategoryBudget> incoming) {
    if (incoming.isEmpty) return;
    final update = [...state];
    for (final budget in incoming) {
      final index =
          update.indexWhere((b) => b.categoryUuid == budget.categoryUuid);
      if (index == -1) {
        update.add(budget);
      } else if (budget.updatedAt.isAfter(update[index].updatedAt)) {
        update[index] = budget;
      }
    }
    _repository.setCategoryBudgetList(update);
    emit(update);
  }

  /// Drops budgets whose category no longer exists, so a deleted category does
  /// not leave an orphan limit behind. Runs on every category change.
  void pruneOrphans(List<CounterCategory> categories) {
    final ids = categories.map((c) => c.uuid).toSet();
    final update = state.where((b) => ids.contains(b.categoryUuid)).toList();
    if (update.length == state.length) return;
    _repository.setCategoryBudgetList(update);
    emit(update);
  }
}

/// Total spent this calendar month against [categoryUuid] in [entries], in
/// positive cents. Sums only expenses (stored as negative amounts) dated in
/// the current month.
int spentThisMonth(Iterable<IncomeExpense> entries, String categoryUuid) {
  final now = DateTime.now();
  var total = 0;
  for (final e in entries) {
    if (e.categoryUuid == categoryUuid &&
        e.amountCents < 0 &&
        isSameMonth(now, e.occurredAt)) {
      total += e.amountCents.abs();
    }
  }
  return total;
}
