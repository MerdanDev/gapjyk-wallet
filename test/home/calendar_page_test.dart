import 'package:calendar_view/calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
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

  testWidgets('a busy day fits its cell on a small screen', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 480)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Eight categories on one day: more chips than a short cell can hold.
    final busy = [
      for (var i = 0; i < 8; i++)
        CounterCategory(
          uuid: 'busy-$i',
          name: 'Busy $i',
          type: CategoryType.expense,
          createdAt: DateTime(2024),
          updatedAt: DateTime(2024),
          colorCode: Colors.primaries[i].toARGB32(),
          iconCode: Icons.star.codePoint,
        ),
    ];
    // Entries name their category by uuid, so it must be in the list. The
    // category singleton outlives this test; put it back.
    final categories = CounterCategoryCubit.instance;
    final before = categories.state;
    addTearDown(() => categories.replaceAll(before));
    categories.replaceAll([...before, ...busy]);

    final bloc = CounterBloc();
    final today = DateTime.now();
    for (var i = 0; i < busy.length; i++) {
      bloc.add(
        IncomeExpenseEvent(
          amount: -(i + 1).toDouble(),
          category: busy[i],
          updatedAt: DateTime(today.year, today.month, today.day, 9),
        ),
      );
    }

    await tester.pumpApp(const CalendarPage(), withAppBlocs: true);
    await settle(tester);

    // Regression: a fixed six-chip cap overflowed the cell by up to 136px.
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp(r'^\+\d+$')), findsWidgets);
  });
}
