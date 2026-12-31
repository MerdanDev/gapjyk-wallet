import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/home/presentation/charts_page.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  test('any number of rings leaves room in the middle', () {
    for (final side in [200.0, 280.0]) {
      for (var count = 1; count <= 6; count++) {
        final rings = BudgetRingGeometry(side, count);
        expect(rings.stroke, greaterThan(5), reason: '$count in $side');
        expect(
          rings.holeRadius,
          greaterThanOrEqualTo(rings.maxRadius * 0.4 - 0.01),
          reason: '$count in $side',
        );
      }
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('six rings stay clear of the text at ${scale}x', (t) async {
      final categories =
          app.categories.activeOf(CategoryType.expense).take(6).toList();
      expect(categories, hasLength(6));
      for (final c in categories) {
        app.budgets.setBudget(categoryUuid: c.uuid, limitCents: 10000);
      }
      app.bloc.add(
        IncomeExpenseEvent(amountCents: -1062000, category: categories.first),
      );
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

      await t.pumpApp(const CandleChartPage(), app: app);
      await t.pumpAndSettle();
      await t.tap(find.text('Budgets'));
      await t.pumpAndSettle();

      final percent = find.text('1770%');
      final chart = find.ancestor(
        of: percent,
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter != null && w.child is Center,
        ),
      );
      final box = t.getRect(chart);
      final hole = BudgetRingGeometry(box.width, 6).holeRadius;
      final label = find.descendant(of: chart, matching: find.text('Budgets'));
      for (final text in [percent, label]) {
        final r = t.getRect(text);
        for (final corner in [
          r.topLeft,
          r.topRight,
          r.bottomLeft,
          r.bottomRight,
        ]) {
          expect(
            (corner - box.center).distance,
            lessThanOrEqualTo(hole + 0.01),
          );
        }
      }
    });
  }
}
