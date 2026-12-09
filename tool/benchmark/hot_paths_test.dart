// Times the work that runs on the UI thread as the data grows. Not part of
// the test suite (CI timings vary too much to assert on); run it by hand
// after changing the list, search, charts or saving:
//
//   flutter test tool/benchmark/hot_paths_test.dart
//
// Debug-mode timings on a laptop; a mid-range phone in a release build is
// in the same range. A frame is 16 ms. Results when this was written
// (2026-12), at 2k / 10k / 50k entries, in ms:
//   edit           1.7 / 4.2 / 12.0     search keystroke  0.7 / 3.2 / 12.4
//   date filter    0.1 / 0.6 /  3.1     charts tab        0.3 / 0.8 /  4.6
//   save (1 edit)  0.1 / 0.5 /  2.9     budget totals     0.2 / 0.8 /  4.1
// Before the hot-path work, 10k entries took 16 ms per edit, 18 ms per
// keystroke, 15 ms per filter switch and 12 ms for the charts tab; 50k took
// 80 / 80 / 92 / 349 ms.
// ignore_for_file: avoid_print

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/presentation/charts_page.dart';

import '../../test/helpers/helpers.dart';

/// Average milliseconds per run of [body], after one warm-up run.
double _time(void Function() body, {int runs = 5}) {
  body();
  final watch = Stopwatch()..start();
  for (var i = 0; i < runs; i++) {
    body();
  }
  return watch.elapsedMicroseconds / runs / 1000;
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  for (final n in [2000, 10000, 50000]) {
    test('$n entries', () async {
      final app = await createTestApp();
      final categories = app.categories.state;
      final rnd = Random(1);
      final now = DateTime.now();
      // About one entry every 2.6 hours, ending now.
      final entries = [
        for (var i = 0; i < n; i++)
          IncomeExpense(
            uuid: 'e$i',
            amountCents:
                rnd.nextBool() ? -rnd.nextInt(50000) : rnd.nextInt(90000),
            description: 'note $i coffee',
            categoryUuid: categories[rnd.nextInt(categories.length)].uuid,
            createdAt: now.subtract(Duration(minutes: (n - i) * 157)),
            updatedAt: now.subtract(Duration(minutes: (n - i) * 157)),
          ),
      ];
      app.bloc.add(RestoreBackUp(list: entries, replace: true));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(app.bloc.state.entries, hasLength(n));

      final results = <String, double>{};

      // An edit, through the bloc, the alerts, the save and the list filter.
      Future<void> edit(int cents) {
        final shown = app.filter.stream.first;
        app.bloc.add(
          UpdateIncomeExpenseEvent(uuid: entries.last.uuid, amountCents: cents),
        );
        return shown;
      }

      await edit(-1000); // Warm-up.
      var edits = 0;
      final watch = Stopwatch()..start();
      for (; edits < 5; edits++) {
        await edit(-edits - 1);
      }
      results['edit'] = watch.elapsedMicroseconds / edits / 1000;

      var keystroke = 0;
      results['search keystroke'] = _time(
        () => app.filter.changeSearchQuery('coffee ${keystroke++ % 10}'),
      );
      app.filter.changeSearchQuery('');
      var flip = 0;
      results['date filter'] = _time(
        () => app.filter.changeDateFilter(
          (flip++).isEven ? DateFilter.month : DateFilter.all,
        ),
      );
      results['charts tab'] =
          _time(() => chartPages(app.bloc.state.entries, now));
      final list = [...app.bloc.state.entries];
      var amount = 0;
      results['save (1 edit)'] = _time(() {
        list.last = list.last.copyWith(amountCents: -(amount++ % 900) - 1);
        app.repository.setIncomeExpenseList(list);
      });
      results['budget totals'] = _time(() {
        for (final c in categories) {
          spentThisMonth(app.bloc.state.entries, {c.uuid});
        }
      });

      print(
        '$n entries: ${results.entries.map(
              (r) => '${r.key} ${r.value.toStringAsFixed(1)}',
            ).join(', ')} ms',
      );
    });
  }
}
