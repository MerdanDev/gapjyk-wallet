import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/domain/category_breakdown.dart';
import 'package:wallet/home/presentation/category_chart_painter.dart';
import 'package:wallet/home/presentation/category_chart_view.dart';

import '../helpers/helpers.dart';

final _day = DateTime(2026, 5, 10);
final _may = (DateTime(2026, 5), DateTime(2026, 6));

CounterCategory _category(String uuid, {String? parent}) => CounterCategory(
      uuid: uuid,
      name: uuid,
      type: CategoryType.expense,
      parentUuid: parent,
      createdAt: _day,
      updatedAt: _day,
    );

IncomeExpense _entry(int cents, String? category, [DateTime? at]) =>
    IncomeExpense(
      uuid: '$cents-$category-$at',
      amountCents: cents,
      categoryUuid: category,
      createdAt: at ?? _day,
      updatedAt: at ?? _day,
    );

void main() {
  group('categoryBreakdown', () {
    final categories = {
      for (final c in [
        _category('food'),
        _category('cafe', parent: 'food'),
        _category('rent'),
      ])
        c.uuid: c,
    };
    final entries = [
      _entry(-300, 'food'),
      _entry(-500, 'cafe'),
      _entry(-700, 'rent'),
      _entry(900, 'rent'),
      _entry(-50, 'gone'),
      // The first and the last moment of the month, and those just outside.
      _entry(-1, 'rent', _may.$1),
      _entry(-10000, 'rent', _may.$2),
      _entry(-10000, 'rent', DateTime(2026, 4, 30, 23, 59)),
    ];
    List<CategoryShare> breakdown(CategoryType type) => categoryBreakdown(
          entries,
          type: type,
          period: _may,
          resolve: (uuid) => categories[uuid],
          budgetFor: (uuid) => uuid != 'food'
              ? null
              : CategoryBudget(
                  categoryUuid: uuid,
                  limitCents: 600,
                  createdAt: _day,
                  updatedAt: _day,
                ),
        );

    test('counts subcategories under their parent, largest first', () {
      final shares = breakdown(CategoryType.expense);
      expect(
        [for (final s in shares) (s.category.uuid, s.cents, s.over)],
        [('food', 800, true), ('rent', 701, false)],
      );
    });

    test('income has no budgets', () {
      final shares = breakdown(CategoryType.income);
      expect(shares.single.cents, 900);
      expect(shares.single.limitCents, isNull);
    });

    test('totalsIn sums the period, or everything', () {
      expect(totalsIn(entries, _may), (income: 900, expense: 1551));
      expect(totalsIn(entries, null), (income: 900, expense: 21551));
    });
  });

  test('latestExpenseMonth falls back to the last month with expenses', () {
    final now = DateTime(2026, 12, 31, 14);
    const december = 12;
    (DateTime, DateTime) month(int m) =>
        (DateTime(2026, m), DateTime(2026, m + 1));
    expect(latestExpenseMonth([], now), month(december));
    final past = [
      _entry(-5, 'a', DateTime(2026, 8, 31, 23, 59)),
      _entry(-5, 'a', DateTime(2026, 3)),
      // Neither income nor a later month counts.
      _entry(500, 'a', now),
      _entry(-5, 'a', DateTime(2027)),
    ];
    expect(latestExpenseMonth(past, now), month(8));
    expect(
      latestExpenseMonth([...past, _entry(-5, 'a', now)], now),
      month(december),
    );
  });

  group('treemapRects', () {
    const size = Size(300, 200);

    test('areas follow the values and fill the space without overlap', () {
      final values = [500, 300, 120, 40, 25, 10, 4, 1];
      final rects = treemapRects(size, values);
      expect(rects, hasLength(values.length));
      for (var i = 0; i < values.length; i++) {
        final r = rects[i];
        expect(r.width * r.height, closeTo(60000 * values[i] / 1000, 0.01));
        expect((Offset.zero & size).inflate(0.001).contains(r.center), isTrue);
        for (final other in rects.skip(i + 1)) {
          final both = r.intersect(other);
          expect(both.width > 0.001 && both.height > 0.001, isFalse);
        }
      }
    });

    test('handles one value, no value and no space', () {
      final only = treemapRects(size, [7]).single;
      expect(only.width, closeTo(300, 0.001));
      expect(only.height, closeTo(200, 0.001));
      expect(treemapRects(size, []), isEmpty);
      expect(treemapRects(Size.zero, [1, 2]), [Rect.zero, Rect.zero]);
    });
  });

  testWidgets('renders each chart as a picture for the widget', (tester) async {
    const slices = [
      ChartSlice(label: 'Food', color: Colors.red, cents: 90, limitCents: 60),
      ChartSlice(label: 'Rent', color: Colors.blue, cents: 60),
      ChartSlice(label: 'Taxi', color: Colors.green, cents: 1, limitCents: 90),
    ];
    await tester.runAsync(() async {
      for (final chart in CategoryChart.values) {
        final png = await renderCategoryChart(
          chart,
          slices,
          size: const Size(320, 160),
          pixelRatio: 2,
        );
        final codec = await ui.instantiateImageCodec(png);
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (640, 320));
      }
    });
  });

  testWidgets('renders budgets as high as their rows', (tester) async {
    await tester.runAsync(() async {
      final png = await renderBudgetStatus(
        const [
          ChartSlice(label: 'A', color: Colors.red, cents: 9, limitCents: 6),
          ChartSlice(label: 'B', color: Colors.blue, cents: 0, limitCents: 6),
        ],
        width: 320,
        pixelRatio: 1,
      );
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (320, 64));
    });
  });

  group('CategoryChartView', () {
    late AppDependencies app;
    setUp(() async => app = await createTestApp());

    testWidgets('switches chart, remembers it, and edits a budget',
        (tester) async {
      final expense = app.categories
          .activeOf(CategoryType.expense)
          .firstWhere((c) => c.parentUuid == null);
      await tester.pumpApp(
        Scaffold(
          body: CategoryChartView(
            data: [_entry(-1000, expense.uuid)],
            type: CategoryType.expense,
            onTypeChanged: (_) {},
          ),
        ),
        app: app,
      );
      expect(app.categoryChart.state, CategoryChart.treemap);
      for (final (name, chart) in [
        ('Donut', CategoryChart.donut),
        ('Bars', CategoryChart.bars),
        ('Treemap', CategoryChart.treemap),
      ]) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        expect(app.categoryChart.state, chart);
        expect(tester.takeException(), isNull);
      }

      // The only tile fills the treemap: tapping it opens the budget editor.
      await tester.tapAt(
        tester.getCenter(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is CategoryChartPainter,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
    });

    testWidgets('says so when the month has no income', (tester) async {
      await tester.pumpApp(
        Scaffold(
          body: CategoryChartView(
            data: const [],
            type: CategoryType.income,
            onTypeChanged: (_) {},
          ),
        ),
        app: app,
      );
      expect(find.text('No data available'), findsOneWidget);
    });
  });
}
