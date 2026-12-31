import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  group('CounterBloc', () {
    test('starts loading, then settles over an empty store', () async {
      // A bloc of its own, observed from construction.
      final bloc = AppDependencies(app.repository).bloc;
      expect(bloc.state.loading, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.loading, isFalse);
      expect(bloc.state.entries, isEmpty);
    });

    test('adding an IncomeExpenseEvent stores the entry', () async {
      final bloc = app.bloc;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final countBefore = bloc.state.entries.length;
      bloc.add(IncomeExpenseEvent(amountCents: 10));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.entries.length, equals(countBefore + 1));
      expect(bloc.state.entries.last.amountCents, equals(10));
      expect(bloc.state.loading, isFalse);
    });

    test('IncomeExpenseEvent honors a user-picked updatedAt', () async {
      final bloc = app.bloc;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final picked = DateTime(2020, 3, 4, 9, 30);
      bloc.add(IncomeExpenseEvent(amountCents: 100, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final entry = bloc.state.entries.last;
      expect(entry.updatedAt, equals(picked));
      // createdAt is stamped now, not the picked time.
      expect(entry.createdAt.isAfter(picked), isTrue);
    });

    test('UpdateIncomeExpenseEvent sets updatedAt and leaves createdAt',
        () async {
      final bloc = app.bloc;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(IncomeExpenseEvent(amountCents: 200));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final created = bloc.state.entries.last;

      final picked = DateTime(2019, 1, 2, 8);
      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: created.uuid,
          amountCents: 200,
          updatedAt: picked,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final updated =
          bloc.state.entries.firstWhere((e) => e.uuid == created.uuid);
      expect(updated.updatedAt, equals(picked));
      expect(updated.createdAt, equals(created.createdAt));
    });
    test('SelectUpdateCategory keeps the picked time', () async {
      final bloc = app.bloc;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final picked = DateTime(2021, 6, 7, 8, 9);
      bloc.add(IncomeExpenseEvent(amountCents: -400, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.state.entries.last;

      final category = CounterCategory(
        uuid: 'recategorized',
        name: 'Other',
        type: CategoryType.expense,
        createdAt: DateTime(2021),
        updatedAt: DateTime(2021),
      );
      bloc.add(SelectUpdateCategory(uuids: [entry.uuid], category: category));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final updated =
          bloc.state.entries.firstWhere((e) => e.uuid == entry.uuid);
      expect(updated.categoryUuid, equals('recategorized'));
      expect(updated.updatedAt, equals(picked));
    });

    test('a backdated expense does not count toward this month', () async {
      final bloc = app.bloc;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final lastMonth = DateTime.now().subtract(const Duration(days: 40));
      bloc.add(IncomeExpenseEvent(amountCents: -1000, updatedAt: lastMonth));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final categoryUuid = bloc.state.entries.last.categoryUuid!;
      expect(spentThisMonth(bloc.state.entries, {categoryUuid}), equals(0));

      bloc.add(IncomeExpenseEvent(amountCents: -300));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(spentThisMonth(bloc.state.entries, {categoryUuid}), equals(300));
    });
  });

  // Regression: entries compared equal on uuid + updatedAt alone, so an edit
  // that kept the time produced a state equal to the previous one and Bloc
  // dropped it. The master list changed but the UI never saw it. These assert
  // on the emitted state, which is what widgets render.
  group('edits that keep the picked time still reach the UI', () {
    final picked = DateTime(2022, 5, 6, 7, 8);

    Future<IncomeExpense> addEntry(CounterBloc bloc) async {
      bloc.add(IncomeExpenseEvent(amountCents: -1000, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.state.entries.last;
    }

    IncomeExpense inState(CounterBloc bloc, String uuid) =>
        bloc.state.entries.firstWhere((e) => e.uuid == uuid);

    test('changing the amount', () async {
      final bloc = app.bloc;
      final entry = await addEntry(bloc);

      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: entry.uuid,
          amountCents: -9900,
          updatedAt: picked,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(inState(bloc, entry.uuid).amountCents, equals(-9900));
    });

    test('changing the description', () async {
      final bloc = app.bloc;
      final entry = await addEntry(bloc);

      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: entry.uuid,
          description: 'coffee',
          updatedAt: picked,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(inState(bloc, entry.uuid).description, equals('coffee'));
    });

    test('recategorizing', () async {
      final bloc = app.bloc;
      final entry = await addEntry(bloc);

      final category = CounterCategory(
        uuid: 'moved-here',
        name: 'Moved',
        type: CategoryType.expense,
        createdAt: DateTime(2022),
        updatedAt: DateTime(2022),
      );
      bloc.add(SelectUpdateCategory(uuids: [entry.uuid], category: category));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(inState(bloc, entry.uuid).categoryUuid, equals('moved-here'));
    });
  });

  group('UpdateIncomeExpenseEvent description', () {
    Future<IncomeExpense> addWithDescription(CounterBloc bloc) async {
      bloc.add(IncomeExpenseEvent(amountCents: -100, description: 'coffee'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.state.entries.last;
    }

    test('an empty string clears it', () async {
      final bloc = app.bloc;
      final entry = await addWithDescription(bloc);

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, description: ' '));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.entries.last.description, isNull);
    });

    test('null keeps it', () async {
      final bloc = app.bloc;
      final entry = await addWithDescription(bloc);

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, amountCents: -200));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.entries.last.description, equals('coffee'));
    });
  });

  group('budget alerts', () {
    final alerts = <(String, int, int)>[];
    const categoryUuid = kDefaultExpenseCategoryUuid;

    setUp(() async {
      alerts.clear();
      // An app whose budget alerts are recorded instead of shown.
      app = await createTestApp(const {}, ({
        required category,
        required spentBefore,
        required spentAfter,
      }) async {
        alerts.add((category!.uuid, spentBefore, spentAfter));
      });
      app.budgets.setBudget(categoryUuid: categoryUuid, limitCents: 10000);
    });

    test('adding an expense reports the change in spend', () async {
      app.bloc
        ..add(IncomeExpenseEvent(amountCents: -3000))
        ..add(IncomeExpenseEvent(amountCents: -2000));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(
        alerts,
        equals([(categoryUuid, 0, 3000), (categoryUuid, 3000, 5000)]),
      );
    });

    test('a backdated expense or an income does not alert', () async {
      final lastMonth = DateTime.now().subtract(const Duration(days: 40));
      app.bloc
        ..add(IncomeExpenseEvent(amountCents: -9000, updatedAt: lastMonth))
        ..add(IncomeExpenseEvent(amountCents: 9000));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, isEmpty);
    });

    test('restoring a backup does not alert', () async {
      final now = DateTime.now();
      app.bloc.add(
        RestoreBackUp(
          list: [
            IncomeExpense(
              uuid: 'restored',
              amountCents: -9500,
              categoryUuid: categoryUuid,
              createdAt: now,
              updatedAt: now,
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(app.bloc.state.entries, hasLength(1));
      expect(alerts, isEmpty);
    });

    // Regression: only adding an entry checked budget thresholds, so pushing
    // a category over its limit by editing or recategorizing never alerted.

    test('raising an amount reports the change in spend', () async {
      final bloc = app.bloc..add(IncomeExpenseEvent(amountCents: -5000));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.state.entries.last;
      expect(entry.categoryUuid, equals(categoryUuid));
      alerts.clear();

      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: entry.uuid,
          amountCents: -9000,
          updatedAt: entry.updatedAt,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, equals([(categoryUuid, 5000, 9000)]));
    });

    test('moving an expense into the category reports it', () async {
      final elsewhere = CounterCategory(
        uuid: 'elsewhere',
        name: 'Elsewhere',
        type: CategoryType.expense,
        createdAt: DateTime(2024),
        updatedAt: DateTime(2024),
      );
      final bloc = app.bloc
        ..add(IncomeExpenseEvent(amountCents: -9000, category: elsewhere));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.state.entries.last;
      alerts.clear();

      bloc.add(
        SelectUpdateCategory(
          uuids: [entry.uuid],
          category: defaultCategoryFor(
            CategoryType.expense,
            const <CounterCategory>[],
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, equals([(categoryUuid, 0, 9000)]));
    });

    test('lowering an amount does not alert', () async {
      final bloc = app.bloc..add(IncomeExpenseEvent(amountCents: -9000));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.state.entries.last;
      alerts.clear();

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, amountCents: -1000));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, isEmpty);
    });
  });

  test('a restored entry without a category gets the fallback', () async {
    final bloc = app.bloc;
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // E.g. a hand-edited backup row whose category isn't on its sheet.
    bloc.add(
      RestoreBackUp(
        list: [
          IncomeExpense(
            uuid: 'orphan',
            amountCents: -400,
            createdAt: DateTime(2024),
            updatedAt: DateTime(2024),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restored = bloc.state.entries.firstWhere((e) => e.uuid == 'orphan');
    expect(restored.categoryUuid, equals(kDefaultExpenseCategoryUuid));
  });

  test('updating an entry that no longer exists is a no-op', () async {
    final bloc = app.bloc;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final before = bloc.state;

    // E.g. an edit dialog left open while the entry was deleted elsewhere.
    // firstWhere used to throw inside the handler.
    bloc
      ..add(UpdateIncomeExpenseEvent(uuid: 'gone', amountCents: -100))
      ..add(
        SelectUpdateCategory(
          uuids: const ['gone'],
          category: defaultCategoryFor(
            CategoryType.expense,
            const <CounterCategory>[],
          ),
        ),
      );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(bloc.state.entries, equals(before.entries));
  });
}
