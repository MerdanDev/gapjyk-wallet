import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/money.dart';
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
      // Both change what an entry's search text holds.
      categories.stream.listen((_) => _refreshSearchText()),
      weekStart.stream.listen((_) => _refresh()),
      localization.stream.listen((_) => _refreshSearchText()),
    ];
  }

  final CounterRepository _repository;
  final CounterBloc _transactions;
  final CounterCategoryCubit _categories;
  final WeekStartCubit _weekStart;
  final LocalizationCubit _localization;
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// Each entry's search text, built on first use. Entries are immutable, so
  /// an edited entry is a new key; category names and the language are the
  /// other inputs, and a change to either starts a new cache.
  Expando<String> _searchText = Expando();

  void _refreshSearchText() {
    _searchText = Expando();
    _refresh();
  }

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
  /// entry's picked time ([IncomeExpense.occurredAt]); entries with the same
  /// time keep their entry order, newest-entered first.
  List<IncomeExpense> _filter(
    List<IncomeExpense> entries,
    DateFilter dateFilter,
    String query,
  ) {
    final period = dateFilter.periodAround(
      DateTime.now(),
      firstWeekday: _weekStart.firstWeekday,
    );
    final from = period?.$1.microsecondsSinceEpoch;
    final to = period?.$2.microsecondsSinceEpoch;
    final matchesQuery = _queryMatcher(query);
    // Positions in [entries], newest-entered first. Sorting positions keeps
    // each comparison to two ints, and the position breaks ties (List.sort
    // is not stable).
    final picked = <int>[];
    final times = List<int>.filled(entries.length, 0);
    for (var i = entries.length - 1; i >= 0; i--) {
      final at = entries[i].occurredAt.microsecondsSinceEpoch;
      // The cheap date check first: search only looks at what it lets pass.
      if (from != null && (at < from || at >= to!)) continue;
      if (!matchesQuery(entries[i])) continue;
      times[i] = at;
      picked.add(i);
    }
    picked.sort((a, b) {
      final byTime = times[b].compareTo(times[a]);
      return byTime != 0 ? byTime : b.compareTo(a);
    });
    return [for (final i in picked) entries[i]];
  }

  /// A test for whether an entry matches [query]. An empty query matches
  /// everything. The match is case-insensitive and substring-based against
  /// the entry's description, category name, amount and date, so a single
  /// query like "coffee", "food", "12.50" or "2026-07" narrows the list the
  /// same way.
  ///
  /// Runs on every keystroke, so each entry's text is built once and cached
  /// (see [_searchText]), and dates are formatted once per day.
  bool Function(IncomeExpense) _queryMatcher(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return (_) => true;

    final locale = _localization.state.languageCode;
    final l10n = lookupAppLocalizations(_localization.state);
    final numeric = DateFormat('yyyy-MM-dd');
    final spelled = DateFormat.yMMMMd(locale);
    final categories = _categories;
    final cache = _searchText;
    // Formatting dates is the slow part; many entries share a day.
    final dates = <int, String>{};
    String dateText(DateTime at) =>
        dates[at.year * 10000 + at.month * 100 + at.day] ??=
            '${numeric.format(at)} ${spelled.format(at)}';
    String searchText(IncomeExpense element) {
      final category = categories.byUuid(element.categoryUuid);
      return [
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
        dateText(element.occurredAt),
      ].join(' ').toLowerCase();
    }

    return (element) =>
        (cache[element] ??= searchText(element)).contains(needle);
  }
}
