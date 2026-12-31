import 'dart:async';

import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

/// Alerts that a change moved [category]'s spend this month, or with null all
/// of it, from [spentBefore] to [spentAfter], both in cents.
typedef BudgetNotifier = Future<void> Function({
  required CounterCategory? category,
  required int spentBefore,
  required int spentAfter,
});

/// Raises the budget alerts for the user's own edits.
///
/// `CounterBloc` wraps adding, editing and recategorizing entries in [check];
/// restores and the launch migration are not wrapped, so they never alert.
class BudgetAlerts {
  /// [notifier] replaces the notification; tests pass one to observe alerts.
  BudgetAlerts({
    required BudgetCubit budgets,
    required CounterCategoryCubit categories,
    required LocalizationCubit localization,
    required CurrencyCubit currency,
    required HideAmountsCubit hideAmounts,
    BudgetNotifier? notifier,
  })  : _budgets = budgets,
        _categories = categories,
        _localization = localization,
        _currency = currency,
        _hideAmounts = hideAmounts {
    _notifier = notifier ?? _notify;
  }

  final BudgetCubit _budgets;
  final CounterCategoryCubit _categories;
  final LocalizationCubit _localization;
  final CurrencyCubit _currency;
  final HideAmountsCubit _hideAmounts;
  late final BudgetNotifier _notifier;

  /// Runs [change] on [entries], then reports every category whose spend
  /// this month it raised. Only an expense dated this month counts, so a
  /// backdated one never alerts.
  void check(List<IncomeExpense> entries, void Function() change) {
    final before = _spentByCategory(entries, _categories);
    change();
    final after = _spentByCategory(entries, _categories);
    for (final MapEntry(key: uuid, value: spent) in after.entries) {
      final spentBefore = before[uuid] ?? 0;
      if (spent <= spentBefore) continue;
      final category = _categories.byUuid(uuid);
      // The total comes without a category; so does a category that is gone.
      if (category == null &&
          (uuid != overallBudgetId || _budgets.overall == null)) {
        continue;
      }
      unawaited(
        _notifier(
          category: category,
          spentBefore: spentBefore,
          spentAfter: spent,
        ),
      );
    }
  }

  /// [spentThisMonth] for every category at once: a subcategory's spend
  /// counts toward its parent too, as the parent's budget covers it. The
  /// month's total is under [overallBudgetId].
  static Map<String, int> _spentByCategory(
    List<IncomeExpense> entries,
    CounterCategoryCubit categories,
  ) {
    final now = DateTime.now();
    final spent = <String, int>{};
    var total = 0;
    for (final e in entries) {
      final uuid = e.categoryUuid;
      if (e.amountCents >= 0 || !isSameMonth(now, e.occurredAt)) continue;
      total += e.amountCents.abs();
      if (uuid == null) continue;
      spent[uuid] = (spent[uuid] ?? 0) + e.amountCents.abs();
    }
    // Once per category, not per entry: this runs twice on every edit.
    for (final uuid in spent.keys.toList()) {
      final parent = categories.byUuid(uuid)?.parentUuid;
      if (parent != null) spent[parent] = (spent[parent] ?? 0) + spent[uuid]!;
    }
    return spent..[overallBudgetId] = total;
  }

  /// The app's budget alert: a local notification in the chosen language
  /// and currency.
  Future<void> _notify({
    required CounterCategory? category,
    required int spentBefore,
    required int spentAfter,
  }) =>
      maybeNotifyBudgetThreshold(
        category: category,
        budget: _budgets.budgetFor(category?.uuid ?? overallBudgetId),
        spentBefore: spentBefore,
        spentAfter: spentAfter,
        l10n: lookupAppLocalizations(_localization.state),
        amountText: amountTextFor(_currency.state, hidden: _hideAmounts.state),
      );
}

/// Fraction of the limit that raises the "approaching" alert.
const double _budgetWarnRatio = 0.8;

/// Fires a local notification when a new expense pushes [category]'s (null:
/// the whole month's) month-to-date spend across its budget's 100% or 80%
/// threshold.
///
/// Only the highest threshold newly crossed is announced (so a single large
/// expense that blows straight past both shows one "over budget" alert, not
/// two). Nothing fires when the category has no budget or the threshold was
/// already crossed before this expense. Best-effort: notification failures are
/// swallowed so they can never disrupt saving a transaction.
Future<void> maybeNotifyBudgetThreshold({
  required CounterCategory? category,
  required CategoryBudget? budget,
  required int spentBefore,
  required int spentAfter,
  required AppLocalizations l10n,
  required AmountText amountText,
}) async {
  if (budget == null) return;
  final limit = budget.limitCents;
  if (limit <= 0) return;

  final warnAt = limit * _budgetWarnRatio;
  bool crossed(num threshold) =>
      spentBefore < threshold && spentAfter >= threshold;

  final name = category?.displayName(l10n);
  String? title;
  String? body;
  var id = (category?.uuid ?? overallBudgetId).hashCode & 0x7fffffff;
  if (crossed(limit)) {
    title = name == null
        ? l10n.overallBudgetOverTitle
        : l10n.budgetAlertOverTitle(name);
    body = name == null
        ? l10n.overallBudgetOverBody(amountText(limit))
        : l10n.budgetAlertOverBody(name, amountText(limit));
  } else if (crossed(warnAt)) {
    final spent = amountText(spentAfter);
    title = name == null
        ? l10n.overallBudgetWarnTitle
        : l10n.budgetAlertWarnTitle(name);
    body = name == null
        ? l10n.overallBudgetWarnBody(spent, amountText(limit))
        : l10n.budgetAlertWarnBody(name, spent, amountText(limit));
    // Distinct id from the "over" alert so the warning is not overwritten if
    // both fire across separate expenses in the same month.
    id ^= 1;
  } else {
    return;
  }

  try {
    await NotificationService().showNotification(
      id: id,
      title: title,
      body: body,
    );
  } on Object {
    // Ignore: a failed budget alert must never block recording an expense.
  }
}
