import 'package:equatable/equatable.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';

/// The ways to draw a month's categories.
enum CategoryChart { treemap, donut, bars }

/// One category's part of a month's expenses or income.
class CategoryShare extends Equatable {
  const CategoryShare({
    required this.category,
    required this.cents,
    this.limitCents,
  });

  final CounterCategory category;

  /// What was spent or earned, positive.
  final int cents;

  /// The category's monthly budget; null without one, and for income.
  final int? limitCents;

  bool get over => limitCents != null && cents > limitCents!;

  @override
  List<Object?> get props => [category, cents, limitCents];
}

/// Income and expense, both in positive cents, of the [entries] dated in
/// [period] (`[start, end)`; null for all of them).
({int income, int expense}) totalsIn(
  Iterable<IncomeExpense> entries,
  (DateTime, DateTime)? period,
) {
  var income = 0;
  var expense = 0;
  for (final e in entries) {
    if (!_isIn(e, period)) continue;
    if (e.amountCents > 0) {
      income += e.amountCents;
    } else {
      expense -= e.amountCents;
    }
  }
  return (income: income, expense: expense);
}

/// The month, as `[start, end)`, the chart widgets show: [now]'s, or while
/// that has no expenses the latest one before it that does, so that they
/// aren't blank at the start of every month.
(DateTime, DateTime) latestExpenseMonth(
  Iterable<IncomeExpense> entries,
  DateTime now,
) {
  final end = DateTime(now.year, now.month + 1);
  DateTime? latest;
  for (final e in entries) {
    final at = e.occurredAt;
    if (e.amountCents < 0 &&
        at.isBefore(end) &&
        (latest == null || at.isAfter(latest))) {
      latest = at;
    }
  }
  final month = latest ?? now;
  return (
    DateTime(month.year, month.month),
    DateTime(month.year, month.month + 1)
  );
}

/// The categories of the [entries] of one [type] dated in [period], largest
/// first. A subcategory counts towards its parent, as it does for budgets.
/// [resolve] is `CounterCategoryCubit.resolve`, [budgetFor] is
/// `BudgetCubit.budgetFor`.
List<CategoryShare> categoryBreakdown(
  Iterable<IncomeExpense> entries, {
  required CategoryType type,
  required CounterCategory? Function(String? uuid) resolve,
  required CategoryBudget? Function(String uuid) budgetFor,
  (DateTime, DateTime)? period,
}) {
  final isExpense = type == CategoryType.expense;
  final cents = <String?, int>{};
  for (final e in entries) {
    if (e.amountCents == 0 || (e.amountCents < 0) != isExpense) continue;
    if (!_isIn(e, period)) continue;
    cents[e.categoryUuid] = (cents[e.categoryUuid] ?? 0) + e.amountCents.abs();
  }

  final categories = <String, CounterCategory>{};
  final totals = <String, int>{};
  for (final MapEntry(key: uuid, value: sum) in cents.entries) {
    final own = resolve(uuid);
    if (own == null) continue;
    final category = resolve(own.parentUuid) ?? own;
    categories[category.uuid] = category;
    totals[category.uuid] = (totals[category.uuid] ?? 0) + sum;
  }
  return [
    for (final MapEntry(key: uuid, value: sum) in totals.entries)
      CategoryShare(
        category: categories[uuid]!,
        cents: sum,
        limitCents: isExpense ? budgetFor(uuid)?.limitCents : null,
      ),
  ]..sort((a, b) => b.cents.compareTo(a.cents));
}

bool _isIn(IncomeExpense e, (DateTime, DateTime)? period) =>
    period == null ||
    (!e.occurredAt.isBefore(period.$1) && e.occurredAt.isBefore(period.$2));
