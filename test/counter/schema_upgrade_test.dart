import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

import '../helpers/helpers.dart';

const _at = '2026-12-01T09:30:00.123456';

String _schema(int version) =>
    File('test/fixtures/schemas/v$version.sql').readAsStringSync();

/// A phone's data as [version] stored it.
void _fill(sqlite.Database raw, int version) {
  raw.execute(_schema(version));
  final (amount, limit) = version == 1
      ? ('amount', 'limit_amount')
      : ('amount_cents', 'limit_cents');
  final (tea, pay, food) =
      version == 1 ? ('-0.29', '1500.5', '120.5') : ('-29', '150050', '12050');
  raw
    ..execute(
      'INSERT INTO categories (uuid, name, type, color_code, icon_code, '
      "created_at, updated_at, position) VALUES ('food', 'Food', 'expense', "
      "1, 2, '$_at', '$_at', 0)",
    )
    ..execute(
      'INSERT INTO entries (uuid, $amount, description, category_uuid, '
      'created_at, updated_at, edited_at, position) VALUES '
      "('a', $tea, 'tea', 'food', '$_at', '$_at', '$_at', 0), "
      "('b', $pay, NULL, NULL, '$_at', '$_at', NULL, 1)",
    )
    ..execute(
      'INSERT INTO budgets (category_uuid, $limit, created_at, updated_at, '
      "position) VALUES ('food', $food, '$_at', '$_at', 0)",
    );
  if (version >= 3) {
    raw.execute("INSERT INTO deleted_entries VALUES ('gone', '$_at')");
  }
}

