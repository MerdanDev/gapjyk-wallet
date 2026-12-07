import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/presentation/charts_page.dart';

/// The original algorithm, which rescanned every entry for every month: the
/// reference [chartPages] must match.
List<ChartPageDate<IncomeExpense>> _reference(
  List<IncomeExpense> entries,
  DateTime now,
) {
  final data = [...entries]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  if (data.isEmpty) return [];
  final date = data.first.occurredAt;
  final itemCount =
      (now.year * 12 + now.month) - (date.year * 12 + date.month) + 1;
  final pages = <ChartPageDate<IncomeExpense>>[];
  for (var i = 0; i < itemCount; i++) {
    final monthCount = (date.year * 12 + date.month) + i;
    final pageDate = DateTime(monthCount ~/ 12, monthCount % 12);
    final pageData =
        data.where((e) => isSameMonth(pageDate, e.occurredAt)).toList();
    final before = data
        .where((e) => pageDate.compareTo(e.occurredAt) == 1)
        .map((e) => e.amountCents);
    pages.insert(
      0,
      ChartPageDate(
        startingAmount:
            before.isNotEmpty ? before.reduce((a, b) => a + b) : null,
        data: pageData,
        date: pageDate,
      ),
    );
  }
  return pages;
}

void main() {
  IncomeExpense entry(int i, DateTime at, int cents) => IncomeExpense(
        uuid: 'e$i',
        amountCents: cents,
        createdAt: at,
        updatedAt: at,
      );

  void expectSame(List<IncomeExpense> entries, DateTime now) {
    final actual = chartPages(entries, now);
    final expected = _reference(entries, now);
    expect(actual.map((p) => p.date), equals(expected.map((p) => p.date)));
    expect(
      actual.map((p) => p.startingAmount),
      equals(expected.map((p) => p.startingAmount)),
    );
    for (var i = 0; i < expected.length; i++) {
      expect(
        actual[i].data.map((e) => e.uuid).toSet(),
        equals(expected[i].data.map((e) => e.uuid).toSet()),
        reason: '${expected[i].date}',
      );
    }
  }

  test('matches the original month-by-month scan on random data', () {
    final rnd = Random(7);
    final now = DateTime(2026, 12, 7, 15);
    for (var run = 0; run < 20; run++) {
      final entries = [
        for (var i = 0; i < 300; i++)
          entry(
            i,
            now.subtract(Duration(minutes: rnd.nextInt(60 * 24 * 900))),
            rnd.nextInt(20000) - 10000,
          ),
      ];
      expectSame(entries, now);
    }
  });

  test('month edges, December, zero amounts and future entries', () {
    final now = DateTime(2026, 3, 15);
    expectSame(
      [
        entry(1, DateTime(2025, 12), 0),
        entry(2, DateTime(2025, 12, 31, 23, 59, 59, 999, 999), -100),
        entry(3, DateTime(2026), 250),
        entry(4, DateTime(2026, 2, 28, 23, 59), -5),
        entry(5, DateTime(2026, 3), 1),
        // Next month: no page of its own, and not in March's.
        entry(6, DateTime(2026, 4, 2), 999),
      ],
      now,
    );
    expect(chartPages(const [], now), isEmpty);
  });
}
