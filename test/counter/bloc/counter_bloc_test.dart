import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';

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
      expect(updated.category?.uuid, equals('recategorized'));
      expect(updated.updatedAt, equals(picked));
    });

    test('a backdated expense does not count toward this month', () async {
      final bloc = CounterBloc();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final lastMonth = DateTime.now().subtract(const Duration(days: 40));
      bloc.add(IncomeExpenseEvent(amount: -10, updatedAt: lastMonth));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final categoryUuid = bloc.data.last.category!.uuid;
      expect(BudgetCubit.spentThisMonth(categoryUuid), equals(0));

      bloc.add(IncomeExpenseEvent(amount: -3));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(BudgetCubit.spentThisMonth(categoryUuid), equals(3));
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
