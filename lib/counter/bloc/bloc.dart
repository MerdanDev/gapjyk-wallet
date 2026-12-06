import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

part 'event.dart';
part 'state.dart';

/// Alerts that a change moved [category]'s spend this month from
/// [spentBefore] to [spentAfter].
typedef BudgetNotifier = Future<void> Function({
  required CounterCategory category,
  required double spentBefore,
  required double spentAfter,
});

/// Every transaction, plus the date filter and search applied to them.
///
/// Reacts to the other state rather than being called by it: a category
/// change re-checks entries against the category list (a deleted category's
/// entries move to the fallback) and re-runs search; a new first day of the
/// week re-runs the date filter.
class CounterBloc extends Bloc<CounterEvent, CounterState> {
  /// [budgetNotifier] raises budget alerts; tests pass one to observe them.
  CounterBloc({
    required CounterRepository repository,
    required CounterCategoryCubit categories,
    required BudgetCubit budgets,
    required WeekStartCubit weekStart,
    required LocalizationCubit localization,
    required CurrencyCubit currency,
    BudgetNotifier? budgetNotifier,
  })  : _repository = repository,
        _categories = categories,
        _budgets = budgets,
        _weekStart = weekStart,
        _localization = localization,
        _currency = currency,
        super(
          const CounterState(
            data: [],
            dateFilter: DateFilter.all,
            loading: true,
          ),
        ) {
    _budgetNotifier = budgetNotifier ?? _notifyBudget;
    on<InitEvent>(
      (event, emit) {
        final migrationDone =
            SingletonSharedPreference.loadTitleCategoryMigrationDone();

        // Before the title→category migration first rewrites the store, keep a
        // one-time snapshot of the original raw JSON as a recovery net for
        // upgrading users (who never see onboarding again).
        if (!migrationDone) {
          final raw = SingletonSharedPreference.loadIncomeExpenseList();
          if (raw != null && raw.isNotEmpty) {
            SingletonSharedPreference.setIncomeExpenseBackup(raw);
          }
        }

        // get data from cache;
        final dataFromCache = _repository.getIncomeExpenseList();
        // Migration: entries without a (known) category get the
        // type-appropriate fallback so the list always has a label. (Legacy
        // `title` text is already folded into the description by
        // IncomeExpense.fromMap.)
        final withCategories = _withDefaultCategories(dataFromCache);
        final migrated = !listEquals(withCategories, dataFromCache);
        data.addAll(withCategories);
        // Persist a clean store on the first migrated launch (drops legacy
        // `title` keys, folds them into descriptions, fills default
        // categories), and on any later launch that still had to fill a gap.
        if (!migrationDone || migrated) {
          _repository.setIncomeExpenseList(data);
        }
        if (!migrationDone) {
          SingletonSharedPreference.setTitleCategoryMigrationDone(value: true);
        }
        // get date filter from cache;
        dateFilter = _repository.getDateFilter();
        // complete loading;
        emit(_loaded());
      },
    );
    on<IncomeExpenseEvent>((event, emit) {
      final now = DateTime.now();
      final category = event.category ??
          defaultCategoryFor(
            event.amount < 0 ? CategoryType.expense : CategoryType.income,
            _categories.state,
          );
      final occurredAt = event.updatedAt ?? now;
      // Budgets track the current month, so only an expense dated this month
      // can cross a threshold; a backdated one must not raise an alert.
      final countsTowardBudget =
          event.amount < 0 && isSameMonth(now, occurredAt);
      // Snapshot the month-to-date spend before this entry lands so a budget
      // threshold crossing can be detected (expenses are negative amounts).
      final spentBefore =
          countsTowardBudget ? spentThisMonth(data, category.uuid) : 0.0;
      data.add(
        IncomeExpense(
          uuid: event.uuid,
          amount: event.amount,
          categoryUuid: category.uuid,
          description: event.description,
          createdAt: now,
          // User-editable "time" maps to updatedAt; falls back to now.
          updatedAt: occurredAt,
          editedAt: now,
        ),
      );

      _repository.setIncomeExpenseList(data);
      if (countsTowardBudget) {
        unawaited(
          _budgetNotifier(
            category: category,
            spentBefore: spentBefore,
            spentAfter: spentBefore + event.amount.abs(),
          ),
        );
      }
      emit(_loaded());
    });

    on<UpdateIncomeExpenseEvent>(
      (event, emit) {
        final now = DateTime.now();
        final index = data.indexWhere((element) => element.uuid == event.uuid);
        // Gone already (e.g. deleted while its edit dialog was open): nothing
        // to update. firstWhere used to throw here.
        if (index == -1) return;
        final element = data[index];
        // Built directly rather than via copyWith, which can't set a field
        // back to null — an emptied description must actually clear.
        final description = event.description == null
            ? element.description
            : (event.description!.trim().isEmpty ? null : event.description);
        final categoryUuid = event.category?.uuid ?? element.categoryUuid;
        _withBudgetCheck(categoryUuid, () {
          data
            ..removeAt(index)
            ..insert(
              index,
              IncomeExpense(
                uuid: element.uuid,
                amount: event.amount ?? element.amount,
                categoryUuid: categoryUuid,
                description: description,
                createdAt: element.createdAt,
                // Edited "time" is updatedAt; createdAt is left untouched.
                updatedAt: event.updatedAt ?? now,
                editedAt: now,
              ),
            );
        });

        _repository.setIncomeExpenseList(data);
        emit(_loaded());
      },
    );

    on<SelectUpdateCategory>(
      (event, emit) {
        final now = DateTime.now();
        _withBudgetCheck(event.category.uuid, () {
          for (final uuid in event.uuids) {
            final index = data.indexWhere((element) => element.uuid == uuid);
            // Skip entries deleted since they were selected.
            if (index == -1) continue;
            final element = data[index];
            data
              ..removeAt(index)
              ..insert(
                index,
                // updatedAt is the transaction's picked time, so
                // recategorizing must leave it alone or the entry would jump
                // to today.
                element.copyWith(
                  categoryUuid: event.category.uuid,
                  editedAt: now,
                ),
              );
          }
        });

        _repository.setIncomeExpenseList(data);
        emit(_loaded());
      },
    );

    on<RemoveEvent>(
      (event, emit) {
        data.removeWhere((element) => element.uuid == event.uuid);

        _repository.setIncomeExpenseList(data);
        emit(_loaded());
      },
    );

    on<ChangeDateFilter>((event, emit) {
      dateFilter = event.dateFilter;
      _repository.setDateFilter(event.dateFilter);
      emit(_loaded());
    });

    on<ChangeSearchQuery>((event, emit) {
      searchQuery = event.query;
      emit(_loaded());
    });

    on<CategoriesChanged>((event, emit) {
      // A deleted category's entries take the fallback, so they keep a label.
      final checked = _withDefaultCategories(data);
      if (!listEquals(checked, data)) {
        data
          ..clear()
          ..addAll(checked);
        _repository.setIncomeExpenseList(data);
      }
      // Search matches category names, so a rename can change the results.
      emit(_loaded());
    });

    on<RestoreBackUp>(
      (event, emit) {
        // An entry whose category isn't in the backup (e.g. a row edited by
        // hand) gets the fallback category, like everywhere else in the app.
        final incoming = _withDefaultCategories(event.list);
        if (event.replace) {
          data
            ..clear()
            ..addAll(incoming);
          _repository.setIncomeExpenseList(data);
          emit(_loaded());
          return;
        }
        for (final item in incoming) {
          final elements = data.where((e) => e.uuid == item.uuid);
          // The more recent edit wins; on a tie the local copy stays.
          final compare = elements.firstOrNull?.lastEditAt.compareTo(
            item.lastEditAt,
          );
          if (compare != null && compare != 0) {
            final element = elements.first;

            final index = data.indexWhere(
              (element) => element.uuid == item.uuid,
            );
            data
              ..removeAt(index)
              ..insert(
                index,
                compare > 0 ? element : item,
              );
          } else if (compare == null) {
            data.add(item);
          }
        }
        _repository.setIncomeExpenseList(data);
        emit(_loaded());
      },
    );

    on<RestorePreUpdateBackup>((event, emit) {
      final backup = _repository.getIncomeExpenseBackup();
      if (backup == null) {
        return;
      }
      // Its entries may embed categories that are no longer in the list.
      _categories.restoreBackup(
        _repository.getIncomeExpenseBackupCategories(),
      );
      data
        ..clear()
        ..addAll(_withDefaultCategories(backup));
      _repository
        ..setIncomeExpenseList(data)
        // The snapshot has served its purpose; drop it so it can't later
        // overwrite newer data and the restore option disappears.
        ..clearIncomeExpenseBackup();
      emit(_loaded());
    });

    _subscriptions = [
      categories.stream.listen((_) => add(CategoriesChanged())),
      // "This week" depends on the first day of the week.
      weekStart.stream.listen((_) => add(ChangeDateFilter(dateFilter))),
    ];
    add(InitEvent());
  }

