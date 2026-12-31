import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/home/presentation/budget_page.dart';
import 'package:wallet/home/presentation/calendar_page.dart';
import 'package:wallet/home/presentation/charts_page.dart';
import 'package:wallet/home/presentation/recurring_page.dart';

import '../helpers/helpers.dart';

void main() {
  test('dots replace the amount and its sign, not the currency', () {
    expect(amountTextFor('TMT', hidden: true)(-1250), '•••• TMT');
    expect(amountTextFor('', hidden: true)(5), '••••');
    expect(amountTextFor('TMT', hidden: false)(-1250), '-12.50 TMT');
  });

  group('screens', () {
    late AppDependencies app;
    setUp(() async {
      app = await createTestApp();
      app.bloc.add(
        IncomeExpenseEvent(
          amountCents: -777700,
          category: app.categories.byUuid('default-foodDrinks'),
        ),
      );
      app.budgets
          .setBudget(categoryUuid: 'default-foodDrinks', limitCents: 888800);
      app.recurring.add(
        amountCents: -999900,
        repeats: Recurrence.monthly,
        first: DateTime.now().add(const Duration(days: 2)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    testWidgets('the eye hides and shows them again', (tester) async {
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pumpAndSettle();
      expect(find.textContaining('7777'), findsWidgets);
      await tester.tap(find.byTooltip('Hide amounts'));
      await tester.pumpAndSettle();
      expect(find.textContaining('7777'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
      expect(HideAmountsCubit().state, isTrue);
      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();
      expect(find.textContaining('7777'), findsWidgets);
    });

    for (final (name, page) in [
      ('calendar', const CalendarPage()),
      ('charts', const CandleChartPage()),
      ('budgets', const BudgetPage()),
      ('recurring', const RecurringPage()),
    ]) {
      testWidgets('no amount is left on $name', (tester) async {
        await tester.pumpApp(page, app: app);
        await tester.pumpAndSettle();
        final amount = find.textContaining(RegExp('7777|8888|9999'));
        if (name != 'charts') expect(amount, findsWidgets);
        await app.hideAmounts.toggle();
        await tester.pumpAndSettle();
        expect(amount, findsNothing);
        for (final tab in find.byType(Tab).evaluate().toList()) {
          await tester.tap(find.byWidget(tab.widget));
          await tester.pumpAndSettle();
          expect(amount, findsNothing);
        }
      });
    }
  });
}
