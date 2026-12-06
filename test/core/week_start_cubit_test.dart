import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';

import '../helpers/helpers.dart';

void main() {
  setUp(() async {
    await resetAppState();
    final original = WeekStartCubit.deviceLocale;
    addTearDown(() async {
      WeekStartCubit.deviceLocale = original;
      await WeekStartCubit.instance.change(WeekStart.device);
    });
  });

  test('the locale decides the default first day', () {
    expect(localeFirstWeekday(const Locale('en', 'US')), DateTime.sunday);
    expect(localeFirstWeekday(const Locale('en', 'GB')), DateTime.monday);
    expect(localeFirstWeekday(const Locale('ru', 'RU')), DateTime.monday);
    expect(localeFirstWeekday(const Locale('ar', 'EG')), DateTime.saturday);
    // intl has no Turkmen data: Monday, as is customary there.
    expect(localeFirstWeekday(const Locale('tk', 'TM')), DateTime.monday);
  });

  test('"device" follows the device region; a choice overrides it', () async {
    final cubit = WeekStartCubit.instance;
    WeekStartCubit.deviceLocale = () => const Locale('en', 'US');
    expect(cubit.firstWeekday, DateTime.sunday);

    await cubit.change(WeekStart.monday);
    expect(cubit.firstWeekday, DateTime.monday);
    expect(SingletonSharedPreference.loadWeekStart(), 'monday');
  });

  test('the week filter uses the chosen first day', () async {
    final now = DateTime.now();
    // A day inside exactly one of the Sunday- and Monday-started weeks.
    final isSunday = now.weekday == DateTime.sunday;
    final probe = isSunday
        ? DateTime(now.year, now.month, now.day - 1, 12)
        : DateTime(now.year, now.month, now.day - now.weekday, 12);
    final bloc = CounterBloc()
      ..add(IncomeExpenseEvent(amount: -1, updatedAt: probe))
      ..add(ChangeDateFilter(DateFilter.week));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    Future<bool> shown(WeekStart start) async {
      await WeekStartCubit.instance.change(start);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.state.data.any((e) => e.occurredAt == probe);
    }

    // Regression: the week always started on Monday.
    expect(await shown(WeekStart.sunday), !isSunday);
    expect(await shown(WeekStart.monday), isSunday);
  });
}