  final CounterRepository _repository;
  final CounterCategoryCubit _categories;
  final BudgetCubit _budgets;
  final WeekStartCubit _weekStart;
  final LocalizationCubit _localization;
  final CurrencyCubit _currency;
  late final BudgetNotifier _budgetNotifier;
  late final List<StreamSubscription<Object?>> _subscriptions;

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  final List<IncomeExpense> data = [];
  DateFilter dateFilter = DateFilter.all;

  /// Active free-text search query. Empty means no search is applied.
  String searchQuery = '';

  /// Builds the standard post-mutation state: the master list run through the
  /// active date and search filters, plus the all-time balance, with loading
  /// complete.
  CounterState _loaded() => CounterState(
        data: [...filterByDate()],
        dateFilter: dateFilter,
        loading: false,
        searchQuery: searchQuery,
        balance: data.fold(0, (sum, e) => sum + e.amount),
      );

  /// Returns [items] with every entry that has no category, or one missing
  /// from the category list, assigned the type-appropriate fallback, so the
  /// list always has a label.
  List<IncomeExpense> _withDefaultCategories(List<IncomeExpense> items) {
    final cubit = _categories;
    return items
        .map(
          (e) => cubit.byUuid(e.categoryUuid) != null
              ? e
              : e.copyWith(categoryUuid: _fallbackFor(e, cubit.state).uuid),
        )
        .toList();
  }

