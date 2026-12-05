import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/widgets/budget_editor.dart';

import '../helpers/helpers.dart';

void main() {
  group('parseBudgetLimit', () {
    test('parses a dot or a comma decimal', () {
      expect(parseBudgetLimit('12.5'), equals(12.5));
      expect(parseBudgetLimit('12,5'), equals(12.5));
      expect(parseBudgetLimit(' 300 '), equals(300));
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
    // A dedicated uuid so the shared BudgetCubit singleton's other entries
    // are untouched.
    final category = CounterCategory(
      uuid: 'budget-editor-test',
      name: 'Food',
      type: CategoryType.expense,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

    setUp(() async {
      await initTestPreferences();
      BudgetCubit.instance.setBudget(categoryUuid: category.uuid, limit: 100);
    });

    tearDown(() => BudgetCubit.instance.removeBudget(category.uuid));

    Future<void> open(WidgetTester tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showBudgetEditor(
              context,
              category,
              BudgetCubit.instance.budgetFor(category.uuid),
            ),
            child: const Text('open'),
          ),
        ),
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
      expect(BudgetCubit.instance.budgetFor(category.uuid)?.limit, 100);
    });

    testWidgets('a comma decimal is saved', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), '12,5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(BudgetCubit.instance.budgetFor(category.uuid)?.limit, 12.5);
    });
  });
}
