import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/widgets/budget_editor.dart';

import '../helpers/helpers.dart';

void main() {
  group('parseBudgetLimit', () {
    test('parses a dot or a comma decimal', () {
      expect(parseBudgetLimit('12.5'), equals(1250));
      expect(parseBudgetLimit('12,5'), equals(1250));
      expect(parseBudgetLimit(' 300 '), equals(30000));
      // Floating-point 0.29 * 100 is 28.999…; rounding keeps the cent.
      expect(parseBudgetLimit('0.29'), equals(29));
    });

    test('treats blank as 0, which clears the budget', () {
      expect(parseBudgetLimit(''), equals(0));
      expect(parseBudgetLimit('   '), equals(0));
    });

    test('rejects input that is not a single number', () {
      expect(parseBudgetLimit('1.2.3'), isNull);
      expect(parseBudgetLimit('1,2.3'), isNull);
      expect(parseBudgetLimit('.'), isNull);
    });
  });

  group('showBudgetEditor', () {
    final category = CounterCategory(
      uuid: 'budget-editor-test',
      name: 'Food',
      type: CategoryType.expense,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

    late AppDependencies app;
    setUp(() async {
      app = await createTestApp();
      app.budgets.setBudget(categoryUuid: category.uuid, limitCents: 10000);
    });

    Future<void> open(WidgetTester tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showBudgetEditor(
              context,
              category,
              app.budgets.budgetFor(category.uuid),
            ),
            child: const Text('open'),
          ),
        ),
        app: app,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('invalid input keeps the budget and shows an error',
        (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), '1.2.3');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Regression: this used to save 0, deleting the existing budget.
      expect(find.text('Enter a valid amount'), findsOneWidget);
      expect(app.budgets.budgetFor(category.uuid)?.limitCents, 10000);
    });

    testWidgets('a comma decimal is saved', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), '12,5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(app.budgets.budgetFor(category.uuid)?.limitCents, 1250);
    });
  });
}
