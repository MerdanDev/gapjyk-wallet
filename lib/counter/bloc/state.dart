part of 'bloc.dart';

class CounterState extends Equatable {
  const CounterState({
    required this.data,
    required this.dateFilter,
    required this.loading,
    this.searchQuery = '',
    this.balance = 0,
  });

  final List<IncomeExpense> data;
  final DateFilter dateFilter;
  final bool loading;

  /// The active free-text search query. Empty means no search is applied.
  final String searchQuery;

  /// All-time balance (income minus expenses) across every entry, regardless
  /// of the active date filter or search — the headline figure on the main
  /// page. Carried in the state so it updates with every change, including
  /// deleting the last entry.
  final double balance;

  @override
  List<Object?> get props => [data, dateFilter, loading, searchQuery, balance];
}
