import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/home/domain/category_breakdown.dart';
import 'package:wallet/home/domain/month_trend.dart';
import 'package:wallet/home/presentation/charts_page.dart';
import 'package:wallet/l10n/l10n.dart';

/// The bars' colours: a green and a red-orange that stay apart for the colour
/// blind, on light and on dark, which the app's usual green and red do not.
const Color _incomeColor = Color(0xFF1B9E77);
const Color _expenseColor = Color(0xFFD95F02);

/// Income and expense over the last months, and how the shown month compares
/// with the one before it.
class TrendsView extends StatelessWidget {
  const TrendsView({required this.months, super.key});

  /// The shown month and those before it, newest first, as `chartPages` gives
  /// them. Only the first [_shown] are used.
  final List<ChartPageDate<IncomeExpense>> months;

  static const int _shown = 6;

  /// How many of the changed categories are listed.
  static const int _listed = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cls = Theme.of(context).colorScheme;
    final heading = Theme.of(context).textTheme.titleSmall;
    // Watched: a rename changes no entry.
    final categories = context.watch<CounterCategoryCubit>();
    final comparison = months.length < 2
        ? null
        : compareMonths(
            month: months.first.date,
            entries: months.first.data,
            before: months[1].data,
            now: DateTime.now(),
            resolve: categories.resolve,
          );
    final changes = comparison?.categories.take(_listed) ?? const [];

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        SizedBox(
          height: 240,
          child: _MonthsChart(months: months.take(_shown).toList()),
        ),
        const SizedBox(height: 12),
        if (comparison == null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              l10n.trendsNothingBefore,
              textAlign: TextAlign.center,
              style: TextStyle(color: cls.onSurfaceVariant),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(_comparedWith(l10n, comparison), style: heading),
          ),
          _ChangeRow(
            title: l10n.expense,
            change: comparison.expense,
            upIsGood: false,
          ),
          _ChangeRow(
            title: l10n.income,
            change: comparison.income,
            upIsGood: true,
          ),
          if (changes.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Text(l10n.trendsBiggestChanges, style: heading),
            ),
            for (final (category, change) in changes)
              _ChangeRow(
                title: category.displayName(l10n),
                change: change,
                upIsGood: false,
              ),
          ],
        ],
      ],
    );
  }

  String _comparedWith(AppLocalizations l10n, MonthComparison comparison) {
    final before = DateFormat.yMMMM(l10n.localeName).format(months[1].date);
    return comparison.sameDays
        ? l10n.trendsVsSameDays(before)
        : l10n.trendsVsMonth(before);
  }
}

/// One amount then and now, with its change in percent.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({
    required this.title,
    required this.change,
    required this.upIsGood,
  });

  final String title;
  final MonthChange change;
  final bool upIsGood;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cls = Theme.of(context).colorScheme;
    final amountText = context.watchAmountText();
    final difference = change.difference;
    final percent = change.percent;
    final (icon, color) = difference == 0
        ? (Icons.remove, cls.onSurfaceVariant)
        : (
            difference > 0 ? Icons.arrow_upward : Icons.arrow_downward,
            (difference > 0) == upIsGood ? _incomeColor : cls.error,
          );
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      title: Text(title),
      subtitle:
          Text('${amountText(change.before)} → ${amountText(change.now)}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 4),
          Text(
            difference == 0
                ? l10n.trendsUnchanged
                : percent == null
                    ? l10n.trendsNew
                    : '${percent > 0 ? '+' : ''}$percent%',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}

typedef _Month = ({String name, int income, int expense});

class _MonthsChart extends StatelessWidget {
  const _MonthsChart({required this.months});

  /// Newest first.
  final List<ChartPageDate<IncomeExpense>> months;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cls = Theme.of(context).colorScheme;
    final hidden = context.watch<HideAmountsCubit>().state;
    final amountText = context.watchAmountText();
    final monthName = DateFormat.MMM(l10n.localeName);
    final data = <_Month>[
      for (final month in months.reversed)
        () {
          final totals = totalsIn(month.data, null);
          return (
            name: monthName.format(month.date),
            income: totals.income,
            expense: totals.expense,
          );
        }(),
    ];

    ColumnSeries<_Month, String> bars(
      String name,
      Color color,
      int Function(_Month) cents,
    ) =>
        ColumnSeries(
          dataSource: data,
          name: name,
          color: color,
          width: 0.6,
          spacing: 0.08,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          xValueMapper: (month, _) => month.name,
          yValueMapper: (month, _) => centsToUnits(cents(month)),
        );

    return SfCartesianChart(
      plotAreaBorderWidth: 0,
      legend: const Legend(isVisible: true, position: LegendPosition.top),
      primaryXAxis: const CategoryAxis(
        majorGridLines: MajorGridLines(width: 0),
        majorTickLines: MajorTickLines(size: 0),
      ),
      // The shape stays; its scale is an amount.
      primaryYAxis: NumericAxis(
        isVisible: !hidden,
        numberFormat: NumberFormat.compact(
          locale: NumberFormat.localeExists(l10n.localeName)
              ? l10n.localeName
              : 'en',
        ),
        axisLine: const AxisLine(width: 0),
        majorTickLines: const MajorTickLines(size: 0),
        majorGridLines: MajorGridLines(color: cls.outlineVariant),
      ),
      tooltipBehavior: TooltipBehavior(
        enable: true,
        builder: (month, _, __, point, series) {
          final shown = month as _Month;
          return Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              '${shown.name}\n'
              '${l10n.income}: ${amountText(shown.income)}\n'
              '${l10n.expense}: ${amountText(shown.expense)}',
              style: TextStyle(color: cls.onInverseSurface),
            ),
          );
        },
        color: cls.inverseSurface,
      ),
      series: [
        bars(l10n.income, _incomeColor, (month) => month.income),
        bars(l10n.expense, _expenseColor, (month) => month.expense),
      ],
    );
  }
}
