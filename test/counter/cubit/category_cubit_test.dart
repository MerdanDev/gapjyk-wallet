import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  test('the "Other" fallback categories cannot be deleted', () {
    final cubit = app.categories;
    app.budgets.setBudget(
      categoryUuid: kDefaultExpenseCategoryUuid,
      limitCents: 5000,
    );

    cubit
      ..deleteCategory(uuid: kDefaultExpenseCategoryUuid)
      ..deleteCategory(uuid: kDefaultIncomeCategoryUuid);

    final uuids = cubit.state.map((c) => c.uuid);
    expect(uuids, contains(kDefaultExpenseCategoryUuid));
    expect(uuids, contains(kDefaultIncomeCategoryUuid));
    // Regression: deleting it also silently dropped its budget.
    expect(
      app.budgets.budgetFor(kDefaultExpenseCategoryUuid),
      isNotNull,
    );
  });

  test('deleting a category moves its entries to "Other" and drops its budget',
      () async {
    final cubit = app.categories
      ..addCategory(name: 'Doomed', type: CategoryType.expense);
    final doomed = cubit.state.last;
    app.budgets.setBudget(categoryUuid: doomed.uuid, limitCents: 4000);
    app.bloc.add(IncomeExpenseEvent(amountCents: -500, category: doomed));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    cubit.deleteCategory(uuid: doomed.uuid);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // The cubit calls neither of them; both react to the category list.
    expect(
      app.bloc.state.entries.single.categoryUuid,
      equals(kDefaultExpenseCategoryUuid),
    );
    expect(app.budgets.budgetFor(doomed.uuid), isNull);
  });
}
