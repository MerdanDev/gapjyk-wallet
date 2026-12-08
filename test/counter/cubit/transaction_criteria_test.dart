import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/transaction_criteria.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  List<int> shownAmounts() =>
      app.filter.state.entries.map((e) => e.amountCents).toList();

  CounterCategory addCategory(String name, CategoryType type) {
    app.categories.addCategory(name: name, type: type);
    return app.categories.state.lastWhere((c) => c.name == name);
  }

  group('custom date range', () {
    test('covers its first through its last day', () async {
      final day = DateTime(2026, 3, 10);
      void add(int cents, DateTime at) =>
          app.bloc.add(IncomeExpenseEvent(amountCents: cents, updatedAt: at));
      add(-1, DateTime(2026, 3, 9, 23, 59));
      add(-2, day);
      add(-3, DateTime(2026, 3, 12, 23, 59));
      add(-4, DateTime(2026, 3, 13));
      app.filter.changeCustomRange(
        DateTimeRange(start: day, end: DateTime(2026, 3, 12)),
      );
      await settle();

      expect(app.filter.state.dateFilter, DateFilter.custom);
      expect(shownAmounts(), [-3, -2]);
    });

    test('is remembered across launches', () async {
      final range = DateTimeRange(
        start: DateTime(2026, 1, 5),
        end: DateTime(2026, 2, 3),
      );
      app.filter.changeCustomRange(range);
      await settle();

      final restarted = await createTestApp({
        KeyData.dateFilterState: SingletonSharedPreference.loadDateFilter()!,
        KeyData.customDateRange:
            SingletonSharedPreference.loadCustomDateRange()!,
      });
      expect(restarted.filter.state.dateFilter, DateFilter.custom);
      expect(restarted.filter.state.customRange, range);
    });

    test('cannot be picked before a range exists', () async {
      app.filter.changeDateFilter(DateFilter.custom);
      await settle();
      expect(app.filter.state.dateFilter, isNot(DateFilter.custom));
    });
  });

  group('criteria', () {
    test('narrow by kind, category and amount size', () async {
      final food = addCategory('Food', CategoryType.expense);
      final pay = addCategory('Pay', CategoryType.income);
      app.bloc
        ..add(IncomeExpenseEvent(amountCents: -500, category: food))
        ..add(IncomeExpenseEvent(amountCents: -5000, category: food))
        ..add(IncomeExpenseEvent(amountCents: -700))
        ..add(IncomeExpenseEvent(amountCents: 90000, category: pay));
      await settle();

      app.filter.changeCriteria(
        const TransactionCriteria(kind: EntryKind.expense),
      );
      await settle();
      expect(shownAmounts(), unorderedEquals([-500, -5000, -700]));

      app.filter.changeCriteria(
        TransactionCriteria(categoryUuids: {food.uuid, pay.uuid}),
      );
      await settle();
      expect(shownAmounts(), unorderedEquals([-500, -5000, 90000]));

      // An expense's size counts, not its sign; both bounds included.
      app.filter.changeCriteria(
        const TransactionCriteria(minCents: 500, maxCents: 5000),
      );
      await settle();
      expect(shownAmounts(), unorderedEquals([-500, -5000, -700]));
      expect(app.filter.state.isNarrowed, isTrue);
    });

    test('drop a category once it is deleted', () async {
      final food = addCategory('Food', CategoryType.expense);
      app.filter
          .changeCriteria(TransactionCriteria(categoryUuids: {food.uuid}));
      await settle();
      expect(app.filter.state.criteria.categoryUuids, {food.uuid});

      app.categories.deleteCategory(uuid: food.uuid);
      await settle();
      expect(app.filter.state.criteria.isEmpty, isTrue);
    });

    test('are not remembered across launches', () async {
      app.filter.changeCriteria(
        const TransactionCriteria(kind: EntryKind.income),
      );
      final restarted = await createTestApp();
      expect(restarted.filter.state.criteria, TransactionCriteria.none);
    });
  });

  group('saved filters', () {
    test('save the period and criteria, and apply them again', () async {
      final range = DateTimeRange(
        start: DateTime(2026, 4, 2),
        end: DateTime(2026, 4, 30),
      );
      app.filter
        ..changeCustomRange(range)
        ..changeCriteria(const TransactionCriteria(minCents: 1000));
      await app.savedFilters.save('Big in April', app.filter.state);

      app.filter
        ..changeDateFilter(DateFilter.all)
        ..changeCriteria(TransactionCriteria.none);
      app.filter.applySaved(app.savedFilters.state.single);
      await settle();

      expect(app.filter.state.dateFilter, DateFilter.custom);
      expect(app.filter.state.customRange, range);
      expect(
        app.filter.state.criteria,
        const TransactionCriteria(minCents: 1000),
      );
    });

    test('saving under a used name updates that filter', () async {
      await app.savedFilters.save('Mine', app.filter.state);
      final id = app.savedFilters.state.single.id;
      app.filter.changeDateFilter(DateFilter.year);
      await app.savedFilters.save(' Mine ', app.filter.state);

      final saved = app.savedFilters.state.single;
      expect(saved.id, id);
      expect(saved.dateFilter, DateFilter.year);
    });

    test('persist, and can be deleted', () async {
      final food = addCategory('Food', CategoryType.expense);
      app.filter.changeCriteria(
        TransactionCriteria(
          kind: EntryKind.expense,
          categoryUuids: {food.uuid},
        ),
      );
      await app.savedFilters.save('Food', app.filter.state);
      await app.savedFilters.save('Everything', app.filter.state);

      final restarted = await createTestApp({
        KeyData.savedFilters: SingletonSharedPreference.loadSavedFilters()!,
      });
      expect(restarted.savedFilters.state, app.savedFilters.state);

      await restarted.savedFilters
          .delete(restarted.savedFilters.state.first.id);
      expect(
        restarted.savedFilters.state.map((f) => f.name),
        ['Everything'],
      );
    });

    test('an unreadable store reads as none', () async {
      final restarted = await createTestApp({KeyData.savedFilters: '{oops'});
      expect(restarted.savedFilters.state, isEmpty);
    });
  });
}
