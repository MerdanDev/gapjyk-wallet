import 'package:bloc/bloc.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/domain/date_filter.dart';

/// The period whose income and expense the home-screen widget shows, chosen
/// in Settings: this month unless changed.
class WidgetPeriodCubit extends Cubit<DateFilter> {
  WidgetPeriodCubit()
      : super(_parse(SingletonSharedPreference.loadWidgetPeriod()));

  /// What can be chosen: every filter but the hand-picked days.
  static const options = [
    DateFilter.day,
    DateFilter.week,
    DateFilter.month,
    DateFilter.year,
    DateFilter.all,
  ];

  static DateFilter _parse(String? name) => options.firstWhere(
        (f) => f.name == name,
        orElse: () => DateFilter.month,
      );

  Future<void> change(DateFilter value) async {
    if (value == state) return;
    await SingletonSharedPreference.setWidgetPeriod(value.name);
    emit(value);
  }
}
