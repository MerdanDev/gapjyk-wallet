import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/default_categories.dart';

import '../../helpers/helpers.dart';

void main() {
  setUp(resetAppState);

  test('the "Other" fallback categories cannot be deleted', () {
    final cubit = CounterCategoryCubit.instance;
    BudgetCubit.instance.setBudget(
      categoryUuid: kDefaultExpenseCategoryUuid,
      limit: 50,
    );
    addTearDown(
      () => BudgetCubit.instance.removeBudget(kDefaultExpenseCategoryUuid),
    );

    cubit
      ..deleteCategory(uuid: kDefaultExpenseCategoryUuid)
      ..deleteCategory(uuid: kDefaultIncomeCategoryUuid);

    final uuids = cubit.state.map((c) => c.uuid);
    expect(uuids, contains(kDefaultExpenseCategoryUuid));
    expect(uuids, contains(kDefaultIncomeCategoryUuid));
    // Regression: deleting it also silently dropped its budget.
    expect(
      BudgetCubit.instance.budgetFor(kDefaultExpenseCategoryUuid),
      isNotNull,
    );
  });
}
