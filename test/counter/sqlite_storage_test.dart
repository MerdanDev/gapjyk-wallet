import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show LazyDatabase, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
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
    int amountCents = -500,
    CounterCategory? cat,
    DateTime? editedAt,
  }) =>
      IncomeExpense(
        uuid: uuid,
        amountCents: amountCents,
        description: 'note $uuid',
        categoryUuid: cat?.uuid,
        createdAt: t,
        updatedAt: t.add(Duration(hours: uuid.length)),
        editedAt: editedAt,
      );
  final budget = CategoryBudget(
    categoryUuid: 'food',
    limitCents: 12050,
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
    final edited = b.copyWith(amountCents: -9900, editedAt: t);
    await repo.setIncomeExpenseList([edited, c]);
    await repo.setCategoryBudgetList([budget]);

    final restarted = await reopen(fileDb());

    expect(restarted.getIncomeExpenseList(), equals([edited, c]));
    expect(restarted.getCategoryBudgetList(), equals([budget]));
    expect(SingletonSharedPreference.loadIncomeExpenseList(), isNull);
  });

  test('a schema v1 database (decimal amounts) migrates to cents', () async {
    await initTestPreferences({KeyData.sqliteMigrationDone: true});
    final at = t.toIso8601String();
    // The tables as schema v1 created them: money as REAL decimal units.
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw
          ..execute(
            'CREATE TABLE entries (uuid TEXT NOT NULL, amount REAL NOT NULL, '
            'description TEXT NULL, category_uuid TEXT NULL, '
            'created_at TEXT NOT NULL, updated_at TEXT NOT NULL, '
            'edited_at TEXT NULL, position INTEGER NOT NULL, '
            'PRIMARY KEY (uuid))',
          )
          ..execute(
            'CREATE TABLE categories (uuid TEXT NOT NULL, name TEXT NOT NULL, '
            'name_key TEXT NULL, type TEXT NOT NULL, color_code INTEGER NULL, '
            'icon_code INTEGER NULL, created_at TEXT NOT NULL, '
            'updated_at TEXT NOT NULL, position INTEGER NOT NULL, '
            'PRIMARY KEY (uuid))',
          )
          ..execute(
            'CREATE TABLE budgets (category_uuid TEXT NOT NULL, '
            'limit_amount REAL NOT NULL, created_at TEXT NOT NULL, '
            'updated_at TEXT NOT NULL, position INTEGER NOT NULL, '
            'PRIMARY KEY (category_uuid))',
          )
          ..execute('CREATE INDEX entries_updated_at ON entries (updated_at)')
          ..execute(
            'CREATE INDEX entries_category_uuid ON entries (category_uuid)',
          )
          // 0.29 and 1.15 are not exact in binary floating point.
          ..execute(
            'INSERT INTO entries VALUES '
            "('a', -0.29, 'tea', NULL, '$at', '$at', NULL, 0), "
            "('b', 1.15, NULL, NULL, '$at', '$at', NULL, 1), "
            "('c', -1234567.89, NULL, NULL, '$at', '$at', NULL, 2)",
          )
          ..execute(
            "INSERT INTO budgets VALUES ('food', 120.5, '$at', '$at', 0)",
          )
          ..execute('PRAGMA user_version = 1'),
      ),
    );

    final repo = await reopen(db);

    expect(
      repo.getIncomeExpenseList().map((e) => (e.uuid, e.amountCents)),
      equals([('a', -29), ('b', 115), ('c', -123456789)]),
    );
    expect(repo.getIncomeExpenseList().first.description, equals('tea'));
    expect(repo.getCategoryBudgetList().single.limitCents, equals(12050));
    // The rebuilt table keeps its indexes.
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name = 'entries' AND sql IS NOT NULL",
        )
        .map((row) => row.read<String>('name'))
        .get();
    expect(
      indexes,
      unorderedEquals(['entries_updated_at', 'entries_category_uuid']),
    );
    // v3 added the delete markers' table.
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name = 'deleted_entries'",
        )
        .get();
    expect(tables, hasLength(1));
  });

  test('a schema v3 database gains the subcategory and archive columns',
      () async {
    await initTestPreferences({KeyData.sqliteMigrationDone: true});
    final at = t.toIso8601String();
    const green = 0xFF00FF00;
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) => raw
          ..execute(
            'CREATE TABLE entries (uuid TEXT NOT NULL, '
            'amount_cents INTEGER NOT NULL, description TEXT NULL, '
            'category_uuid TEXT NULL, created_at TEXT NOT NULL, '
            'updated_at TEXT NOT NULL, edited_at TEXT NULL, '
            'position INTEGER NOT NULL, PRIMARY KEY (uuid))',
          )
          ..execute(
            'CREATE TABLE categories (uuid TEXT NOT NULL, name TEXT NOT NULL, '
            'name_key TEXT NULL, type TEXT NOT NULL, color_code INTEGER NULL, '
            'icon_code INTEGER NULL, created_at TEXT NOT NULL, '
            'updated_at TEXT NOT NULL, position INTEGER NOT NULL, '
            'PRIMARY KEY (uuid))',
          )
          ..execute(
            'CREATE TABLE budgets (category_uuid TEXT NOT NULL, '
            'limit_cents INTEGER NOT NULL, created_at TEXT NOT NULL, '
            'updated_at TEXT NOT NULL, position INTEGER NOT NULL, '
            'PRIMARY KEY (category_uuid))',
          )
          ..execute(
            'CREATE TABLE deleted_entries (uuid TEXT NOT NULL, '
            'deleted_at TEXT NOT NULL, PRIMARY KEY (uuid))',
          )
          ..execute(
            'INSERT INTO categories VALUES '
            "('food', 'Food', NULL, 'expense', $green, 42, '$at', '$at', 0)",
          )
          ..execute(
            "INSERT INTO entries VALUES ('old', -100, 'tea', 'food', "
            "'$at', '$at', NULL, 0)",
          )
          ..execute('PRAGMA user_version = 3'),
      ),
    );

    final repo = await reopen(db);

    expect(repo.getCounterCategoryList(), equals([category('food')]));
    // Schema v6 adds the table for recurring rules.
    expect(repo.getRecurringEntries(), isEmpty);
    // Schema v5 adds the receipt photo to entries.
    final old = repo.getIncomeExpenseList().single;
    expect((old.description, old.receiptImage), ('tea', null));
    await repo.setIncomeExpenseList([old.copyWith(receiptImage: 'a.jpg')]);
    expect(
      (await db.select(db.entries).get()).single.receiptImage,
      equals('a.jpg'),
    );
    final coffee = CounterCategory(
      uuid: 'coffee',
      name: 'Coffee',
      type: CategoryType.expense,
      parentUuid: 'food',
      archived: true,
      createdAt: t,
      updatedAt: t,
    );
    await repo.setCounterCategoryList([category('food'), coffee]);
    final rows = await db.select(db.categories).get();
    expect(rows.last.parentUuid, equals('food'));
    expect(rows.last.archived, isTrue);
  });

  test('subcategories and archived categories survive a restart', () async {
    final repo = await reopen(fileDb());
    final coffee = CounterCategory(
      uuid: 'coffee',
      name: 'Coffee',
      type: CategoryType.expense,
      parentUuid: 'food',
      archived: true,
      createdAt: t,
      updatedAt: t,
    );
    await repo.setCounterCategoryList([category('food'), coffee]);

    final restarted = await reopen(fileDb());

    expect(
      restarted.getCounterCategoryList(),
      equals([category('food'), coffee]),
    );
  });

  test('delete markers survive a restart', () async {
    final repo = await reopen(fileDb());
    final a = EntryDeletion(uuid: 'a', deletedAt: t);
    final b =
        EntryDeletion(uuid: 'b', deletedAt: t.add(const Duration(hours: 1)));
    await repo.setEntryDeletions([a, b]);
    // A restore brought "a" back: its marker goes.
    await repo.setEntryDeletions([b]);

    final restarted = await reopen(fileDb());

    expect(restarted.getEntryDeletions(), equals([b]));
  });

  test('recurring rules survive a restart', () async {
    final first = await reopen(fileDb());
    final rules = [
      for (final (i, repeats) in Recurrence.values.indexed)
        RecurringEntry(
          uuid: 'rule-$i',
          amountCents: -100 - i,
          description: i == 0 ? null : 'rent',
          categoryUuid: i == 0 ? null : 'food',
          repeats: repeats,
          anchorAt: t,
          nextAt: t.add(Duration(days: i)),
          paused: i == 1,
          deleted: i == 2,
          createdAt: t,
          updatedAt: t,
        ),
    ];
    await first.setRecurringEntries(rules);
    await first.close();
    final second = await reopen(fileDb());
    expect(second.getRecurringEntries(), equals(rules));
  });

  test('any sequence of changes reads back exactly after a restart', () async {
    final rnd = Random(11);
    var repo = await reopen(fileDb());
    var list = <IncomeExpense>[];
    var next = 0;
    IncomeExpense fresh() =>
        entry('n${next++}', amountCents: -rnd.nextInt(999));

    for (var step = 0; step < 300; step++) {
      list = [...list];
      switch (rnd.nextInt(8)) {
        case 0 || 1: // Add, as the bloc does: at the end.
          list.add(fresh());
        case 2: // Edit in place.
          if (list.isEmpty) continue;
          final i = rnd.nextInt(list.length);
          list[i] = list[i].copyWith(amountCents: -rnd.nextInt(999));
        case 3: // Delete one.
          if (list.isEmpty) continue;
          list.removeAt(rnd.nextInt(list.length));
        case 4: // Edit and delete in one save, e.g. a merge.
          if (list.length < 3) continue;
          list
            ..[0] = list[0].copyWith(description: 'merged $step')
            ..removeAt(1)
            ..add(fresh());
        case 5: // Reorder (a restore).
          list.shuffle(rnd);
        case 6: // An equal copy, not the same object.
          if (list.isEmpty) continue;
          final i = rnd.nextInt(list.length);
          list[i] = list[i].copyWith();
        case 7: // A new entry anywhere (a replace restore).
          list.insert(rnd.nextInt(list.length + 1), fresh());
      }
      await repo.setIncomeExpenseList(list);
      if (step % 25 == 0) {
        repo = await reopen(fileDb());
        expect(repo.getIncomeExpenseList(), equals(list), reason: 'step $step');
      }
    }
    repo = await reopen(fileDb());
    expect(repo.getIncomeExpenseList(), equals(list));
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
