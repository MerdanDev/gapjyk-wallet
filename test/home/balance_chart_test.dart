import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/presentation/charts_page.dart';

import '../helpers/helpers.dart';

void main() {
  // The amounts read the currency symbol from the preferences.
  setUp(initTestPreferences);

  final today = DateTime.now();
  final later = DateTime(today.year, today.month, today.day + 2, 9);
  // Only meaningful while "later" still falls in this month.
  final skip = later.month != today.month;

  IncomeExpense entry(DateTime at, int amountCents) => IncomeExpense(
        uuid: '$at',
        amountCents: amountCents,
        createdAt: at,
        updatedAt: at,
      );

  testWidgets(
    "the current month's line includes entries dated later this month",
    (tester) async {
      await tester.pumpApp(
        Scaffold(
          body: BalanceChartWidget(
            data: [entry(today, -1000), entry(later, -500)],
            date: today,
            amountCents: 10000,
          ),
        ),
      );
      // Let the chart's entry animation finish.
      await tester.pumpAndSettle();

      final chart = tester.widget<SfCartesianChart>(
        find.byType(SfCartesianChart),
      );
      final points = chart.series.single.dataSource!.toList();
      // Regression: the line stopped at today, dropping the later entry and
      // ending on the wrong balance. One point per day through its date.
      expect(points, hasLength(later.day));
    },
    skip: skip,
  );
}
