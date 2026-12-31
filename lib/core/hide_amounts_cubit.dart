import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/shared_preference.dart';

/// Whether amounts are shown as dots: in the app, on the home-screen widgets
/// and in budget alerts. Forms still show the amount being edited.
class HideAmountsCubit extends Cubit<bool> {
  HideAmountsCubit() : super(SingletonSharedPreference.loadHideAmounts());

  Future<void> toggle() async {
    final value = !state;
    emit(value);
    await SingletonSharedPreference.setHideAmounts(value: value);
  }
}

/// Writes an amount in cents for the screen.
typedef AmountText = String Function(int cents);

/// [formatAmount] in [symbol], or dots in its place when [hidden]. Without
/// the sign too, so a hidden balance doesn't tell whether it is negative.
AmountText amountTextFor(String symbol, {required bool hidden}) => hidden
    ? (_) => symbol.isEmpty ? '••••' : '•••• $symbol'
    : (cents) => formatAmount(cents, symbol);

extension AmountTextContext on BuildContext {
  /// How to write amounts here; rebuilds when the currency or
  /// [HideAmountsCubit] changes. For use in `build`.
  AmountText watchAmountText() => amountTextFor(
        watch<CurrencyCubit>().state,
        hidden: watch<HideAmountsCubit>().state,
      );
}
