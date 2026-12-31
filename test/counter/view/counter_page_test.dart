import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';
import 'package:wallet/counter/presentation/widgets/transaction_filters.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  group('CounterPage', () {
    testWidgets('renders CounterPage', (tester) async {
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pump();
      expect(find.byType(CounterPage), findsOneWidget);
    });

    testWidgets('the date filter fits a narrow phone', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 770);
      addTearDown(tester.view.reset);
      await tester.pumpApp(const CounterPage(), app: app);
      for (final filter in DateFilter.values) {
        if (filter == DateFilter.custom) continue; // Opens a date picker.
        await tester.tap(find.byIcon(filter.iconData));
        // An overflow fails the test.
        await tester.pumpAndSettle();
      }
    });

    testWidgets('the date filter and search narrow the list and totals',
        (tester) async {
      await tester.runAsync(() async {
        app.bloc
          ..add(
            IncomeExpenseEvent(amountCents: -700, description: 'Lunch today'),
          )
          ..add(
            IncomeExpenseEvent(
              amountCents: 10000,
              description: 'Bonus',
              updatedAt: DateTime(2020, 5, 5),
            ),
          );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsNWidgets(2));
      expect(find.text('100.00 TMT'), findsOneWidget);

      // "Today" drops the 2020 income, from the list and the summary.
      await tester.tap(find.byIcon(DateFilter.day.iconData));
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsOneWidget);
      expect(find.text('100.00 TMT'), findsNothing);
      expect(find.text('7.00 TMT'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.search));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'bonus');
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsNothing);
      expect(find.text('No matching transactions'), findsOneWidget);

      // Closing the search clears it.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsOneWidget);
    });

    testWidgets('the filter sheet narrows the list; a chip removes it',
        (tester) async {
      await tester.runAsync(() async {
        app.bloc
          ..add(IncomeExpenseEvent(amountCents: -700, description: 'Lunch'))
          ..add(IncomeExpenseEvent(amountCents: 10000, description: 'Bonus'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.filter_list));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(TransactionFilterSheet),
          matching: find.text('Expense'),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();

      expect(find.byType(IncomeExpenseWidget), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      // The chip names the filter and removes it.
      final chip = find.widgetWithText(InputChip, 'Expense');
      expect(chip, findsOneWidget);
      await tester.tap(
        find.descendant(of: chip, matching: find.byIcon(Icons.clear)),
      );
      await tester.pump();
      expect(find.byType(IncomeExpenseWidget), findsNWidgets(2));
      expect(find.byType(InputChip), findsNothing);
    });
  });

  group('CounterText', () {
    testWidgets('renders the all-time balance', (tester) async {
      await tester.runAsync(() async {
        app.bloc
          ..add(IncomeExpenseEvent(amountCents: 5000))
          ..add(IncomeExpenseEvent(amountCents: -800));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpApp(const CounterText(), app: app);

      expect(find.text('42.00 TMT'), findsOneWidget);
    });

    testWidgets('drops to zero when the last entry is deleted', (tester) async {
      final uuid = await tester.runAsync(() async {
        final bloc = app.bloc..add(IncomeExpenseEvent(amountCents: 4200));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return bloc.state.entries.single.uuid;
      });
      await tester.pumpApp(const CounterText(), app: app);
      expect(find.text('42.00 TMT'), findsOneWidget);

      // Regression: the balance was only recomputed while the list was
      // non-empty, so deleting the last entry left the old figure up.
      await tester.runAsync(() async {
        app.bloc.add(RemoveEvent(uuid!));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      expect(find.text('0.00 TMT'), findsOneWidget);
    });
  });
}
