import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';

import '../../helpers/helpers.dart';

void main() {
  setUp(resetAppState);

  testWidgets('shows a category rename without the entry changing',
      (tester) async {
    final coffee = CounterCategory(
      uuid: 'widget-coffee',
      name: 'Coffee',
      type: CategoryType.expense,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );
    // The category singleton outlives this test; put it back.
    final categories = CounterCategoryCubit.instance;
    final before = categories.state;
    addTearDown(() => categories.replaceAll(before));
    categories.replaceAll([...before, coffee]);

    final entry = IncomeExpense(
      uuid: 'widget-entry',
      amount: -3,
      categoryUuid: coffee.uuid,
      createdAt: DateTime(2024, 5, 6),
      updatedAt: DateTime(2024, 5, 6),
    );
    await tester.pumpApp(Material(child: IncomeExpenseWidget(element: entry)));
    expect(find.textContaining('Coffee'), findsOneWidget);

    categories.updateCategory(uuid: coffee.uuid, name: 'Cafe');
    await tester.pump();

    // The entry only holds the uuid; the tile looks the category up again.
    expect(find.textContaining('Cafe'), findsOneWidget);
    expect(find.textContaining('Coffee'), findsNothing);
  });
}
