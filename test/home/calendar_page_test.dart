import 'package:calendar_view/calendar_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/presentation/calendar_page.dart';

import '../helpers/helpers.dart';

void main() {
  setUp(resetAppState);

  /// The singleton bloc lives outside the test's fake-async zone, so its stream
  /// only delivers once real time passes.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  MonthView<IncomeExpense> monthView(WidgetTester tester) =>
      tester.widget<MonthView<IncomeExpense>>(
        find.byType(MonthView<IncomeExpense>),
      );

  testWidgets('grid follows records added and moved while it is open',
      (tester) async {
    await tester.pumpApp(const CalendarPage(), withAppBlocs: true);
    await settle(tester);

    final bloc = CounterBloc()..add(IncomeExpenseEvent(amount: -5));
    await settle(tester);
    final entry = bloc.data.last;
    final today = DateTime.now();
    expect(monthView(tester).controller!.getEventsOnDay(today), hasLength(1));

    // Move it two months back, as editing its date from the day screen does.
    final picked = DateTime(today.year, today.month - 2, 10, 9);
    bloc.add(
      UpdateIncomeExpenseEvent(uuid: entry.uuid, amount: -5, updatedAt: picked),
    );
    await settle(tester);

    final view = monthView(tester);
    expect(view.controller!.getEventsOnDay(today), isEmpty);
    expect(view.controller!.getEventsOnDay(picked), hasLength(1));
    // The paging range grows so the moved record's month is reachable.
    expect(view.minMonth, equals(DateTime(picked.year, picked.month)));
  });
}
