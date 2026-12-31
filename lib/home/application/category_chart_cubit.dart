import 'package:bloc/bloc.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/home/domain/category_breakdown.dart';

/// The chart the user picked for the month's categories. The
/// home-screen widgets don't follow it: there is one for each chart.
class CategoryChartCubit extends Cubit<CategoryChart> {
  CategoryChartCubit()
      : super(_parse(SingletonSharedPreference.loadCategoryChart()));

  static CategoryChart _parse(String? name) => CategoryChart.values.firstWhere(
        (c) => c.name == name,
        orElse: () => CategoryChart.treemap,
      );

  Future<void> change(CategoryChart value) async {
    if (value == state) return;
    await SingletonSharedPreference.setCategoryChart(value.name);
    emit(value);
  }
}
