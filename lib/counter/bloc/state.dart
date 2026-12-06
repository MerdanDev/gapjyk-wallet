part of 'bloc.dart';

class CounterState extends Equatable {
  const CounterState({
    required this.entries,
    required this.loading,
    this.balance = 0,
  });

  /// Every entry, in entry order, unfiltered. `TransactionFilterCubit` holds
  /// the main page's filtered and sorted list.
  final List<IncomeExpense> entries;
  final bool loading;

  /// All-time balance (income minus expenses) across every entry — the
  /// headline figure on the main page. Carried in the state so it updates
  /// with every change, including deleting the last entry.
  final double balance;

  @override
  List<Object?> get props => [entries, loading, balance];
}
