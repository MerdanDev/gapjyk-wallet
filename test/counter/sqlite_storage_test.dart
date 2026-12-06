import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show LazyDatabase, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

import '../helpers/helpers.dart';

void main() {
  final t = DateTime(2025, 3, 4, 10, 30, 15, 123, 456);
  CounterCategory category(String uuid, {String name = 'Food'}) =>
      CounterCategory(
        uuid: uuid,
        name: name,
        type: CategoryType.expense,
        colorCode: 0xFF00FF00,
        iconCode: 42,
        createdAt: t,
        updatedAt: t,
      );
  IncomeExpense entry(
    String uuid, {
    double amount = -5,
    CounterCategory? cat,
    DateTime? editedAt,
  }) =>
      IncomeExpense(
        uuid: uuid,
        amount: amount,
        description: 'note $uuid',
        category: cat,
        createdAt: t,
        updatedAt: t.add(Duration(hours: uuid.length)),
        editedAt: editedAt,
      );
  final budget = CategoryBudget(
    categoryUuid: 'food',
    limit: 120.5,
    createdAt: t,
    updatedAt: t,
  );

  String encode(List<Object> items) => jsonEncode(
        items
            .map(
              (e) => switch (e) {
                IncomeExpense() => e.toMap(),
                CounterCategory() => e.toMap(),
                CategoryBudget() => e.toMap(),
                _ => throw ArgumentError(e),
              },
            )
            .toList(),
      );

  late Directory dir;
  setUp(() async {
    await initTestPreferences();
    dir = Directory.systemTemp.createTempSync('wallet_db_test');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  tearDown(() async {
    await CounterRepository.close();
    dir.deleteSync(recursive: true);
  });

  AppDatabase fileDb() =>
      AppDatabase(NativeDatabase(File('${dir.path}/wallet.sqlite')));

  test('the first launch copies the JSON store into SQLite', () async {
    final food = category('food');
    // An entry whose category was dropped from the list still embeds it.
    final orphan = category('gone', name: 'Old category');
    await initTestPreferences({
      KeyData.counterCategoryList: encode([food]),
      KeyData.incomeExpenseList: encode([
        entry('a', cat: food),
        entry('b', cat: orphan, editedAt: t),
      ]),
      KeyData.categoryBudgetList: encode([budget]),
    });
    final json = SingletonSharedPreference.loadIncomeExpenseList();

    await CounterRepository.init(database: fileDb());

    expect(CounterRepository.usesSqlite, isTrue);
    expect(SingletonSharedPreference.loadSqliteMigrationDone(), isTrue);
    expect(
      CounterRepository.getIncomeExpenseList(),
      equals([entry('a', cat: food), entry('b', cat: orphan, editedAt: t)]),
    );
    expect(
      CounterRepository.getCounterCategoryList(),
      equals([food, orphan]),
    );
    expect(CounterRepository.getCategoryBudgetList(), equals([budget]));
    // The JSON stays as it was: a recovery copy, never written again.
    await CounterRepository.setIncomeExpenseList([]);
    expect(SingletonSharedPreference.loadIncomeExpenseList(), equals(json));
  });

  test('edits survive a restart, in order, without the JSON store', () async {
    final food = category('food');
    await CounterRepository.init(database: fileDb());
    await CounterRepository.setCounterCategoryList([food]);
    final a = entry('a', cat: food);
    final b = entry('bb', cat: food);
    final c = entry('ccc');
    await CounterRepository.setIncomeExpenseList([a, b]);
    // Edit in place, delete, and append: the incremental path.
    final edited = b.copyWith(amount: -99, editedAt: t);
    await CounterRepository.setIncomeExpenseList([edited, c]);
    await CounterRepository.setCategoryBudgetList([budget]);

    await CounterRepository.init(database: fileDb());

    expect(CounterRepository.getIncomeExpenseList(), equals([edited, c]));
    expect(CounterRepository.getCategoryBudgetList(), equals([budget]));
    expect(SingletonSharedPreference.loadIncomeExpenseList(), isNull);
  });

  test('a reordered list (e.g. a restore) is stored in its new order',
      () async {
    await CounterRepository.init(database: fileDb());
    final list = [entry('a'), entry('bb'), entry('ccc')];
    await CounterRepository.setIncomeExpenseList(list);
    await CounterRepository.setIncomeExpenseList(list.reversed.toList());

    await CounterRepository.init(database: fileDb());

    expect(
      CounterRepository.getIncomeExpenseList().map((e) => e.uuid),
      equals(['ccc', 'bb', 'a']),
    );
  });

  test('entries load with the current version of their category', () async {
    final food = category('food');
    await CounterRepository.init(database: fileDb());
    await CounterRepository.setCounterCategoryList([food]);
    await CounterRepository.setIncomeExpenseList([entry('a', cat: food)]);
    final renamed = food.copyWith(name: 'Meals');
    await CounterRepository.setCounterCategoryList([renamed]);

    await CounterRepository.init(database: fileDb());

    // Only the category's id is stored per entry, so no stale copy survives.
    expect(
      CounterRepository.getIncomeExpenseList().single.category,
      equals(renamed),
    );
  });

  group('if SQLite cannot open', () {
    AppDatabase broken() => AppDatabase(
          LazyDatabase(() async => throw StateError('no sqlite')),
        );

    test('before the first copy, the JSON store keeps working', () async {
      final food = category('food');
      await initTestPreferences({
        KeyData.counterCategoryList: encode([food]),
        KeyData.incomeExpenseList: encode([entry('a', cat: food)]),
      });

      await CounterRepository.init(database: broken());

      expect(CounterRepository.usesSqlite, isFalse);
      expect(SingletonSharedPreference.loadSqliteMigrationDone(), isFalse);
      expect(
        CounterRepository.getIncomeExpenseList(),
        equals([entry('a', cat: food)]),
      );
      await CounterRepository.setIncomeExpenseList([]);
      expect(CounterRepository.getIncomeExpenseList(), isEmpty);
    });

    test('after it, init fails rather than show stale data', () async {
      await initTestPreferences({KeyData.sqliteMigrationDone: true});

      await expectLater(
        CounterRepository.init(database: broken()),
        throwsStateError,
      );
      expect(CounterRepository.usesSqlite, isFalse);
    });
  });
}
