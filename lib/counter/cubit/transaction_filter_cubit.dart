import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

/// The transaction list as shown on the main page: [CounterBloc]'s entries
/// narrowed by [dateFilter] and [searchQuery], newest first.
class TransactionFilterState extends Equatable {
  const TransactionFilterState({
    required this.dateFilter,
    this.searchQuery = '',
    this.entries = const [],
  });

  final DateFilter dateFilter;

  /// The active free-text search query. Empty means no search is applied.
  final String searchQuery;

  /// The entries that pass both filters.
  final List<IncomeExpense> entries;

  @override
  List<Object?> get props => [dateFilter, searchQuery, entries];
}

/// The date filter and search over the transactions.
///
/// Recomputes whenever its inputs change: the entries, the category list
/// (search matches names, so a rename can change the results), the first day
/// of the week ("this week") and the language (spelled-out dates). The date
/// filter is remembered across launches; the search is not.
class TransactionFilterCubit extends Cubit<TransactionFilterState> {
  TransactionFilterCubit({
    required CounterRepository repository,
    required CounterBloc transactions,
    required CounterCategoryCubit categories,
    required WeekStartCubit weekStart,
    required LocalizationCubit localization,
  })  : _repository = repository,
        _transactions = transactions,
        _categories = categories,
        _weekStart = weekStart,
        _localization = localization,
        super(TransactionFilterState(dateFilter: repository.getDateFilter())) {
    _refresh();
    _subscriptions = [
      transactions.stream.listen((_) => _refresh()),
      categories.stream.listen((_) => _refresh()),
      weekStart.stream.listen((_) => _refresh()),
      localization.stream.listen((_) => _refresh()),
    ];
  }

  final CounterRepository _repository;
  final CounterBloc _transactions;
  final CounterCategoryCubit _categories;
  final WeekStartCubit _weekStart;
  final LocalizationCubit _localization;
  late final List<StreamSubscription<Object?>> _subscriptions;

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    return super.close();
  }

  void changeDateFilter(DateFilter dateFilter) {
    unawaited(_repository.setDateFilter(dateFilter));
    _refresh(dateFilter: dateFilter);
  }

  /// Sets the search over description, category name, amount and date. An
  /// empty query clears it.
  void changeSearchQuery(String query) => _refresh(searchQuery: query);

  void _refresh({DateFilter? dateFilter, String? searchQuery}) {
    final filter = dateFilter ?? state.dateFilter;
    final query = searchQuery ?? state.searchQuery;
    emit(
      TransactionFilterState(
        dateFilter: filter,
        searchQuery: query,
        entries: _filter(_transactions.state.entries, filter, query),
      ),
    );
  }

  /// [entries] narrowed by [dateFilter] and [query], newest first by each
  /// entry's picked time ([IncomeExpense.occurredAt]).
  List<IncomeExpense> _filter(
    List<IncomeExpense> entries,
    DateFilter dateFilter,
    String query,
  ) {
    final now = DateTime.now();
    final firstWeekday = _weekStart.firstWeekday;
    // Start from newest-inserted so entries with an identical time keep their
    // entry order; List.sort is not stable, so ties are broken by that index.
    final ordered = entries.reversed.toList();
    final rank = {for (var i = 0; i < ordered.length; i++) ordered[i]: i};
    final matchesQuery = _queryMatcher(query);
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

  /// A test for whether an entry matches [query]. An empty query matches
  /// everything. The match is case-insensitive and substring-based against
  /// the entry's description, category name, amount and date, so a single
  /// query like "coffee", "food", "12.50" or "2026-07" narrows the list the
  /// same way.
  ///
  /// The query and date formatters are prepared once per filter pass rather
  /// than per entry, since this runs over every entry on each keystroke.
  bool Function(IncomeExpense) _queryMatcher(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return (_) => true;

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
        formatCents(element.amountCents),
        formatCents(element.amountCents.abs()),
        // Numeric date (locale-independent) plus a spelled-out form so month
        // names in the current language are searchable too.
        numeric.format(element.occurredAt),
        spelled.format(element.occurredAt),
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    };
  }
}
