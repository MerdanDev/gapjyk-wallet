import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  testWidgets('shows a category rename without the entry changing',
      (tester) async {
    final coffee = CounterCategory(
      uuid: 'widget-coffee',
      name: 'Coffee',
      type: CategoryType.expense,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );
    final categories = app.categories;
    categories.replaceAll([...categories.state, coffee]);

    final entry = IncomeExpense(
      uuid: 'widget-entry',
      amountCents: -300,
      categoryUuid: coffee.uuid,
      createdAt: DateTime(2024, 5, 6),
      updatedAt: DateTime(2024, 5, 6),
    );
    await tester.pumpApp(
      Material(child: IncomeExpenseWidget(element: entry)),
      app: app,
    );
    expect(find.textContaining('Coffee'), findsOneWidget);

    categories.updateCategory(uuid: coffee.uuid, name: 'Cafe');
    await tester.pump();

    // The entry only holds the uuid; the tile looks the category up again.
    expect(find.textContaining('Cafe'), findsOneWidget);
    expect(find.textContaining('Coffee'), findsNothing);
  });
}