  static CounterCategory _fallbackFor(
    IncomeExpense e,
    List<CounterCategory> categories,
  ) =>
      defaultCategoryFor(
        e.amount < 0 ? CategoryType.expense : CategoryType.income,
        categories,
      );

  /// Fraction of the limit that raises the "approaching" alert.
  static const double _budgetWarnRatio = 0.8;

  /// The app's budget alert: a local notification in the chosen language
  /// and currency.
  Future<void> _notifyBudget({
    required CounterCategory category,
    required double spentBefore,
    required double spentAfter,
  }) =>
      maybeNotifyBudgetThreshold(
        category: category,
        budget: _budgets.budgetFor(category.uuid),
        spentBefore: spentBefore,
        spentAfter: spentAfter,
        l10n: lookupAppLocalizations(_localization.state),
        symbol: _currency.state,
      );

  /// Runs [mutate], then alerts if it pushed the spend this month of the
  /// category with [categoryUuid] across a budget threshold. Used by edits
  /// and recategorizing, which can raise a category's spend just like adding
  /// an entry can.
  void _withBudgetCheck(String? categoryUuid, void Function() mutate) {
    final before =
        categoryUuid == null ? 0.0 : spentThisMonth(data, categoryUuid);
    mutate();
    final category = _categories.byUuid(categoryUuid);
    if (category == null) return;
    final after = spentThisMonth(data, category.uuid);
    if (after > before) {
      unawaited(
        _budgetNotifier(
          category: category,
          spentBefore: before,
          spentAfter: after,
        ),
      );
    }
  }

