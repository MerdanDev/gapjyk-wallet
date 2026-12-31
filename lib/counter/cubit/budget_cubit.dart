import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// Holds the per-category monthly spending limits.
///
/// Budgets are keyed by category uuid; a category has at most one budget,
/// which covers its subcategories too. It watches the category cubit:
/// deleting a category drops its budget, merging one moves it.
class BudgetCubit extends Cubit<List<CategoryBudget>> {
  BudgetCubit(this._repository, this._categoryCubit)
      : super(_repository.getCategoryBudgetList()) {
    _categories = _categoryCubit.stream.listen((_) => pruneOrphans());
    // Duplicate categories folded at launch take their budgets along.
    pruneOrphans();
  }

  final CounterRepository _repository;
  final CounterCategoryCubit _categoryCubit;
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

  /// The limit on all of a month's spending, or null if none is set.
  CategoryBudget? get overall => budgetFor(overallBudgetId);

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

  /// Replaces every budget with [incoming] (a restore in "replace" mode).
  void replaceAll(List<CategoryBudget> incoming) {
    final update = [...incoming];
    _repository.setCategoryBudgetList(update);
    emit(update);
  }

  /// Merges the budgets from a restored backup into the current set. Matched by
  /// category uuid, keeping whichever record was updated more recently
  /// (last-write-wins), and appending budgets for categories not yet present.
  void restoreBackup(List<CategoryBudget> incoming) {
    if (incoming.isEmpty) return;
    final update = [...state];
    for (final raw in incoming) {
      // A backup category matched to a local twin: its budget goes there.
      final uuid = _categoryCubit.resolve(raw.categoryUuid)?.uuid;
      final budget = uuid == null || uuid == raw.categoryUuid
          ? raw
          : raw.copyWith(categoryUuid: uuid);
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

  /// Moves the budget of a merged category to the one it was merged into
  /// (unless that has its own) and drops budgets whose category no longer
  /// exists, so a deleted category does not leave an orphan limit behind.
  /// Runs on every category change.
  void pruneOrphans() {
    final categories = _categoryCubit;
    final taken = {
      for (final b in state)
        if (categories.byUuid(b.categoryUuid) != null) b.categoryUuid,
    };
    final update = <CategoryBudget>[];
    for (final b in state) {
      if (b.categoryUuid == overallBudgetId) {
        update.add(b);
        continue;
      }
      final category = categories.resolve(b.categoryUuid);
      if (category == null) continue;
      if (category.uuid == b.categoryUuid) {
        update.add(b);
      } else if (taken.add(category.uuid)) {
        update.add(b.copyWith(categoryUuid: category.uuid));
      }
    }
    if (listEquals(update, state)) return;
    _repository.setCategoryBudgetList(update);
    emit(update);
  }
}

/// Total spent this calendar month in [categoryUuids] (a category and its
/// subcategories, see `CounterCategoryCubit.withChildren`) in [entries], in
/// positive cents. Sums only expenses (stored as negative amounts) dated in
/// the current month.
int spentThisMonth(
  Iterable<IncomeExpense> entries,
  Set<String> categoryUuids,
) {
  final now = DateTime.now();
  // Most categories have no subcategories: a plain comparison then, which
  // is twice as fast as the set lookup over a long list.
  final only = categoryUuids.length == 1 ? categoryUuids.first : null;
  var total = 0;
  for (final e in entries) {
    final uuid = e.categoryUuid;
    if ((only != null ? uuid == only : categoryUuids.contains(uuid)) &&
        e.amountCents < 0 &&
        isSameMonth(now, e.occurredAt)) {
      total += e.amountCents.abs();
    }
  }
  return total;
}

/// All of this calendar month's spending in [entries], in positive cents.
int totalSpentThisMonth(Iterable<IncomeExpense> entries) {
  final now = DateTime.now();
  return totalSpent(entries.where((e) => isSameMonth(now, e.occurredAt)));
}

/// The expenses among [entries], in positive cents.
int totalSpent(Iterable<IncomeExpense> entries) => entries.fold(
      0,
      (total, e) => e.amountCents < 0 ? total - e.amountCents : total,
    );
