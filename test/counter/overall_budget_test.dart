import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/home/presentation/budget_page.dart';
import 'package:wallet/home/presentation/charts_page.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  final alerts = <(String?, int, int)>[];
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  setUp(() async {
    alerts.clear();
    app = await createTestApp({KeyData.languageCode: 'en'}, ({
      required category,
      required spentBefore,
      required spentAfter,
    }) async {
      if (category == null) alerts.add((null, spentBefore, spentAfter));
    });
  });

  void setLimit(int cents) =>
      app.budgets.setBudget(categoryUuid: overallBudgetId, limitCents: cents);

  test('outlives category changes and a restart', () async {
    setLimit(50000);
    app.budgets.pruneOrphans();
    expect(app.budgets.overall?.limitCents, 50000);
    await settle();
    final again = BudgetCubit(app.repository, app.categories);
    addTearDown(again.close);
    expect(again.overall?.limitCents, 50000);
  });

  test('is in the backup, and comes back with it', () async {
    setLimit(50000);
    final backup = decodeBackup(app.backup.encodeCurrent());
    for (final replace in [true, false]) {
      setLimit(0);
      expect(app.budgets.overall, isNull);
      app.backup.restore(backup, replace: replace);
      await settle();
      expect(app.budgets.overall?.limitCents, 50000);
    }
  });

  test('alerts count every expense, with or without a category', () async {
    app.bloc.add(IncomeExpenseEvent(amountCents: -1000));
    await settle();
    // Nothing to alert about without a limit.
    expect(alerts, isEmpty);

    setLimit(5000);
    app.bloc
      ..add(
        IncomeExpenseEvent(
          amountCents: -2000,
          category: app.categories.byUuid(kDefaultExpenseCategoryUuid),
        ),
      )
      ..add(IncomeExpenseEvent(amountCents: 9000));
    await settle();
    expect(alerts, [(null, 1000, 3000)]);
  });

  testWidgets('is set at the top of the Budgets page', (tester) async {
    await tester.pumpApp(const BudgetPage(), app: app);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Whole month'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '200');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.budgets.overall?.limitCents, 20000);
    expect(find.textContaining('of 200.00'), findsOneWidget);
  });

  group('with spending', () {
    setUp(() async {
      app.bloc.add(IncomeExpenseEvent(amountCents: -25000));
      setLimit(20000);
      await settle();
    });

    testWidgets('shows on the Budgets tab of Charts', (tester) async {
      await tester.pumpApp(const CandleChartPage(), app: app);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budgets'));
      await tester.pumpAndSettle();
      expect(find.text('Whole month'), findsOneWidget);
      expect(find.text('125%'), findsOneWidget);
      expect(find.textContaining('50.00'), findsWidgets);
    });
  });
}
