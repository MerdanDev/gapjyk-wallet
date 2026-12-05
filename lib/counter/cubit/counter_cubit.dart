import 'package:bloc/bloc.dart';

/// Very Good CLI scaffold leftover, kept only because it is still provided at
/// the root. The main page's balance comes from `CounterState.balance`.
class CounterCubit extends Cubit<double> {
  CounterCubit() : super(0);

  void decrement() => emit(state - 1);
  void increment() => emit(state + 1);
}
