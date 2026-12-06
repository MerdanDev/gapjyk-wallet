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
        categoryUuid: cat?.uuid,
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

  // Entries as the JSON store held them: each embedding its category.
  Map<String, dynamic> legacy(IncomeExpense e, CounterCategory? c) => {
        ...e.toMap()..remove('categoryUuid'),
        if (c != null) 'category': c.toMap(),
      };

  String encode(List<Object> items) => jsonEncode(
        items
            .map(
              (e) => switch (e) {
                IncomeExpense() => e.toMap(),
                CounterCategory() => e.toMap(),
                CategoryBudget() => e.toMap(),
                Map<String, dynamic>() => e,
                _ => throw ArgumentError(e),
              },
            )
            .toList(),
      );

  late Directory dir;
  CounterRepository? open;

  /// Opens a repository on [db], closing the one open before: a restart.
  Future<CounterRepository> reopen(AppDatabase db) async {
    await open?.close();
    return open = await CounterRepository.open(database: db);
  }

  setUp(() async {
    open = null;
    await initTestPreferences();
    dir = Directory.systemTemp.createTempSync('wallet_db_test');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  tearDown(() async {
    await open?.close();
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
        legacy(entry('a', cat: food), food),
        legacy(entry('b', cat: orphan, editedAt: t), orphan),
      ]),
      KeyData.categoryBudgetList: encode([budget]),
    });
    final json = SingletonSharedPreference.loadIncomeExpenseList();

    final repo = await reopen(fileDb());

    expect(repo.usesSqlite, isTrue);
    expect(SingletonSharedPreference.loadSqliteMigrationDone(), isTrue);
    expect(
      repo.getIncomeExpenseList(),
      equals([entry('a', cat: food), entry('b', cat: orphan, editedAt: t)]),
    );
    expect(
      repo.getCounterCategoryList(),
      equals([food, orphan]),
    );
    expect(repo.getCategoryBudgetList(), equals([budget]));
    // The JSON stays as it was: a recovery copy, never written again.
    await repo.setIncomeExpenseList([]);
    expect(SingletonSharedPreference.loadIncomeExpenseList(), equals(json));
  });

  test('edits survive a restart, in order, without the JSON store', () async {
    final food = category('food');
    final repo = await reopen(fileDb());
    await repo.setCounterCategoryList([food]);
    final a = entry('a', cat: food);
    final b = entry('bb', cat: food);
    final c = entry('ccc');
    await repo.setIncomeExpenseList([a, b]);
    // Edit in place, delete, and append: the incremental path.
    final edited = b.copyWith(amount: -99, editedAt: t);
    await repo.setIncomeExpenseList([edited, c]);
    await repo.setCategoryBudgetList([budget]);

    final restarted = await reopen(fileDb());

    expect(restarted.getIncomeExpenseList(), equals([edited, c]));
    expect(restarted.getCategoryBudgetList(), equals([budget]));
    expect(SingletonSharedPreference.loadIncomeExpenseList(), isNull);
  });

  test('a reordered list (e.g. a restore) is stored in its new order',
      () async {
    final repo = await reopen(fileDb());
    final list = [entry('a'), entry('bb'), entry('ccc')];
    await repo.setIncomeExpenseList(list);
    await repo.setIncomeExpenseList(list.reversed.toList());

    final restarted = await reopen(fileDb());

    expect(
      restarted.getIncomeExpenseList().map((e) => e.uuid),
      equals(['ccc', 'bb', 'a']),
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
        KeyData.incomeExpenseList: encode([legacy(entry('a'), food)]),
      });

      final repo = await reopen(broken());

      expect(repo.usesSqlite, isFalse);
      expect(SingletonSharedPreference.loadSqliteMigrationDone(), isFalse);
      expect(
        repo.getIncomeExpenseList(),
        equals([entry('a', cat: food)]),
      );
      await repo.setIncomeExpenseList([]);
      expect(repo.getIncomeExpenseList(), isEmpty);
    });

    test('after it, init fails rather than show stale data', () async {
      await initTestPreferences({KeyData.sqliteMigrationDone: true});

      await expectLater(
        CounterRepository.open(database: broken()),
        throwsStateError,
      );
    });
  });
}