/// Tables with their columns, and indexes, whatever order they came in.
Object _shape(sqlite.Database raw) => {
      for (final t in raw.select(
        'SELECT type, name FROM sqlite_master WHERE sql IS NOT NULL',
      ))
        '${t['type']} ${t['name']}': {
          for (final c in raw.select('PRAGMA table_info("${t['name']}")'))
            [
              for (final k in ['name', 'type', 'notnull', 'dflt_value', 'pk'])
                c[k],
            ].join(' '),
        },
    };

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initTestPreferences({KeyData.sqliteMigrationDone: true});
    dir = Directory.systemTemp.createTempSync('wallet_upgrade_test');
    file = File('${dir.path}/wallet.sqlite');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  T withRaw<T>(T Function(sqlite.Database raw) body) {
    final raw = sqlite.sqlite3.open(file.path);
    try {
      return body(raw);
    } finally {
      raw.close();
    }
  }

  final current = AppDatabase(NativeDatabase.memory()).schemaVersion;

  test('the current schema is recorded', () async {
    final db = AppDatabase(NativeDatabase(file));
    final rows = await db
        .customSelect(
          'SELECT sql FROM sqlite_master WHERE sql IS NOT NULL '
          'ORDER BY type DESC, name',
        )
        .get();
    await db.close();
    final sql = '${rows.map((r) => '${r.read<String>('sql')};').join('\n')}\n'
        'PRAGMA user_version = $current;\n';
    final recorded = File('test/fixtures/schemas/v$current.sql');
    expect(
      recorded.existsSync() ? recorded.readAsStringSync() : null,
      sql,
      reason: 'A changed table needs a new schemaVersion with its own upgrade '
          'step, and this text as test/fixtures/schemas/v<N>.sql',
    );
  });

  for (var version = 1; version <= current; version++) {
    test('version $version upgrades with its data', () async {
      withRaw((raw) => _fill(raw, version));

      final repo = await CounterRepository.open(
        database: AppDatabase(NativeDatabase(file)),
      );
      final entries = repo.getIncomeExpenseList();
      expect(
        entries.map((e) => (e.uuid, e.amountCents, e.description)),
        [('a', -29, 'tea'), ('b', 150050, null)],
      );
      expect(entries.first.categoryUuid, 'food');
      expect(entries.first.occurredAt, DateTime.parse(_at));
      expect(entries.first.editedAt, DateTime.parse(_at));
      expect(repo.getCounterCategoryList().single.name, 'Food');
      expect(repo.getCategoryBudgetList().single.limitCents, 12050);
      expect(repo.getEntryDeletions(), hasLength(version >= 3 ? 1 : 0));
      await repo.close();

      // The same tables as a new install, so later steps can rely on them.
      final fresh = sqlite.sqlite3.openInMemory()..execute(_schema(current));
      withRaw((raw) {
        expect(_shape(raw), _shape(fresh));
        expect(raw.userVersion, current);
      });
      fresh.close();
    });
  }

  test('an upgrade that fails partway changes nothing, and can be retried',
      () async {
    withRaw((raw) {
      _fill(raw, 3);
      // Step 4 goes through, then step 5 fails: its column is there already.
      raw.execute('ALTER TABLE entries ADD COLUMN receipt_image TEXT');
    });
    final before = withRaw(_shape);

    await expectLater(
      CounterRepository.open(database: AppDatabase(NativeDatabase(file))),
      throwsA(anything),
    );
    withRaw((raw) {
      expect(_shape(raw), before);
      expect(raw.userVersion, 3);
      raw.execute('ALTER TABLE entries DROP COLUMN receipt_image');
    });

    final repo = await CounterRepository.open(
      database: AppDatabase(NativeDatabase(file)),
    );
    expect(repo.getIncomeExpenseList(), hasLength(2));
    await repo.close();
  });

  group('the copy made before an upgrade', () {
    late File copy;
    setUp(() => copy = File('${dir.path}/before-update/wallet.sqlite'));

    int copiedVersion() {
      final raw = sqlite.sqlite3.open(copy.path);
      try {
        return raw.userVersion;
      } finally {
        raw.close();
      }
    }

    // In a background isolate, as in the app.
    Future<CounterRepository> open() => CounterRepository.open(
          database: AppDatabase(NativeDatabase.createInBackground(file)),
        );

    for (var version = 1; version < current; version++) {
      test('from version $version brings everything back', () async {
        withRaw((raw) => _fill(raw, version));
        final repo = await open();
        expect(copiedVersion(), version);
        expect(repo.hasUpdateSnapshot, isTrue);

        final app = AppDependencies(repo);
        await pumpEventQueue();
        app.bloc.add(
          IncomeExpenseEvent(amountCents: -999, description: 'later'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(app.bloc.state.entries, hasLength(3));

        app.backup.restore(await repo.loadUpdateSnapshot(), replace: true);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          app.bloc.state.entries.map((e) => (e.uuid, e.amountCents)).toSet(),
          {('a', -29), ('b', 150050)},
        );
        expect(app.categories.byUuid('food')?.name, 'Food');
        expect(app.budgets.budgetFor('food')?.limitCents, 12050);
        // Still there, and still as the old version left it.
        expect(copiedVersion(), version);
        await repo.close();
      });
    }

    test('is not made for a new or up-to-date database', () async {
      await (await open()).close();
      final repo = await open();
      expect(repo.hasUpdateSnapshot, isFalse);
      expect(copy.existsSync(), isFalse);
      await repo.close();
    });

    test('replaces the last one, and one cut short', () async {
      copy.parent.createSync();
      copy.writeAsStringSync('old');
      File('${copy.path}.new').writeAsStringSync('cut short');
      withRaw((raw) => _fill(raw, 4));
      await (await open()).close();
      expect(copiedVersion(), 4);
      expect(copy.parent.listSync(), hasLength(1));
    });

    test('failing does not stop the upgrade', () async {
      // A file where the folder should go.
      File('${dir.path}/before-update').writeAsStringSync('');
      withRaw((raw) => _fill(raw, 4));
      final repo = await open();
      expect(repo.getIncomeExpenseList(), hasLength(2));
      expect(repo.hasUpdateSnapshot, isFalse);
      await repo.close();
    });
  });

  test('a database from a newer version is refused, untouched', () async {
    withRaw((raw) {
      _fill(raw, current);
      raw.userVersion = current + 1;
    });
    await expectLater(
      CounterRepository.open(database: AppDatabase(NativeDatabase(file))),
      throwsA(anything),
    );
    expect(withRaw((raw) => raw.userVersion), current + 1);
  });
}
