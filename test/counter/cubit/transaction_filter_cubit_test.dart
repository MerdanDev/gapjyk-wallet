import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/income_expense.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  // In the app, the localization delegates load intl's date data; a plain
  // unit test has to do it for the spelled-out date the search matches.
  // File-wide: every group here searches, and the files run in random order.
  setUpAll(() => initializeDateFormatting('en'));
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

  group('the faster filter matches the original', () {
    // The checks the filter made per entry before it compared against
    // period bounds.
    bool inPeriod(DateFilter f, DateTime now, DateTime at, int firstWeekday) =>
        switch (f) {
          DateFilter.all => true,
          // Without a range (as here) custom narrows nothing; its bounds
          // are tested on their own below.
          DateFilter.custom => true,
          DateFilter.year => at.year == now.year,
          DateFilter.month => isSameMonth(now, at),
          DateFilter.week => isSameWeek(now, at, firstWeekday: firstWeekday),
          DateFilter.day => isSameDay(now, at),
        };

    test('period bounds agree with the calendar checks all year', () {
      // Every day of a year (daylight-saving changes included, wherever
      // this runs), near both ends of the day, against times around it.
      for (var day = 0; day < 366; day++) {
        for (final hour in [0, 23]) {
          final now = DateTime(2026, 1, 1 + day, hour, 30);
          for (final firstWeekday in [DateTime.monday, DateTime.sunday]) {
            for (final f in DateFilter.values) {
              final period = f.periodAround(now, firstWeekday: firstWeekday);
              for (var h = -9 * 24; h <= 9 * 24; h += 5) {
                final at = DateTime(now.year, now.month, now.day, hour + h);
                final inBounds = period == null ||
                    (!at.isBefore(period.$1) && at.isBefore(period.$2));
                expect(
                  inBounds,
                  inPeriod(f, now, at, firstWeekday),
                  reason: '$f now=$now at=$at first=$firstWeekday',
                );
              }
            }
          }
        }
      }
    });

    test('same entries in the same order, ties included', () async {
      final rnd = Random(3);
      final now = DateTime.now();
      final shared = now.subtract(const Duration(hours: 1));
      app.bloc.add(
        RestoreBackUp(
          replace: true,
          list: [
            for (var i = 0; i < 400; i++)
              IncomeExpense(
                uuid: 'e$i',
                amountCents: rnd.nextInt(2000) - 1000,
                description: i.isEven ? 'coffee' : 'rent',
                createdAt: now,
                // Some share a time exactly: entry order must break the tie.
                updatedAt: i % 7 == 0
                    ? shared
                    : now.subtract(
                        Duration(minutes: rnd.nextInt(60 * 24 * 500)),
                      ),
              ),
          ],
        ),
      );
      await settle();
      final entries = app.bloc.state.entries;
      final firstWeekday = app.weekStart.firstWeekday;

      // Custom needs a range; it has its own tests.
      for (final f in DateFilter.values.where((f) => f != DateFilter.custom)) {
        for (final query in ['', 'coffee']) {
          app.filter
            ..changeDateFilter(f)
            ..changeSearchQuery(query);
          // The original: newest-entered first, sorted by time, ties broken
          // by that order.
          final ordered = entries.reversed.toList();
          final rank = {for (var i = 0; i < ordered.length; i++) ordered[i]: i};
          final expected = ordered
              .where(
                (e) =>
                    inPeriod(f, DateTime.now(), e.occurredAt, firstWeekday) &&
                    (query.isEmpty || e.description == query),
              )
              .toList()
            ..sort((a, b) {
              final byTime = b.occurredAt.compareTo(a.occurredAt);
              return byTime != 0 ? byTime : rank[a]!.compareTo(rank[b]!);
            });
          expect(
            app.filter.state.entries.map((e) => e.uuid),
            equals(expected.map((e) => e.uuid)),
            reason: '$f "$query"',
          );
        }
      }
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
