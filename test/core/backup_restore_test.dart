import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  final when = DateTime(2025, 3, 4, 10);
  final backupCategory = CounterCategory(
    uuid: 'backup-cat',
    name: 'From backup',
    type: CategoryType.expense,
    createdAt: when,
    updatedAt: when,
  );
  final backup = BackupData(
    categories: [backupCategory],
    budgets: [
      CategoryBudget(
        categoryUuid: 'backup-cat',
        limitCents: 4000,
        createdAt: when,
        updatedAt: when,
      ),
    ],
    entries: [
      IncomeExpense(
        uuid: 'from-backup',
        amountCents: -900,
        categoryUuid: 'backup-cat',
        createdAt: when,
        updatedAt: when,
      ),
    ],
  );

  Future<void> seedLocal() async {
    app.categories.addCategory(name: 'Local only', type: CategoryType.expense);
    app.bloc.add(IncomeExpenseEvent(amountCents: -300, description: 'local'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  Future<void> restore({required bool replace}) async {
    app.backup.restore(backup, replace: replace);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('replace makes the data exactly the backup', () async {
    await seedLocal();
    await restore(replace: true);

    final data = app.bloc.state.entries;
    // Regression: restore only merged, so deleted entries came back and local
    // ones stayed.
    expect(data.map((e) => e.uuid), equals(['from-backup']));
    final names = app.categories.state.map((c) => c.name);
    expect(names, contains('From backup'));
    expect(names, isNot(contains('Local only')));
    // The fallback categories entries rely on survive a replace.
    expect(
      app.categories.state.map((c) => c.uuid),
      containsAll([kDefaultExpenseCategoryUuid, kDefaultIncomeCategoryUuid]),
    );
    expect(app.budgets.budgetFor('backup-cat')?.limitCents, equals(4000));
    expect(data.single.categoryUuid, equals('backup-cat'));
    expect(
      app.categories.byUuid('backup-cat'),
      equals(backupCategory),
    );
  });

  group('a legacy CSV backup, whose entries only embed their category,', () {
    // One CSV line: the entry's six columns, then its category's.
    final csv = [
      ...backup.entries.single.toListString(),
      ...backupCategory.toListString(),
    ].join(',');

    for (final replace in [true, false]) {
      test('keeps that category (${replace ? 'replace' : 'merge'})', () async {
        app.backup.restore(
          decodeBackup(utf8.encode(csv)),
          replace: replace,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(
          app.categories.byUuid('backup-cat')?.name,
          equals('From backup'),
        );
        expect(
          app.bloc.state.entries
              .where((e) => e.uuid == 'from-backup')
              .single
              .categoryUuid,
          equals('backup-cat'),
        );
      });
    }
  });

  test('merge adds the backup to the current data', () async {
    await seedLocal();
    await restore(replace: false);

    final uuids = app.bloc.state.entries.map((e) => e.uuid);
    expect(uuids, contains('from-backup'));
    expect(app.bloc.state.entries.any((e) => e.description == 'local'), isTrue);
    expect(
      app.categories.state.map((c) => c.name),
      containsAll(['From backup', 'Local only']),
    );
  });

  group('merge keeps the most recent edit', () {
    Future<IncomeExpense> addThenEdit() async {
      final bloc = app.bloc
        ..add(
          IncomeExpenseEvent(amountCents: -1000, updatedAt: DateTime.now()),
        );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final original = bloc.state.entries.last;
      // Fix the amount and move it a week back: the transaction date is now
      // earlier than the backup's copy, but the edit is newer.
      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: original.uuid,
          amountCents: -2000,
          updatedAt: DateTime.now().subtract(const Duration(days: 7)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return original;
    }

    Future<IncomeExpense> mergeAndRead(IncomeExpense stale) async {
      app.backup.restore(
        BackupData(entries: [stale]),
        replace: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return app.bloc.state.entries.firstWhere((e) => e.uuid == stale.uuid);
    }

    test('over a backup copy dated later but edited earlier', () async {
      final original = await addThenEdit();
      final stale = original.copyWith(
        editedAt: DateTime.now().subtract(const Duration(days: 1)),
      );

      // Regression: merge compared the transaction dates, so the stale copy
      // (dated today) beat the fresh edit (dated last week).
      expect((await mergeAndRead(stale)).amountCents, equals(-2000));
    });

    test('over an older backup without edit times', () async {
      final original = await addThenEdit();
      final legacy = IncomeExpense(
        uuid: original.uuid,
        amountCents: -1000,
        categoryUuid: original.categoryUuid,
        createdAt: original.createdAt,
        updatedAt: DateTime.now(),
      );

      expect((await mergeAndRead(legacy)).amountCents, equals(-2000));
    });

    test('and takes the backup when its edit is newer', () async {
      final original = await addThenEdit();
      final newer = original.copyWith(
        amountCents: -3000,
        editedAt: DateTime.now().add(const Duration(minutes: 1)),
      );

      expect((await mergeAndRead(newer)).amountCents, equals(-3000));
    });
  });

  test('backups keep the edit time', () {
    final edited = DateTime(2025, 6, 1, 8, 30);
    final bytes = encodeBackup(
      currency: r'$',
      categories: const [],
      budgets: const [],
      entries: [backup.entries.single.copyWith(editedAt: edited)],
    );
    expect(decodeBackup(bytes).entries.single.editedAt, equals(edited));
    // Rows from before the column existed have none.
    expect(
      decodeBackup(
        encodeBackup(
          currency: r'$',
          categories: const [],
          budgets: const [],
          entries: backup.entries,
        ),
      ).entries.single.editedAt,
      isNull,
    );
  });
}
