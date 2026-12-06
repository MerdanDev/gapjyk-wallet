import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/home/presentation/calendar_page.dart';
import 'package:wallet/home/presentation/home_screen.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  int selected(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('tabs change from the bottom bar, not by swiping',
      (tester) async {
    await tester.pumpApp(const HomeScreen(), app: app);
    await tester.pumpAndSettle();

    // Regression: a horizontal swipe changed tabs, fighting swipe-to-delete
    // in the list and month paging in the calendar.
    await tester.fling(find.byType(CounterPage), const Offset(-400, 0), 1500);
    await tester.pumpAndSettle();
    expect(selected(tester), equals(0));
    expect(find.byType(CounterPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.calendar_month));
    await tester.pumpAndSettle();
    expect(selected(tester), equals(1));
    expect(find.byType(CalendarPage), findsOneWidget);
  });
}
