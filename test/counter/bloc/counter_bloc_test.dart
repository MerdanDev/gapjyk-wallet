import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';

import '../../helpers/helpers.dart';

void main() {
  // CounterBloc is a singleton that reads from SingletonSharedPreference when
  // its InitEvent is processed. resetAppState clears the store and re-runs
  // InitEvent, which must happen per-test: CI merges every file into one
  // isolate and randomizes ordering, so sibling and cross-file tests would
  // otherwise leave their entries in the shared instance.
  setUp(resetAppState);

  group('CounterBloc', () {
    test('settles into a non-loading state over an empty store', () async {
      final bloc = CounterBloc();

      // The initial `loading: true` state is deliberately not asserted here.
      // It exists only between the constructor adding InitEvent and that event
      // being processed, and a singleton is constructed once per process — so
      // after any other test has touched it, that window is unobservable.
      expect(bloc.state.loading, isFalse);
      expect(bloc.state.data, isEmpty);
      expect(bloc.state.dateFilter, equals(DateFilter.all));
    });

    test('adding an IncomeExpenseEvent stores the entry', () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final countBefore = bloc.data.length;
      bloc.add(IncomeExpenseEvent(amount: 0.1));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.data.length, equals(countBefore + 1));
      expect(bloc.data.last.amount, equals(0.1));
      expect(bloc.state.loading, isFalse);
    });

    test('changing the date filter is reflected in the state', () async {
      final bloc = CounterBloc()..add(ChangeDateFilter(DateFilter.month));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.dateFilter, equals(DateFilter.month));
    });

    test('IncomeExpenseEvent honors a user-picked updatedAt', () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final picked = DateTime(2020, 3, 4, 9, 30);
      bloc.add(IncomeExpenseEvent(amount: 1, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final entry = bloc.data.last;
      expect(entry.updatedAt, equals(picked));
      // createdAt is stamped now, not the picked time.
      expect(entry.createdAt.isAfter(picked), isTrue);
    });

    test('UpdateIncomeExpenseEvent sets updatedAt and leaves createdAt',
        () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc.add(IncomeExpenseEvent(amount: 2));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final created = bloc.data.last;

      final picked = DateTime(2019, 1, 2, 8);
      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: created.uuid,
          amount: 2,
          updatedAt: picked,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final updated = bloc.data.firstWhere((e) => e.uuid == created.uuid);
      expect(updated.updatedAt, equals(picked));
      expect(updated.createdAt, equals(created.createdAt));
    });
    test('date filters key off the picked time, not the entry time', () async {
      final bloc = CounterBloc()..add(ChangeDateFilter(DateFilter.day));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      bloc
        ..add(IncomeExpenseEvent(amount: -1, updatedAt: yesterday))
        ..add(IncomeExpenseEvent(amount: -2));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Both were entered today, but only the one dated today is "today".
      expect(bloc.state.data.map((e) => e.amount), equals([-2]));

      bloc.add(ChangeDateFilter(DateFilter.all));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.data, hasLength(2));
    });

    test('the list is ordered newest first by picked time', () async {
      final bloc = CounterBloc()..add(ChangeDateFilter(DateFilter.all));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      bloc
        ..add(IncomeExpenseEvent(amount: 1, updatedAt: DateTime(2020)))
        ..add(IncomeExpenseEvent(amount: 2, updatedAt: DateTime(2019)))
        ..add(IncomeExpenseEvent(amount: 3));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.state.data.map((e) => e.amount), equals([3, 1, 2]));
    });

    test('SelectUpdateCategory keeps the picked time', () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final picked = DateTime(2021, 6, 7, 8, 9);
      bloc.add(IncomeExpenseEvent(amount: -4, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.data.last;

      final category = CounterCategory(
        uuid: 'recategorized',
        name: 'Other',
        type: CategoryType.expense,
        createdAt: DateTime(2021),
        updatedAt: DateTime(2021),
      );
      bloc.add(SelectUpdateCategory(uuids: [entry.uuid], category: category));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final updated = bloc.data.firstWhere((e) => e.uuid == entry.uuid);
      expect(updated.categoryUuid, equals('recategorized'));
      expect(updated.updatedAt, equals(picked));
    });

    test('a backdated expense does not count toward this month', () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final lastMonth = DateTime.now().subtract(const Duration(days: 40));
      bloc.add(IncomeExpenseEvent(amount: -10, updatedAt: lastMonth));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final categoryUuid = bloc.data.last.categoryUuid!;
      expect(BudgetCubit.spentThisMonth(categoryUuid), equals(0));

      bloc.add(IncomeExpenseEvent(amount: -3));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(BudgetCubit.spentThisMonth(categoryUuid), equals(3));
    });
  });

  // Regression: entries compared equal on uuid + updatedAt alone, so an edit
  // that kept the time produced a state equal to the previous one and Bloc
  // dropped it. The master list changed but the UI never saw it. These assert
  // on bloc.state (what widgets render), not bloc.data.
  group('edits that keep the picked time still reach the UI', () {
    final picked = DateTime(2022, 5, 6, 7, 8);

    Future<IncomeExpense> addEntry(CounterBloc bloc) async {
      bloc
        ..add(ChangeDateFilter(DateFilter.all))
        ..add(IncomeExpenseEvent(amount: -10, updatedAt: picked));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.data.last;
    }

    IncomeExpense inState(CounterBloc bloc, String uuid) =>
        bloc.state.data.firstWhere((e) => e.uuid == uuid);

    test('changing the amount', () async {
      final bloc = CounterBloc();
      final entry = await addEntry(bloc);

      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: entry.uuid,
          amount: -99,
          updatedAt: picked,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(inState(bloc, entry.uuid).amount, equals(-99));
    });

    test('changing the description', () async {
      final bloc = CounterBloc();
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
      final bloc = CounterBloc();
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
      bloc.add(IncomeExpenseEvent(amount: -1, description: 'coffee'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.data.last;
    }

    test('an empty string clears it', () async {
      final bloc = CounterBloc();
      final entry = await addWithDescription(bloc);

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, description: ' '));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.data.last.description, isNull);
    });

    test('null keeps it', () async {
      final bloc = CounterBloc();
      final entry = await addWithDescription(bloc);

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, amount: -2));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bloc.data.last.description, equals('coffee'));
    });
  });

  // Regression: only adding an entry checked budget thresholds, so pushing a
  // category over its limit by editing or recategorizing never alerted.
  group('budget alerts on edits', () {
    final alerts = <(String, double, double)>[];
    const categoryUuid = kDefaultExpenseCategoryUuid;

    setUp(() {
      alerts.clear();
      CounterBloc.budgetNotifier = ({
        required category,
        required spentBefore,
        required spentAfter,
      }) async {
        alerts.add((category.uuid, spentBefore, spentAfter));
      };
      BudgetCubit.instance.setBudget(categoryUuid: categoryUuid, limit: 100);
    });

    tearDown(() {
      CounterBloc.budgetNotifier = maybeNotifyBudgetThreshold;
      BudgetCubit.instance.removeBudget(categoryUuid);
    });

    test('raising an amount reports the change in spend', () async {
      final bloc = CounterBloc()..add(IncomeExpenseEvent(amount: -50));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.data.last;
      expect(entry.categoryUuid, equals(categoryUuid));
      alerts.clear();

      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: entry.uuid,
          amount: -90,
          updatedAt: entry.updatedAt,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, equals([(categoryUuid, 50.0, 90.0)]));
    });

    test('moving an expense into the category reports it', () async {
      final elsewhere = CounterCategory(
        uuid: 'elsewhere',
        name: 'Elsewhere',
        type: CategoryType.expense,
        createdAt: DateTime(2024),
        updatedAt: DateTime(2024),
      );
      final bloc = CounterBloc()
        ..add(IncomeExpenseEvent(amount: -90, category: elsewhere));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.data.last;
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

      expect(alerts, equals([(categoryUuid, 0.0, 90.0)]));
    });

    test('lowering an amount does not alert', () async {
      final bloc = CounterBloc()..add(IncomeExpenseEvent(amount: -90));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final entry = bloc.data.last;
      alerts.clear();

      bloc.add(UpdateIncomeExpenseEvent(uuid: entry.uuid, amount: -10));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(alerts, isEmpty);
    });
  });

  test('a restored entry without a category gets the fallback', () async {
    final bloc = CounterBloc();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // E.g. a hand-edited backup row whose category isn't on its sheet.
    bloc.add(
      RestoreBackUp(
        list: [
          IncomeExpense(
            uuid: 'orphan',
            amount: -4,
            createdAt: DateTime(2024),
            updatedAt: DateTime(2024),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restored = bloc.data.firstWhere((e) => e.uuid == 'orphan');
    expect(restored.categoryUuid, equals(kDefaultExpenseCategoryUuid));
  });

  group('search', () {
    Future<CounterBloc> seeded() async {
      final bloc = CounterBloc()
        ..add(ChangeDateFilter(DateFilter.all))
        ..add(
          IncomeExpenseEvent(
            amount: -12.5,
            description: 'Morning coffee',
            updatedAt: DateTime(2026, 7, 3),
          ),
        )
        ..add(
          IncomeExpenseEvent(
            amount: 300,
            description: 'Salary',
            updatedAt: DateTime(2026, 8, 2),
          ),
        );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc;
    }

    Future<List<String?>> search(CounterBloc bloc, String query) async {
      bloc.add(ChangeSearchQuery(query));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.state.data.map((e) => e.description).toList();
    }

    // In the app, the localization delegates load intl's date data; a plain
    // unit test has to do it for the spelled-out date the search matches.
    setUpAll(() => initializeDateFormatting('en'));

    // The query lives on the shared bloc singleton, so clear it — and wait
    // for that to land — before the next test.
    tearDown(() async {
      CounterBloc().add(ChangeSearchQuery(''));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    test('matches description, amount and date', () async {
      final bloc = await seeded();

      expect(await search(bloc, 'COFFEE'), ['Morning coffee']);
      expect(await search(bloc, '12.50'), ['Morning coffee']);
      expect(await search(bloc, '2026-08'), ['Salary']);
      expect(await search(bloc, 'July'), ['Morning coffee']);
    });

    test('an empty query matches everything', () async {
      final bloc = await seeded();
      expect(await search(bloc, '  '), hasLength(2));
    });

    test('a renamed category is found by its new name at once', () async {
      final bloc = await seeded();
      final categories = CounterCategoryCubit.instance;
      final before = categories.state;
      // The category singleton outlives this test; put it back.
      addTearDown(() => categories.replaceAll(before));
      expect(await search(bloc, 'Groceries2'), isEmpty);

      // Entries only hold the uuid, so the rename changes no entry; the
      // filtered list must still be rebuilt with the active query.
      categories.updateCategory(
        uuid: kDefaultExpenseCategoryUuid,
        name: 'Groceries2',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(
        bloc.state.data.map((e) => e.description),
        equals(['Morning coffee']),
      );
    });
  });

  test('updating an entry that no longer exists is a no-op', () async {
    final bloc = CounterBloc();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final before = bloc.state;

    // E.g. an edit dialog left open while the entry was deleted elsewhere.
    // firstWhere used to throw inside the handler.
    bloc
      ..add(UpdateIncomeExpenseEvent(uuid: 'gone', amount: -1))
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

    expect(bloc.state.data, equals(before.data));
  });

  group('DateFilter.fromString', () {
    test('round-trips every value by name', () {
      for (final filter in DateFilter.values) {
        expect(DateFilter.fromString(filter.name), equals(filter));
      }
    });

    test('falls back to all for unknown or missing values', () {
      expect(DateFilter.fromString(null), equals(DateFilter.all));
      expect(DateFilter.fromString('bogus'), equals(DateFilter.all));
    });
  });
}
