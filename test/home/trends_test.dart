import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/domain/month_trend.dart';
import 'package:wallet/home/presentation/charts_page.dart';
import 'package:wallet/l10n/localization_override.dart';

import '../helpers/helpers.dart';

void main() {
  CounterCategory category(String uuid, {String? parent}) => CounterCategory(
        uuid: uuid,
        name: uuid,
        type: CategoryType.expense,
        createdAt: DateTime(2024),
        updatedAt: DateTime(2024),
        parentUuid: parent,
      );
  final categories = {
    'food': category('food'),
    'cafe': category('cafe', parent: 'food'),
    'rent': category('rent'),
  };
  var id = 0;
  IncomeExpense entry(DateTime at, int cents, [String? uuid]) => IncomeExpense(
        uuid: 'e${id++}',
        amountCents: cents,
        categoryUuid: uuid,
        createdAt: at,
        updatedAt: at,
      );
  MonthComparison compare(
    DateTime now,
    List<IncomeExpense> before,
    List<IncomeExpense> entries,
  ) =>
      compareMonths(
        month: DateTime(2026, 3),
        entries: entries,
        before: before,
        now: now,
        resolve: (uuid) => categories[uuid],
      );

  test('a finished month compares with the whole month before', () {
    final result = compare(
      DateTime(2026, 5, 2),
      [
        entry(DateTime(2026, 2, 3), -1000, 'food'),
        entry(DateTime(2026, 2, 27), -5000, 'rent'),
        entry(DateTime(2026, 2, 28), 20000),
      ],
      [
        entry(DateTime(2026, 3, 3), -1000, 'food'),
        entry(DateTime(2026, 3, 4), -500, 'cafe'),
        entry(DateTime(2026, 3, 30), -5000, 'rent'),
        entry(DateTime(2026, 3, 30), -100),
        entry(DateTime(2026, 3, 30), 10000),
      ],
    );
    expect(result.sameDays, isFalse);
    expect(result.expense, const MonthChange(before: 6000, now: 6600));
    expect(result.expense.percent, 10);
    expect(result.income.percent, -50);
    // The café counts towards food; rent didn't change.
    final (changed, change) = result.categories.single;
    expect(changed.uuid, 'food');
    expect(change, const MonthChange(before: 1000, now: 1500));
  });

  test('a running month compares up to the same day', () {
    final before = [
      entry(DateTime(2026, 2, 10, 23), -1000, 'food'),
      entry(DateTime(2026, 2, 11), -5000, 'rent'),
    ];
    final entries = [entry(DateTime(2026, 3, 2), -700, 'rent')];
    final running = compare(DateTime(2026, 3, 10, 8), before, entries);
    expect(running.sameDays, isTrue);
    expect(running.expense, const MonthChange(before: 1000, now: 700));
    expect(running.categories.map((c) => c.$1.uuid), ['food', 'rent']);
    // Rent had nothing up to that day: new, not a percentage.
    expect(running.categories.last.$2.percent, isNull);

    // On its last day the month counts as whole.
    final last = compare(DateTime(2026, 3, 31), before, entries);
    expect(last.sameDays, isFalse);
    expect(last.expense.before, 6000);
  });

  group('the Trends tab', () {
    late AppDependencies app;
    final now = DateTime.now();

    setUp(() async {
      app = await createTestApp({KeyData.languageCode: 'en'});
      app.bloc.add(IncomeExpenseEvent(amountCents: -3000));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    Future<void> open(WidgetTester tester) async {
      await tester.pumpApp(const CandleChartPage(), app: app);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trends'));
      await tester.pumpAndSettle();
    }

    testWidgets('says when there is nothing to compare with', (tester) async {
      await open(tester);
      expect(find.textContaining('No earlier month'), findsOneWidget);
    });

    group('with a month before', () {
      setUp(() async {
        app.bloc.add(
          IncomeExpenseEvent(
            amountCents: -2000,
            updatedAt: DateTime(now.year, now.month - 1),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      testWidgets('shows the change', (tester) async {
        tester.view
          ..physicalSize = const Size(400, 1200)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester);
        expect(find.textContaining('Compared with'), findsOneWidget);
        // Overall, and the one category.
        expect(find.text('+50%'), findsNWidgets(2));
        expect(find.text('no change'), findsOneWidget);
      });

      for (final language in ['ru', 'tk']) {
        testWidgets('fits a narrow phone in $language', (tester) async {
          tester.view
            ..physicalSize = const Size(320, 640)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(
            () => app.localization.changeLocale(language),
          );
          // As the app does it: Flutter itself has no Turkmen.
          await tester.pumpApp(
            LocalizationOverride(builder: (_) => const CandleChartPage()),
            app: app,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Tab).last);
          await tester.pumpAndSettle();
          expect(
            find.text({'ru': 'Динамика', 'tk': 'Üýtgeýiş'}[language]!),
            findsOneWidget,
          );
          expect(find.text('+50%'), findsWidgets);
          expect(tester.takeException(), isNull);
        });
      }
    });
  });
}