  /// The master list narrowed by the active date filter and search query,
  /// newest first by each entry's picked time ([IncomeExpense.occurredAt]).
  List<IncomeExpense> filterByDate() {
    final now = DateTime.now();
    final firstWeekday = _weekStart.firstWeekday;
    // Start from newest-inserted so entries with an identical time keep their
    // entry order; List.sort is not stable, so ties are broken by that index.
    final ordered = data.reversed.toList();
    final rank = {for (var i = 0; i < ordered.length; i++) ordered[i]: i};
    final matchesQuery = _queryMatcher();
    return ordered.where((element) {
      if (!matchesQuery(element)) return false;
      final at = element.occurredAt;
      return switch (dateFilter) {
        DateFilter.all => true,
        DateFilter.year => at.year == now.year,
        DateFilter.month => isSameMonth(now, at),
        DateFilter.week => isSameWeek(now, at, firstWeekday: firstWeekday),
        DateFilter.day => isSameDay(now, at),
      };
    }).toList()
      ..sort((a, b) {
        final byTime = b.occurredAt.compareTo(a.occurredAt);
        return byTime != 0 ? byTime : rank[a]!.compareTo(rank[b]!);
      });
  }

  /// A test for whether an entry matches the active [searchQuery]. An empty
  /// query matches everything. The match is case-insensitive and
  /// substring-based against the entry's description, category name, amount
  /// and date, so a single query like "coffee", "food", "12.50" or "2026-07"
  /// narrows the list the same way.
  ///
  /// The query and date formatters are prepared once per filter pass rather
  /// than per entry, since this runs over every entry on each keystroke.
  bool Function(IncomeExpense) _queryMatcher() {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return (_) => true;

    final locale = _localization.state.languageCode;
    final l10n = lookupAppLocalizations(_localization.state);
    final numeric = DateFormat('yyyy-MM-dd');
    final spelled = DateFormat.yMMMMd(locale);
    final categories = _categories;
    return (element) {
      final category = categories.byUuid(element.categoryUuid);
      final haystack = [
        element.description ?? '',
        // The stored and the shown name, so a default category is found by
        // either its English or its translated name.
        category?.name ?? '',
        category?.displayName(l10n) ?? '',
        // Both the signed and unsigned amount so "12.5" matches an expense
        // stored as -12.5.
        element.amount.toStringAsFixed(2),
        element.amount.abs().toStringAsFixed(2),
        // Numeric date (locale-independent) plus a spelled-out form so month
        // names in the current language are searchable too.
        numeric.format(element.occurredAt),
        spelled.format(element.occurredAt),
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    };
  }
}

/// Fires a local notification when a new expense pushes [category]'s
/// month-to-date spend across its budget's 100% or 80% threshold.
///
/// Only the highest threshold newly crossed is announced (so a single large
/// expense that blows straight past both shows one "over budget" alert, not
/// two). Nothing fires when the category has no budget or the threshold was
/// already crossed before this expense. Best-effort: notification failures are
/// swallowed so they can never disrupt saving a transaction.
Future<void> maybeNotifyBudgetThreshold({
  required CounterCategory category,
  required CategoryBudget? budget,
  required double spentBefore,
  required double spentAfter,
  required AppLocalizations l10n,
  required String symbol,
}) async {
  if (budget == null) return;
  final limit = budget.limit;
  if (limit <= 0) return;

  final warnAt = limit * CounterBloc._budgetWarnRatio;
  bool crossed(double threshold) =>
      spentBefore < threshold && spentAfter >= threshold;

  final name = category.displayName(l10n);
  String? title;
  String? body;
  var id = category.uuid.hashCode & 0x7fffffff;
  if (crossed(limit)) {
    title = l10n.budgetAlertOverTitle(name);
    body = l10n.budgetAlertOverBody(
      name,
      formatAmount(limit, symbol),
    );
  } else if (crossed(warnAt)) {
    title = l10n.budgetAlertWarnTitle(name);
    body = l10n.budgetAlertWarnBody(
      name,
      formatAmount(spentAfter, symbol),
      formatAmount(limit, symbol),
    );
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
