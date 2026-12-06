import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';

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
