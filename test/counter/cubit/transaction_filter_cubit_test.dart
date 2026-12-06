import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/default_categories.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  List<int> shownAmounts() =>
      app.filter.state.entries.map((e) => e.amountCents).toList();

  test('the date filter is remembered across launches', () async {
    app.filter.changeDateFilter(DateFilter.month);
    await settle();
    expect(app.filter.state.dateFilter, equals(DateFilter.month));
    expect(
      SingletonSharedPreference.loadDateFilter(),
      equals(DateFilter.month.name),
    );

    final restarted = await createTestApp({
      KeyData.dateFilterState: DateFilter.week.name,
    });
    expect(restarted.filter.state.dateFilter, equals(DateFilter.week));
  });

  test('follows the entries as they change', () async {
    app.bloc.add(IncomeExpenseEvent(amountCents: -400));
    await settle();
    expect(shownAmounts(), equals([-400]));

    app.bloc.add(RemoveEvent(app.bloc.state.entries.single.uuid));
    await settle();
    expect(app.filter.state.entries, isEmpty);
  });

  test('date filters key off the picked time, not the entry time', () async {
    app.filter.changeDateFilter(DateFilter.day);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    app.bloc
      ..add(IncomeExpenseEvent(amountCents: -100, updatedAt: yesterday))
      ..add(IncomeExpenseEvent(amountCents: -200));
    await settle();

    // Both were entered today, but only the one dated today is "today".
    expect(shownAmounts(), equals([-200]));

    app.filter.changeDateFilter(DateFilter.all);
    expect(shownAmounts(), hasLength(2));
  });

  test('the list is ordered newest first by picked time', () async {
    app.bloc
      ..add(IncomeExpenseEvent(amountCents: 100, updatedAt: DateTime(2020)))
      ..add(IncomeExpenseEvent(amountCents: 200, updatedAt: DateTime(2019)))
      ..add(IncomeExpenseEvent(amountCents: 300));
    await settle();

    expect(shownAmounts(), equals([300, 100, 200]));
    // The bloc keeps entry order; only the shown list is sorted.
    expect(
      app.bloc.state.entries.map((e) => e.amountCents),
      equals([100, 200, 300]),
    );
  });

  group('search', () {
    setUp(() async {
      app.bloc
        ..add(
          IncomeExpenseEvent(
            amountCents: -1250,
            description: 'Morning coffee',
            updatedAt: DateTime(2026, 7, 3),
          ),
        )
        ..add(
          IncomeExpenseEvent(
            amountCents: 30000,
            description: 'Salary',
            updatedAt: DateTime(2026, 8, 2),
          ),
        );
      await settle();
    });

    List<String?> search(String query) {
      app.filter.changeSearchQuery(query);
      return app.filter.state.entries.map((e) => e.description).toList();
    }

    // In the app, the localization delegates load intl's date data; a plain
    // unit test has to do it for the spelled-out date the search matches.
    setUpAll(() => initializeDateFormatting('en'));

    test('matches description, amount and date', () {
      expect(search('COFFEE'), ['Morning coffee']);
      expect(search('12.50'), ['Morning coffee']);
      expect(search('2026-08'), ['Salary']);
      expect(search('July'), ['Morning coffee']);
    });

    test('an empty query matches everything', () {
      expect(search('  '), hasLength(2));
    });

    test('a renamed category is found by its new name at once', () async {
      expect(search('Groceries2'), isEmpty);

      // Entries only hold the uuid, so the rename changes no entry and the
      // bloc emits nothing; the cubit must re-run the query on its own.
      app.categories.updateCategory(
        uuid: kDefaultExpenseCategoryUuid,
        name: 'Groceries2',
      );
      await settle();

      expect(
        app.filter.state.entries.map((e) => e.description),
        equals(['Morning coffee']),
      );
    });

    test('a language change re-runs the query on spelled-out dates', () async {
      await initializeDateFormatting('ru');
      expect(search('July'), ['Morning coffee']);

      await app.localization.changeLocale('ru');
      await settle();

      // The date is now spelled "3 июля 2026 г.", so "July" no longer matches.
      expect(app.filter.state.entries, isEmpty);
    });

    test('a new entry that matches the query shows up', () async {
      search('coffee');
      app.bloc.add(
        IncomeExpenseEvent(amountCents: -300, description: 'Coffee beans'),
      );
      await settle();

      expect(
        app.filter.state.entries.map((e) => e.description),
        unorderedEquals(['Morning coffee', 'Coffee beans']),
      );
    });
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
