import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/budget_editor.dart';
import 'package:wallet/home/application/category_chart_cubit.dart';
import 'package:wallet/home/domain/category_breakdown.dart';
import 'package:wallet/home/presentation/category_chart_painter.dart';
import 'package:wallet/home/presentation/charts_page.dart';
import 'package:wallet/l10n/l10n.dart';

/// [shares] as the charts draw them: named in the user's language, in the
/// colours the budget rings use.
List<ChartSlice> chartSlices(
  List<CategoryShare> shares,
  AppLocalizations l10n,
) =>
    [
      for (final (i, share) in shares.indexed)
        ChartSlice(
          label: share.category.displayName(l10n),
          color: budgetSliceColor(share.category, i),
          cents: share.cents,
          limitCents: share.limitCents,
        ),
    ];

/// One month's expenses or income by category, in the chart the user picks,
/// with a list of the categories below. Tapping an expense category edits its
/// budget, as on the Budgets tab.
class CategoryChartView extends StatelessWidget {
  const CategoryChartView({
    required this.data,
    required this.type,
    required this.onTypeChanged,
    super.key,
  });

  /// The month's entries.
  final List<IncomeExpense> data;
  final CategoryType type;
  final ValueChanged<CategoryType> onTypeChanged;

  static const double _height = 240;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cls = Theme.of(context).colorScheme;
    // Watched: a rename or a new budget changes no entry.
    final categories = context.watch<CounterCategoryCubit>();
    final budgets = context.watch<BudgetCubit>();
    final chart = context.watch<CategoryChartCubit>().state;
    final symbol = context.watch<CurrencyCubit>().state;

    final shares = categoryBreakdown(
      data,
      type: type,
      resolve: categories.resolve,
      budgetFor: budgets.budgetFor,
    );
    final slices = chartSlices(shares, l10n);
    final total = shares.fold(0, (sum, s) => sum + s.cents);
    void Function()? editBudget(CategoryShare share) =>
        type == CategoryType.expense
            ? () => showBudgetEditor(
                  context,
                  share.category,
                  budgets.budgetFor(share.category.uuid),
                )
            : null;

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: SegmentedButton<CategoryType>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(
                    value: CategoryType.expense,
                    label: Text(l10n.expense, maxLines: 1),
                  ),
                  ButtonSegment(
                    value: CategoryType.income,
                    label: Text(l10n.income, maxLines: 1),
                  ),
                ],
                selected: {type},
                onSelectionChanged: (picked) => onTypeChanged(picked.single),
              ),
            ),
            const SizedBox(width: 8),
            SegmentedButton<CategoryChart>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final option in CategoryChart.values)
                  ButtonSegment(
                    value: option,
                    tooltip: _chartName(l10n, option),
                    icon: Icon(_chartIcon(option)),
                  ),
              ],
              selected: {chart},
              onSelectionChanged: (picked) =>
                  context.read<CategoryChartCubit>().change(picked.single),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (shares.isEmpty)
          SizedBox(height: _height, child: Center(child: Text(l10n.noData)))
        else ...[
          // The list below says the same in words.
          ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(
                  constraints.maxWidth,
                  chart == CategoryChart.bars
                      ? slices.length * CategoryChartPainter.barRow
                      : _height,
                );
                return GestureDetector(
                  onTapUp: chart != CategoryChart.treemap
                      ? null
                      : (details) {
                          final tile = treemapRects(
                            size,
                            [for (final s in slices) s.cents],
                          ).indexWhere(
                            (r) => r.contains(details.localPosition),
                          );
                          if (tile >= 0) editBudget(shares[tile])?.call();
                        },
                  child: CustomPaint(
                    size: size,
                    painter: CategoryChartPainter(
                      chart: chart,
                      slices: slices,
                      textColor: cls.onSurface,
                      overColor: cls.error,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          for (final (i, share) in shares.indexed)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: CircleAvatar(
                radius: 7,
                backgroundColor: slices[i].color,
              ),
              minLeadingWidth: 14,
              title: Text(slices[i].label),
              subtitle: share.limitCents == null
                  ? null
                  : Text(
                      l10n.budgetSpentOfLimit(
                        formatAmount(share.cents, symbol),
                        formatAmount(share.limitCents!, symbol),
                      ),
                      style: share.over ? TextStyle(color: cls.error) : null,
                    ),
              trailing: Text(
                '${formatAmount(share.cents, symbol)}'
                '  •  ${(share.cents * 100 / total).round()}%',
              ),
              onTap: editBudget(share),
            ),
        ],
      ],
    );
  }

  static String _chartName(AppLocalizations l10n, CategoryChart chart) =>
      switch (chart) {
        CategoryChart.treemap => l10n.chartTreemap,
        CategoryChart.donut => l10n.chartDonut,
        CategoryChart.bars => l10n.chartBars,
      };

  static IconData _chartIcon(CategoryChart chart) => switch (chart) {
        CategoryChart.treemap => Icons.space_dashboard_outlined,
        CategoryChart.donut => Icons.donut_large_outlined,
        CategoryChart.bars => Icons.align_horizontal_left,
      };
}
