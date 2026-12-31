import 'dart:math' show max, min, pi, sqrt2;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/budget_editor.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/home/presentation/budget_page.dart';
import 'package:wallet/home/presentation/category_chart_view.dart';
import 'package:wallet/home/presentation/trends_view.dart';
import 'package:wallet/l10n/l10n.dart';

class CandleChartPage extends StatefulWidget {
  const CandleChartPage({super.key});

  @override
  State<StatefulWidget> createState() => CandleChartPageState();
}

class CandleChartPageState extends State<CandleChartPage> {
  late bool isShowingMainData;
  int current = 0;

  /// What the Categories tab shows, kept while paging through the months.
  CategoryType categoryType = CategoryType.expense;

  @override
  void initState() {
    super.initState();
    isShowingMainData = true;
  }

  @override
  Widget build(BuildContext context) {
    // Use most of the available screen height instead of a fixed 450px box, so
    // the budget-progress list has room to breathe on tall phones.
    final areaHeight =
        (MediaQuery.sizeOf(context).height * 0.68).clamp(420.0, 720.0);
    return DefaultTabController(
      length: 4,
      initialIndex: current,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.charts),
          bottom: TabBar(
            onTap: (value) {
              setState(() {
                current = value;
              });
            },
            // Four of them: long names shrink rather than being cut off.
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              for (final (name, icon) in [
                (context.l10n.balance, Icons.show_chart),
                (context.l10n.categories, Icons.space_dashboard_outlined),
                (context.l10n.budgets, Icons.savings_outlined),
                (context.l10n.trends, Icons.bar_chart),
              ])
                Tab(
                  icon: Icon(icon),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
                ),
            ],
          ),
        ),
        body: SingleChildScrollView(
          child: SizedBox(
            height: areaHeight,
            child: BlocBuilder<CounterBloc, CounterState>(
              builder: (context, state) {
                if (state.entries.isEmpty) {
                  return Center(
                    child: Text(context.l10n.noData),
                  );
                }
                final pageDataList = chartPages(state.entries, DateTime.now());

                return PageView.builder(
                  reverse: true,
                  itemBuilder: (context, index) {
                    final pageData = pageDataList[index];
                    final locale = context.l10n.localeName;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const SizedBox(
                          height: 16,
                        ),
                        Text(
                          DateFormat.yMMMM(locale).format(pageData.date),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(
                          height: 16,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 16, left: 6),
                            child: switch (current) {
                              0 => BalanceChartWidget(
                                  data: pageData.data,
                                  date: pageData.date,
                                  amountCents: pageData.startingAmount,
                                ),
                              1 => CategoryChartView(
                                  data: pageData.data,
                                  type: categoryType,
                                  onTypeChanged: (type) =>
                                      setState(() => categoryType = type),
                                ),
                              2 => RadialChartWidget(data: pageData.data),
                              _ => TrendsView(
                                  months: pageDataList.sublist(index),
                                ),
                            },
                          ),
                        ),
                        const SizedBox(
                          height: 10,
                        ),
                      ],
                    );
                  },
                  itemCount: pageDataList.length,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class RadialChartWidget extends StatefulWidget {
  const RadialChartWidget({required this.data, super.key});

  final List<IncomeExpense> data;

  @override
  State<RadialChartWidget> createState() => _RadialChartWidgetState();
}

class _RadialChartWidgetState extends State<RadialChartWidget> {
  /// Total spent (as a positive amount) for [category] within this page's
  /// month. Expenses are stored as negative amounts, so only those are summed.
  /// A parent's total includes its subcategories', as its budget does.
  int _spentFor(CounterCategory category) {
    final uuids = context.read<CounterCategoryCubit>().withChildren(
          category.uuid,
        );
    var spent = 0;
    for (final e in widget.data) {
      if (uuids.contains(e.categoryUuid) && e.amountCents < 0) {
        spent += e.amountCents.abs();
      }
    }
    return spent;
  }

  Future<void> _edit(CounterCategory category, CategoryBudget? existing) async {
    await showBudgetEditor(context, category, existing);
    // The editor mutates BudgetCubit; rebuild so the new limit is reflected.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Budget progress is shown as concentric Apple-Watch-style rings (largest
    // budget outermost), with a tappable legend below. Categories with spending
    // but no budget are listed under an "add budget" action so a limit can be
    // set here. Rings and legend are custom-painted (no syncfusion) so they
    // stay tappable-to-edit and fully themeable.
    final budgeted = <CounterCategory>[];
    final unbudgeted = <CounterCategory>[];

    for (final category in context
        .read<CounterCategoryCubit>()
        .activeOf(CategoryType.expense)) {
      final budget = context.read<BudgetCubit>().budgetFor(category.uuid);
      if (budget != null && budget.limitCents > 0) {
        budgeted.add(category);
      } else if (_spentFor(category) > 0) {
        // Only surface categories the user actually spent in this month.
        unbudgeted.add(category);
      }
    }

    final overall = OverallBudgetTile(spentCents: totalSpent(widget.data));
    if (budgeted.isEmpty && unbudgeted.isEmpty) {
      return ListView(children: [overall]);
    }

    final amountText = context.watchAmountText();
    // Largest budget outermost so the most prominent ring is the biggest limit.
    final slices = [
      for (final c in budgeted)
        _BudgetSlice(
          category: c,
          spent: _spentFor(c),
          limit: context.read<BudgetCubit>().budgetFor(c.uuid)!.limitCents,
        ),
    ]..sort((a, b) => b.limit.compareTo(a.limit));

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      children: [
        overall,
        if (slices.isNotEmpty) ...[
          const SizedBox(height: 8),
          _BudgetRings(
            slices: slices,
            totalSpent: slices.fold<int>(0, (s, e) => s + e.spent),
            totalLimit: slices.fold<int>(0, (s, e) => s + e.limit),
            onEdit: (c) =>
                _edit(c, context.read<BudgetCubit>().budgetFor(c.uuid)),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < slices.length; i++)
            _BudgetLegendRow(
              slice: slices[i],
              color: budgetSliceColor(slices[i].category, i),
              amountText: amountText,
              onTap: () => _edit(
                slices[i].category,
                context.read<BudgetCubit>().budgetFor(slices[i].category.uuid),
              ),
            ),
        ],
        if (unbudgeted.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
            child: Text(
              context.l10n.budgetChartUnassignedNotice,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final c in unbudgeted)
            _AddBudgetRow(category: c, onTap: () => _edit(c, null)),
        ],
      ],
    );
  }
}

/// Palette for category rings with no colour of their own. Distinct, readable
/// hues that survive light and dark.
const List<Color> _budgetRingPalette = [
  Color(0xFF2196F3),
  Color(0xFF4CAF50),
  Color(0xFFFF9800),
  Color(0xFF9C27B0),
  Color(0xFF00BCD4),
  Color(0xFFE91E63),
];

/// The ring/legend colour for [category] at [index]: its own colour when set,
/// otherwise a palette entry so every ring is visually distinct.
Color budgetSliceColor(CounterCategory category, int index) {
  final code = category.colorCode;
  if (code != null) return Color(code);
  return _budgetRingPalette[index % _budgetRingPalette.length];
}

/// One category's monthly budget usage.
class _BudgetSlice {
  _BudgetSlice({
    required this.category,
    required this.spent,
    required this.limit,
  });

  final CounterCategory category;

  /// In cents.
  final int spent;
  final int limit;

  double get ratio => limit <= 0 ? 0 : spent / limit;
  bool get over => spent > limit;
}

/// Shared geometry so the painter and tap hit-testing agree on where each
/// concentric ring sits, and how much of the middle stays free for the text.
@visibleForTesting
class BudgetRingGeometry {
  BudgetRingGeometry(this.side, this.count);

  final double side;
  final int count;

  double get maxRadius => side / 2 - 6;

  /// The rings and the gaps between them share the outer 60% of the radius.
  double get stroke =>
      min(20, maxRadius * 0.6 / (count + (count - 1) * _gapShare));
  double get gap => stroke * _gapShare;
  static const double _gapShare = 0.4;

  /// Radius of the clear middle, inside the innermost ring.
  double get holeRadius => outerRadius(count - 1) - stroke;

  double outerRadius(int i) => maxRadius - i * (stroke + gap);
  double centerRadius(int i) => outerRadius(i) - stroke / 2;
}

/// Concentric Apple-Watch-style rings — one arc per budgeted category, largest
/// budget outermost, with the combined percentage in the centre. Tapping a ring
/// opens that category's budget editor.
class _BudgetRings extends StatelessWidget {
  const _BudgetRings({
    required this.slices,
    required this.totalSpent,
    required this.totalLimit,
    required this.onEdit,
  });

  final List<_BudgetSlice> slices;

  /// In cents.
  final int totalSpent;
  final int totalLimit;
  final ValueChanged<CounterCategory> onEdit;

  /// Beyond this the rings get too thin to read; extra categories still appear
  /// in the legend below.
  static const int _maxRings = 6;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    final ringSlices = slices.take(_maxRings).toList();
    final ratio = totalLimit <= 0 ? 0.0 : totalSpent / totalLimit;
    final over = totalSpent > totalLimit;

    final rings = [
      for (var i = 0; i < ringSlices.length; i++)
        _RingSpec(
          ratio: ringSlices[i].ratio.clamp(0.0, 1.0),
          color: ringSlices[i].over
              ? cls.error
              : budgetSliceColor(ringSlices[i].category, i),
        ),
    ];

    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth.clamp(0.0, 280.0);
          final hole = BudgetRingGeometry(side, ringSlices.length).holeRadius;
          return SizedBox(
            width: side,
            height: side,
            child: GestureDetector(
              onTapUp: (details) {
                final idx =
                    _ringHit(details.localPosition, side, ringSlices.length);
                if (idx != null) onEdit(ringSlices[idx].category);
              },
              child: CustomPaint(
                painter: _BudgetRingsPainter(
                  rings: rings,
                  trackColor: cls.surfaceContainerHighest,
                ),
                child: Center(
                  // The largest square inside the rings; long percentages and
                  // large system fonts shrink to fit it.
                  child: SizedBox.square(
                    dimension: hole * sqrt2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${(ratio * 100).round()}%',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: over ? cls.error : cls.onSurface,
                            ),
                          ),
                          Text(
                            context.l10n.budgets,
                            style: TextStyle(color: cls.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The ring index under [p], or null when the tap missed every band.
  int? _ringHit(Offset p, double side, int count) {
    final geo = BudgetRingGeometry(side, count);
    final distance = (p - Offset(side / 2, side / 2)).distance;
    for (var i = 0; i < count; i++) {
      final outer = geo.outerRadius(i);
      if (distance <= outer && distance >= outer - geo.stroke) return i;
    }
    return null;
  }
}

class _RingSpec {
  const _RingSpec({required this.ratio, required this.color});

  final double ratio;
  final Color color;
}

class _BudgetRingsPainter extends CustomPainter {
  _BudgetRingsPainter({required this.rings, required this.trackColor});

  final List<_RingSpec> rings;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final geo = BudgetRingGeometry(size.shortestSide, rings.length);
    final center = Offset(size.width / 2, size.height / 2);

    for (var i = 0; i < rings.length; i++) {
      final rect = Rect.fromCircle(center: center, radius: geo.centerRadius(i));
      final track = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = geo.stroke
        ..color = trackColor;
      canvas.drawArc(rect, 0, 2 * pi, false, track);

      final sweep = 2 * pi * rings[i].ratio;
      if (sweep > 0) {
        final progress = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = geo.stroke
          ..strokeCap = StrokeCap.round
          ..color = rings[i].color;
        // Start at 12 o'clock and sweep clockwise, like a watch ring.
        canvas.drawArc(rect, -pi / 2, sweep, false, progress);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BudgetRingsPainter old) =>
      old.rings != rings || old.trackColor != trackColor;
}

/// A tappable legend row: the ring's colour, the category, its percentage and
/// remaining/over amount. Tapping opens the budget editor.
class _BudgetLegendRow extends StatelessWidget {
  const _BudgetLegendRow({
    required this.slice,
    required this.color,
    required this.amountText,
    required this.onTap,
  });

  final _BudgetSlice slice;
  final Color color;
  final AmountText amountText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    final over = slice.over;
    final dotColor = over ? cls.error : color;
    final label = over
        ? context.l10n.budgetOverAmount(amountText(slice.spent - slice.limit))
        : context.l10n.budgetRemainingAmount(
            amountText(slice.limit - slice.spent),
          );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.only(top: 2),
              decoration:
                  BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            if (slice.category.iconCode != null) ...[
              CategoryIcon(
                iconCode: slice.category.iconCode!,
                colorCode: slice.category.colorCode,
                size: 18,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(slice.category.displayName(context.l10n)),
                      ),
                      Text(
                        '${(slice.ratio * 100).round()}%',
                        style: TextStyle(
                          color: over ? cls.error : cls.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${context.l10n.budgetSpentOfLimit(
                      amountText(slice.spent),
                      amountText(slice.limit),
                    )}  •  $label',
                    style: TextStyle(color: cls.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A category with spending but no budget yet — invites setting a limit.
class _AddBudgetRow extends StatelessWidget {
  const _AddBudgetRow({required this.category, required this.onTap});

  final CounterCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: category.colorCode != null
                  ? Color(category.colorCode!).withValues(alpha: 0.15)
                  : cls.surfaceContainerHighest,
              child: CategoryIcon(
                iconCode: category.iconCode ?? 0,
                colorCode: category.colorCode,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.displayName(context.l10n)),
                  Text(
                    context.l10n.noLimitSet,
                    style: TextStyle(color: cls.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Icon(Icons.add_circle_outline, color: cls.primary),
          ],
        ),
      ),
    );
  }
}

class BalanceChartWidget extends StatefulWidget {
  const BalanceChartWidget({
    required this.data,
    required this.date,
    required this.amountCents,
    super.key,
  });

  final List<IncomeExpense> data;
  final DateTime date;

  /// The balance before this month, in cents; null when nothing came before.
  final int? amountCents;

  @override
  State<BalanceChartWidget> createState() => _BalanceChartWidgetState();
}

class _BalanceChartWidgetState extends State<BalanceChartWidget> {
  /// Running end-of-day balance for each day of the month. This carries the
  /// balance flat across days with no transactions, so the line reads as a
  /// continuous trend rather than gaps.
  ///
  /// Rebuilt whenever the widget's inputs change: it used to be computed once
  /// in initState, so a record added or edited while the chart was on screen
  /// left the line stale.
  late List<_BalancePoint> dataSource = _buildDataSource();

  @override
  void didUpdateWidget(covariant BalanceChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    dataSource = _buildDataSource();
  }

  List<_BalancePoint> _buildDataSource() {
    final points = <_BalancePoint>[];
    var current = widget.amountCents ?? 0;
    final today = DateTime.now();
    // The current month runs to today, or further if an entry is dated later
    // this month (e.g. restored from a backup) — stopping at today dropped
    // those and ended the line on the wrong balance.
    final lastDay = isSameMonth(widget.date, today)
        ? widget.data
            .where((e) => isSameMonth(e.occurredAt, widget.date))
            .fold(today.day, (last, e) => max(last, e.occurredAt.day))
        : DateTime(widget.date.year, widget.date.month + 1, 0).day;
    var day = widget.amountCents != null
        ? 1
        : widget.data.isNotEmpty
            ? widget.data.first.occurredAt.day
            : 1;
    for (; day <= lastDay; day++) {
      for (final entry in widget.data) {
        if (isSameDay(
          entry.occurredAt,
          DateTime(widget.date.year, widget.date.month, day),
        )) {
          current += entry.amountCents;
        }
      }
      points.add(_BalancePoint(day.toString(), centsToUnits(current)));
    }
    return points;
  }

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    // Color the trend by how the month ended: red if the balance is negative,
    // otherwise the theme's primary — a quick at-a-glance health signal.
    final endedNegative = dataSource.isNotEmpty && dataSource.last.balance < 0;
    final lineColor = endedNegative ? cls.error : cls.primary;

    final hidden = context.watch<HideAmountsCubit>().state;
    final tooltip = TooltipBehavior(
      enable: true,
      format: '${context.l10n.day}: point.x'
          '${hidden ? '' : '\n${context.l10n.balance}: point.y'}',
    );
    return SfCartesianChart(
      primaryXAxis: const CategoryAxis(),
      // The shape of the month stays; its scale is an amount.
      primaryYAxis: NumericAxis(isVisible: !hidden),
      tooltipBehavior: tooltip,
      series: <CartesianSeries<_BalancePoint, String>>[
        SplineAreaSeries<_BalancePoint, String>(
          dataSource: dataSource,
          xValueMapper: (_BalancePoint data, _) => data.x,
          yValueMapper: (_BalancePoint data, _) => data.balance,
          name: context.l10n.balance,
          borderColor: lineColor,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              lineColor.withValues(alpha: 0.35),
              lineColor.withValues(alpha: 0.02),
            ],
          ),
        ),
      ],
    );
  }
}

/// One page per month, newest first, from the month of the earliest entry
/// through [now]'s month: that month's entries, oldest first, and the
/// balance before it (null when nothing came earlier). Entries dated after
/// [now]'s month get no page.
///
/// One sort and one pass: it used to scan every entry again for each month,
/// twice, which took a third of a second with years of data.
List<ChartPageDate<IncomeExpense>> chartPages(
  List<IncomeExpense> entries,
  DateTime now,
) {
  // Sort a copy: the state's list is unmodifiable.
  final data = [...entries]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  if (data.isEmpty) return [];
  final first = data.first.occurredAt;
  final firstMonth = first.year * 12 + first.month - 1;
  final lastMonth = now.year * 12 + now.month - 1;

  final pages = <ChartPageDate<IncomeExpense>>[];
  var i = 0;
  int? balance;
  for (var month = firstMonth; month <= lastMonth; month++) {
    final start = DateTime(month ~/ 12, month % 12 + 1);
    final end = DateTime(month ~/ 12, month % 12 + 2);
    final before = balance;
    final inMonth = <IncomeExpense>[];
    // Sorted, so this month's entries come next.
    for (; i < data.length && data[i].occurredAt.isBefore(end); i++) {
      inMonth.add(data[i]);
      balance = (balance ?? 0) + data[i].amountCents;
    }
    pages.add(
      ChartPageDate(
        startingAmount: before,
        data: inMonth,
        date: start,
      ),
    );
  }
  return pages.reversed.toList();
}

class ChartPageDate<E> {
  ChartPageDate({
    required this.startingAmount,
    required this.data,
    required this.date,
  });
  final DateTime date;
  final List<E> data;

  /// The balance before this month, in cents.
  final int? startingAmount;
}

class _BalancePoint {
  _BalancePoint(this.x, this.balance);

  final String x;
  final double balance;
}
