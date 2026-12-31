import 'package:equatable/equatable.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';

/// An amount in one month and in the month before, in positive cents.
class MonthChange extends Equatable {
  const MonthChange({required this.before, required this.now});

  final int before;
  final int now;

  int get difference => now - before;

  /// The change in whole percent; null when there was nothing before.
  int? get percent => before == 0 ? null : (difference * 100 / before).round();

  @override
  List<Object?> get props => [before, now];
}

/// How a month compares with the one before it.
class MonthComparison extends Equatable {
  const MonthComparison({
    required this.income,
    required this.expense,
    required this.categories,
    required this.sameDays,
  });

  final MonthChange income;
  final MonthChange expense;

  /// The expense categories whose spending changed, the most changed first.
  final List<(CounterCategory, MonthChange)> categories;

  /// Whether the month before counts only up to the same day, because this
  /// one isn't over.
  final bool sameDays;

  @override
  List<Object?> get props => [income, expense, categories, sameDays];
}

/// Compares the entries of [month] with those of the month before it.
///
/// While [month] is still running at [now], the month before counts only up to
/// the same day of the month: against a whole one, every month would look
/// cheap until its end. [resolve] is `CounterCategoryCubit.resolve`; a
/// subcategory counts towards its parent, as it does for budgets.
MonthComparison compareMonths({
  required DateTime month,
  required Iterable<IncomeExpense> entries,
  required Iterable<IncomeExpense> before,
  required DateTime now,
  required CounterCategory? Function(String? uuid) resolve,
}) {
  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  final sameDays =
      now.year == month.year && now.month == month.month && now.day < lastDay;
  final counted =
      sameDays ? before.where((e) => e.occurredAt.day <= now.day) : before;

  final current = _Sums(entries, resolve);
  final previous = _Sums(counted, resolve);
  final categories = [
    for (final category
        in {...previous.categories, ...current.categories}.values)
      (
        category,
        MonthChange(
          before: previous.cents[category.uuid] ?? 0,
          now: current.cents[category.uuid] ?? 0,
        ),
      ),
  ]
    ..removeWhere((c) => c.$2.difference == 0)
    ..sort(
      (a, b) => b.$2.difference.abs().compareTo(a.$2.difference.abs()),
    );
  return MonthComparison(
    income: MonthChange(before: previous.income, now: current.income),
    expense: MonthChange(before: previous.expense, now: current.expense),
    categories: categories,
    sameDays: sameDays,
  );
}

class _Sums {
  _Sums(
    Iterable<IncomeExpense> entries,
    CounterCategory? Function(String? uuid) resolve,
  ) {
    for (final e in entries) {
      if (e.amountCents >= 0) {
        income += e.amountCents;
        continue;
      }
      expense -= e.amountCents;
      final own = resolve(e.categoryUuid);
      if (own == null) continue;
      final category = resolve(own.parentUuid) ?? own;
      categories[category.uuid] = category;
      cents[category.uuid] = (cents[category.uuid] ?? 0) - e.amountCents;
    }
  }

  int income = 0;
  int expense = 0;
  final categories = <String, CounterCategory>{};
  final cents = <String, int>{};
}
