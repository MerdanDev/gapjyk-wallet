import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/transaction_criteria.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

import '../helpers/helpers.dart';

void main() {
  final when = DateTime(2025, 3, 4, 10);

  CounterCategory category(
    String uuid, {
    String? name,
    String? nameKey,
    CategoryType type = CategoryType.expense,
    int? iconCode,
    DateTime? updatedAt,
  }) =>
      CounterCategory(
        uuid: uuid,
        name: name ?? uuid,
        nameKey: nameKey,
        type: type,
        iconCode: iconCode,
        createdAt: when,
        updatedAt: updatedAt ?? when,
      );
  IncomeExpense entry(String uuid, String categoryUuid, {int cents = -500}) =>
      IncomeExpense(
        uuid: uuid,
        amountCents: cents,
        categoryUuid: categoryUuid,
        createdAt: when,
        updatedAt: DateTime.now(),
      );
  CategoryBudget budget(String categoryUuid, int cents) => CategoryBudget(
        categoryUuid: categoryUuid,
        limitCents: cents,
        createdAt: when,
        updatedAt: when,
      );
  Future<void> settle() => Future<void>.delayed(
        const Duration(milliseconds: 50),
      );
  Iterable<CounterCategory> withKey(AppDependencies app, String key) =>
      app.categories.state.where((c) => c.nameKey == key);

  group('duplicate categories', () {
    test('a fresh install seeds the defaults under fixed uuids', () async {
      final app = await createTestApp();
      expect(
        withKey(app, 'foodDrinks').single.uuid,
        equals(defaultCategoryUuid('foodDrinks')),
      );
    });

    test(
        'merging an older backup into a fresh install adds no second copy '
        'of the defaults', () async {
      final app = await createTestApp();
      final seeded = app.categories.state.length;
      // An install from before fixed uuids: its defaults had random ones.
      final oldFood = category(
        'old-food',
        name: 'Food & Drinks',
        nameKey: 'foodDrinks',
        iconCode: 7,
      );
      final oldSalary = category(
        'old-salary',
        name: 'Salary',
        nameKey: 'salary',
        type: CategoryType.income,
      );
      final coffee = category('coffee', name: 'Coffee');
      // Through the workbook, as a real restore reads it.
      final backup = decodeBackup(
        encodeBackup(
          currency: r'$',
          categories: [oldFood, oldSalary, coffee],
          budgets: [budget('old-food', 9000)],
          entries: [
            entry('lunch', 'old-food'),
            entry('pay', 'old-salary', cents: 100000),
          ],
        ),
      );

      app.backup.restore(backup, replace: false);
      await settle();

      final food = withKey(app, 'foodDrinks').single;
      expect(food.uuid, equals(defaultCategoryUuid('foodDrinks')));
      // The local copy was a fresh seed, so the backup's version wins.
      expect(food.iconCode, equals(7));
      expect(withKey(app, 'salary'), hasLength(1));
      // Only the user's own category is new.
      expect(app.categories.state, hasLength(seeded + 1));
      final entries = {
        for (final e in app.bloc.state.entries) e.uuid: e.categoryUuid,
      };
      expect(entries['lunch'], equals(food.uuid));
      expect(entries['pay'], equals(defaultCategoryUuid('salary')));
      expect(app.budgets.budgetFor(food.uuid)?.limitCents, equals(9000));
      expect(app.budgets.budgetFor('old-food'), isNull);

      // Merging the same backup again changes nothing.
      app.backup.restore(backup, replace: false);
      await settle();
      expect(app.categories.state, hasLength(seeded + 1));
    });

    test('a local category edited after the backup keeps its own fields',
        () async {
      final app = await createTestApp();
      final uuid = defaultCategoryUuid('foodDrinks');
      app.categories.updateCategory(uuid: uuid, iconCode: 3);

      app.backup.restore(
        BackupData(
          categories: [
            category('old-food', name: 'Food & Drinks', nameKey: 'foodDrinks'),
          ],
        ),
        replace: false,
      );

      expect(app.categories.byUuid(uuid)?.iconCode, equals(3));
      expect(withKey(app, 'foodDrinks'), hasLength(1));
    });

    test('a backup category named like a local one is merged into it',
        () async {
      final app = await createTestApp();
      app.categories.addCategory(name: 'Coffee', type: CategoryType.expense);
      final local = app.categories.state.last;

      app.backup.restore(
        BackupData(
          categories: [category('theirs', name: 'coffee')],
          entries: [entry('latte', 'theirs')],
        ),
        replace: false,
      );
      await settle();

      expect(
        app.categories.state.where((c) => c.name.toLowerCase() == 'coffee'),
        hasLength(1),
      );
      expect(
        app.bloc.state.entries.single.categoryUuid,
        equals(local.uuid),
      );
    });

    test('duplicated defaults already saved are folded together at launch',
        () async {
      String encode(List<Map<String, dynamic>> maps) => jsonEncode(maps);
      final a = category('a', name: 'Food & Drinks', nameKey: 'foodDrinks');
      final b = category('b', name: 'Food & Drinks', nameKey: 'foodDrinks');
      final app = await createTestApp({
        KeyData.counterCategoryList: encode([a.toMap(), b.toMap()]),
        KeyData.incomeExpenseList: encode([entry('x', 'b').toMap()]),
        KeyData.categoryBudgetList: encode([budget('b', 5000).toMap()]),
      });

      expect(withKey(app, 'foodDrinks').single.uuid, equals('a'));
      expect(app.bloc.state.entries.single.categoryUuid, equals('a'));
      expect(app.budgets.budgetFor('a')?.limitCents, equals(5000));
    });

    test('a replace restore of a backup with duplicates keeps one copy',
        () async {
      final app = await createTestApp();
      app.backup.restore(
        BackupData(
          categories: [
            category('a', name: 'Rent', nameKey: 'rent'),
            category('b', name: 'Rent', nameKey: 'rent'),
          ],
          entries: [entry('x', 'b')],
        ),
        replace: true,
      );
      await settle();

      expect(withKey(app, 'rent').single.uuid, equals('a'));
      expect(app.bloc.state.entries.single.categoryUuid, equals('a'));
    });
  });

  group('subcategories', () {
    late AppDependencies app;
    late CounterCategory food;
    setUp(() async {
      app = await createTestApp();
      food = withKey(app, 'foodDrinks').single;
    });

    test('nest one level deep under a parent of the same type', () {
      final cubit = app.categories
        ..addCategory(
          name: 'Coffee',
          type: CategoryType.expense,
          parentUuid: food.uuid,
        );
      final coffee = cubit.state.last;
      expect(coffee.parentUuid, equals(food.uuid));

      // Under a subcategory, or a parent of the other type: top-level.
      cubit
        ..addCategory(
          name: 'Espresso',
          type: CategoryType.expense,
          parentUuid: coffee.uuid,
        )
        ..addCategory(
          name: 'Tips',
          type: CategoryType.income,
          parentUuid: food.uuid,
        );
      expect(cubit.state[cubit.state.length - 2].parentUuid, isNull);
      expect(cubit.state.last.parentUuid, isNull);

      // A parent can't become a subcategory itself.
      final transport = withKey(app, 'transport').single;
      cubit.updateCategory(uuid: food.uuid, parentUuid: transport.uuid);
      expect(cubit.byUuid(food.uuid)?.parentUuid, isNull);

      // Display order puts it under its parent.
      final tree = cubit.tree.map((c) => c.uuid).toList();
      expect(tree.indexOf(coffee.uuid), equals(tree.indexOf(food.uuid) + 1));
    });

    test("a parent's budget, filter and alerts cover its subcategories",
        () async {
      final cubit = app.categories
        ..addCategory(
          name: 'Coffee',
          type: CategoryType.expense,
          parentUuid: food.uuid,
        );
      final coffee = cubit.state.last;
      app.bloc
        ..add(IncomeExpenseEvent(amountCents: -300, category: coffee))
        ..add(IncomeExpenseEvent(amountCents: -200, category: food));
      await settle();

      expect(
        spentThisMonth(app.bloc.state.entries, cubit.withChildren(food.uuid)),
        equals(500),
      );

      app.filter.changeCriteria(
        TransactionCriteria(categoryUuids: {food.uuid}),
      );
      await settle();
      expect(app.filter.state.entries, hasLength(2));
    });

    test('deleting a parent leaves its subcategories top-level', () {
      final cubit = app.categories
        ..addCategory(
          name: 'Coffee',
          type: CategoryType.expense,
          parentUuid: food.uuid,
        );
      final coffee = cubit.state.last;
      cubit
        ..archiveCategory(food.uuid)
        ..deleteCategory(uuid: food.uuid);

      final orphan = cubit.byUuid(coffee.uuid)!;
      expect(orphan.parentUuid, isNull);
      // It was archived with its parent, and stays so.
      expect(orphan.archived, isTrue);
    });
  });

  group('archiving', () {
    late AppDependencies app;
    setUp(() async => app = await createTestApp());

    test('hides a category and its subcategories from the pickers', () async {
      final cubit = app.categories;
      final food = withKey(app, 'foodDrinks').single;
      cubit.addCategory(
        name: 'Coffee',
        type: CategoryType.expense,
        parentUuid: food.uuid,
      );
      final coffee = cubit.state.last;
      app.bloc.add(IncomeExpenseEvent(amountCents: -300, category: coffee));
      await settle();

      cubit.archiveCategory(food.uuid);
      await settle();

      final active = cubit.activeOf(CategoryType.expense);
      expect(active, isNot(contains(cubit.byUuid(food.uuid))));
      expect(active.map((c) => c.uuid), isNot(contains(coffee.uuid)));
      expect(cubit.isArchived(cubit.byUuid(coffee.uuid)!), isTrue);
      // Its entries keep it.
      expect(
        app.bloc.state.entries.single.categoryUuid,
        equals(coffee.uuid),
      );

      cubit.unarchiveCategory(food.uuid);
      expect(
        cubit.activeOf(CategoryType.expense).map((c) => c.uuid),
        containsAll([food.uuid, coffee.uuid]),
      );
    });

    test('the "Other" fallbacks cannot be archived', () {
      app.categories.archiveCategory(kDefaultExpenseCategoryUuid);
      expect(
        app.categories.byUuid(kDefaultExpenseCategoryUuid)?.archived,
        isFalse,
      );
    });

    test('survives a backup round-trip', () {
      app.categories.archiveCategory(defaultCategoryUuid('rent'));
      final backup = decodeBackup(app.backup.encodeCurrent());
      final rent = backup.categories.firstWhere(
        (c) => c.uuid == defaultCategoryUuid('rent'),
      );
      expect(rent.archived, isTrue);
    });
  });

  group('merging', () {
    late AppDependencies app;
    setUp(() async => app = await createTestApp());

    test('moves entries, subcategories and the budget, then removes it',
        () async {
      final cubit = app.categories;
      final source = withKey(app, 'groceries').single;
      final target = withKey(app, 'foodDrinks').single;
      cubit.addCategory(
        name: 'Fruit',
        type: CategoryType.expense,
        parentUuid: source.uuid,
      );
      final fruit = cubit.state.last;
      app.budgets.setBudget(categoryUuid: source.uuid, limitCents: 7000);
      app.bloc.add(IncomeExpenseEvent(amountCents: -400, category: source));
      await settle();

      cubit.mergeCategory(sourceUuid: source.uuid, targetUuid: target.uuid);
      await settle();

      expect(cubit.byUuid(source.uuid), isNull);
      expect(cubit.byUuid(fruit.uuid)?.parentUuid, equals(target.uuid));
      expect(
        app.bloc.state.entries.single.categoryUuid,
        equals(target.uuid),
      );
      expect(app.budgets.budgetFor(target.uuid)?.limitCents, equals(7000));
      expect(app.budgets.budgetFor(source.uuid), isNull);
    });

    test("the target's own budget is kept", () async {
      final source = withKey(app, 'groceries').single;
      final target = withKey(app, 'foodDrinks').single;
      app.budgets
        ..setBudget(categoryUuid: source.uuid, limitCents: 7000)
        ..setBudget(categoryUuid: target.uuid, limitCents: 3000);

      app.categories.mergeCategory(
        sourceUuid: source.uuid,
        targetUuid: target.uuid,
      );
      await settle();

      expect(app.budgets.state.single.limitCents, equals(3000));
    });

    test('refuses what would break the rules', () {
      final cubit = app.categories;
      final food = withKey(app, 'foodDrinks').single;
      final rent = withKey(app, 'rent').single;
      final salary = withKey(app, 'salary').single;
      cubit.addCategory(
        name: 'Coffee',
        type: CategoryType.expense,
        parentUuid: food.uuid,
      );
      final coffee = cubit.state.last;

      // Another type, a fallback as the source, into itself or its own
      // subcategory, or a parent under a subcategory.
      expect(cubit.canMerge(food.uuid, salary.uuid), isFalse);
      expect(cubit.canMerge(kDefaultExpenseCategoryUuid, rent.uuid), isFalse);
      expect(cubit.canMerge(food.uuid, food.uuid), isFalse);
      expect(cubit.canMerge(food.uuid, coffee.uuid), isFalse);
      cubit.addCategory(
        name: 'Deposit',
        type: CategoryType.expense,
        parentUuid: rent.uuid,
      );
      expect(cubit.canMerge(food.uuid, cubit.state.last.uuid), isFalse);

      // Into "Other", and a subcategory into its parent, are fine.
      expect(cubit.canMerge(rent.uuid, kDefaultExpenseCategoryUuid), isTrue);
      expect(cubit.canMerge(coffee.uuid, food.uuid), isTrue);
    });
  });

  test('reordering one type keeps the other in place', () async {
    final app = await createTestApp();
    final cubit = app.categories;
    final before = cubit.state.map((c) => c.uuid).toList();
    final expenses = [
      for (final c in cubit.state)
        if (c.type == CategoryType.expense) c.uuid,
    ];

    cubit.reorder(expenses.reversed.toList());

    final after = cubit.state.map((c) => c.uuid).toList();
    for (var i = 0; i < before.length; i++) {
      final wasIncome = cubit.byUuid(before[i])!.type == CategoryType.income;
      if (wasIncome) expect(after[i], equals(before[i]));
    }
    expect(
      [
        for (final c in cubit.state)
          if (c.type == CategoryType.expense) c.uuid,
      ],
      equals(expenses.reversed.toList()),
    );
  });
}
