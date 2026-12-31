import 'dart:math' as math;

import 'package:calendar_view/calendar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/core/utils.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';
import 'package:wallet/l10n/l10n.dart';

/// Resolves the display color for a transaction: its [category]'s color when
/// set, otherwise a green/red fallback keyed off the income/expense sign.
Color eventColor(IncomeExpense e, CounterCategory? category) {
  final code = category?.colorCode;
  if (code != null) return Color(code);
  return e.amountCents >= 0 ? Colors.green.shade600 : Colors.red.shade600;
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  final EventController<IncomeExpense> _controller = EventController();
  final GlobalKey<MonthViewState<IncomeExpense>> _monthViewKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _syncEvents();
  }

  /// Rebuilds the grid's events from the bloc's master list. The controller is
  /// a separate copy of the data, so it must be refreshed on every change —
  /// otherwise adding a record, or moving one to another date from the day
  /// screen pushed on top of this page, leaves the grid showing stale days.
  void _syncEvents() {
    final categories = context.read<CounterCategoryCubit>();
    final events = context.read<CounterBloc>().state.entries.map(
      // The cell renders its own net figure and category dots, so the event
      // only needs to carry the domain payload and its date.
      (e) {
        final category = categories.byUuid(e.categoryUuid);
        return CalendarEventData(
          title:
              category?.name ?? centsToUnits(e.amountCents).toStringAsFixed(0),
          description: e.description,
          event: e,
          date: e.occurredAt,
          color: eventColor(e, category),
        );
      },
    ).toList();
    _controller
      ..removeWhere((_) => true)
      ..addAll(events);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    final locale = context.l10n.localeName;
    final amountText = context.watchAmountText();

    // Constrain paging to the span of months that actually hold records (plus
    // the current month, so today is always reachable). This stops the user
    // scrolling endlessly into empty past/future months.
    DateTime monthOf(DateTime d) => DateTime(d.year, d.month);
    final now = monthOf(DateTime.now());
    var minMonth = now;
    var maxMonth = now;
    for (final e in context.read<CounterBloc>().state.entries) {
      final m = monthOf(e.occurredAt);
      if (m.isBefore(minMonth)) minMonth = m;
      if (m.isAfter(maxMonth)) maxMonth = m;
    }

    final firstWeekday = context.read<WeekStartCubit>().firstWeekday;

    return MultiBlocListener(
      listeners: [
        BlocListener<CounterBloc, CounterState>(
          // setState also recomputes the min/max month range above, so a
          // record moved to an earlier month stays reachable.
          listener: (context, state) => setState(_syncEvents),
        ),
        // Entries hold only their category's uuid: a renamed or recoloured
        // category changes no entry, so redraw the chips from here.
        BlocListener<CounterCategoryCubit, List<CounterCategory>>(
          listener: (context, state) => setState(_syncEvents),
        ),
        // The first day of the week is a setting; reorder the columns live.
        BlocListener<WeekStartCubit, WeekStart>(
          listener: (context, state) => setState(() {}),
        ),
      ],
      child: Scaffold(
        body: MonthView<IncomeExpense>(
          key: _monthViewKey,
          // WeekDays counts Monday as 0; DateTime counts it as 1.
          startDay: WeekDays.values[firstWeekday - 1],
          controller: _controller,
          minMonth: minMonth,
          // MonthView asserts min < max, so a single-month range (no records
          // outside this month) would trip it. Passing the max month's last
          // day keeps the same page count while satisfying the assert.
          maxMonth: DateTime(maxMonth.year, maxMonth.month + 1, 0),
          // Let the grid breathe over the full height and keep only a hairline
          // separator, so the month reads as an open Material grid rather than
          // a dense boxed table.
          useAvailableVerticalSpace: true,
          borderSize: 0.5,
          borderColor: cls.outlineVariant.withValues(alpha: 0.4),
          headerBuilder: (date) {
            // Hide an arrow once the edge month is reached, so there's nothing
            // to tap toward a month without records.
            final canGoBack = monthOf(date).isAfter(minMonth);
            final canGoForward = monthOf(date).isBefore(maxMonth);
            return MonthPageHeader(
              date: date,
              onPreviousMonth: () => _monthViewKey.currentState?.previousPage(),
              onNextMonth: () => _monthViewKey.currentState?.nextPage(),
              headerStyle: HeaderStyle(
                decoration: BoxDecoration(color: cls.surface),
                titleAlign: TextAlign.left,
                headerPadding: !canGoBack
                    ? const EdgeInsets.only(left: 56)
                    : EdgeInsets.zero,
                headerTextStyle: TextStyle(
                  color: cls.onSurface,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
                // A null config hides the arrow at the edge of the record
                // range.
                leftIconConfig: canGoBack
                    ? IconDataConfig(color: cls.onSurfaceVariant)
                    : null,
                rightIconConfig: canGoForward
                    ? IconDataConfig(color: cls.onSurfaceVariant)
                    : null,
              ),
              dateStringBuilder: (date, {secondaryDate}) =>
                  DateFormat.yMMMM(locale).format(date),
            );
          },
          onCellTap: (events, date) {
            Navigator.of(context).push(
              MaterialPageRoute<CalendarDayScreen>(
                builder: (context) => CalendarDayScreen(date: date),
              ),
            );
          },
          weekDayBuilder: (dayIndex) => WeekDayTile(
            dayIndex: dayIndex,
            backgroundColor: cls.surface,
            // Drop the boxed grid on the weekday row; the labels read as a
            // clean caption over the grid, per Material's calendar guidance.
            displayBorder: false,
            textStyle: TextStyle(
              color: cls.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
            weekDayStringBuilder: (weekDay) {
              // MonthView passes the weekday (0 = Monday) whatever the first
              // column is. 2024-01-01 was a Monday, so this date has it.
              final date = DateTime(2024, 1, weekDay + 1);
              return DateFormat.E(locale).format(date);
            },
            // WeekDayTile doesn't have a borderColor parameter
          ),
          cellBuilder: (date, events, isToday, isInMonth, hideDaysNotInMonth) =>
              _DayCell(
            date: date,
            events: events,
            isToday: isToday,
            isInMonth: isInMonth,
            amountText: amountText,
          ),
        ),
      ),
    );
  }
}

/// One transaction category present on a day, with the colour and glyph used
/// to render its pill. Amounts are aggregated so a category that appears in
/// several transactions shows once.
class _DayCategory {
  _DayCategory({
    required this.name,
    required this.color,
    required this.iconCode,
    required this.amountCents,
  });

  final String name;
  final Color color;
  final int iconCode;
  int amountCents;
}

/// A single month-view day, styled after a clean Material calendar: a bold day
/// number up top (today sits in a filled accent circle), the day's net below
/// it as the prominent figure, and the day's categories as icon chips.
/// Tapping is handled by [MonthView.onCellTap], so this widget stays purely
/// presentational.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.events,
    required this.isToday,
    required this.isInMonth,
    required this.amountText,
  });

  final DateTime date;
  final List<CalendarEventData<IncomeExpense>> events;
  final bool isToday;
  final bool isInMonth;
  final AmountText amountText;

  /// At most this many icon chips show (space permitting) before the rest
  /// collapse into a "+N" marker.
  static const _maxIcons = 6;
  static const double _chipSize = 20;
  static const double _chipGap = 3;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;

    // Group the day's transactions by category, preserving first-seen order,
    // so each category shows as a single chip rather than one per transaction.
    final categories = <String, _DayCategory>{};
    for (final e in events) {
      final event = e.event;
      if (event == null) continue;
      final category = context.read<CounterCategoryCubit>().byUuid(
            event.categoryUuid,
          );
      final key = category?.uuid ?? (event.amountCents >= 0 ? '+' : '-');
      final existing = categories[key];
      if (existing != null) {
        existing.amountCents += event.amountCents;
      } else {
        categories[key] = _DayCategory(
          name: category?.displayName(context.l10n) ??
              centsToUnits(event.amountCents).toStringAsFixed(0),
          color: eventColor(event, category),
          iconCode: category?.iconCode ?? 0,
          amountCents: event.amountCents,
        );
      }
    }
    final chips = categories.values.toList();

    final net = events.fold<int>(
      0,
      (sum, e) => sum + (e.event?.amountCents ?? 0),
    );

    final dayColor =
        isInMonth ? cls.onSurface : cls.onSurfaceVariant.withValues(alpha: 0.4);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Day number, centred like the reference calendar. Today is wrapped
          // in a filled accent chip.
          SizedBox(
            height: 24,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: isToday
                    ? BoxDecoration(
                        color: cls.primary,
                        shape: BoxShape.circle,
                      )
                    : null,
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    color: isToday ? cls.onPrimary : dayColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          if (net != 0)
            Padding(
              padding: const EdgeInsets.only(top: 1, bottom: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${net > 0 ? '+' : '−'}${amountText(net.abs())}',
                  style: TextStyle(
                    color:
                        net > 0 ? Colors.green.shade600 : Colors.red.shade600,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (chips.isNotEmpty)
            // Only as many chips as fit the space left in the cell are drawn;
            // the rest collapse into "+N". A fixed cap overflowed short cells
            // (small phones, six-week months) by up to 136px.
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const extent = _chipSize + _chipGap;
                  final perRow =
                      ((constraints.maxWidth + _chipGap) / extent).floor();
                  final rows =
                      ((constraints.maxHeight + _chipGap) / extent).floor();
                  final capacity = math.min(perRow * rows, _maxIcons + 1);
                  if (capacity <= 0) return const SizedBox.shrink();
                  final shown =
                      chips.length <= capacity ? chips.length : capacity - 1;
                  final hidden = chips.length - shown;
                  return Wrap(
                    alignment: WrapAlignment.center,
                    spacing: _chipGap,
                    runSpacing: _chipGap,
                    clipBehavior: Clip.hardEdge,
                    children: [
                      for (final c in chips.take(shown))
                        _CategoryChip(category: c),
                      if (hidden > 0)
                        SizedBox.square(
                          dimension: _chipSize,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '+$hidden',
                              style: TextStyle(
                                fontSize: 10,
                                color: cls.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A compact square chip showing a single category's icon in its colour over a
/// tint of that colour — the day's category key, without labels.
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category});

  final _DayCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _DayCell._chipSize,
      height: _DayCell._chipSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: CategoryIcon(
        iconCode: category.iconCode,
        colorCode: category.color.toARGB32(),
        size: 13,
      ),
    );
  }
}

/// A swipeable day view: each page is one day's transactions. Paging is
/// bounded to the span of days that hold records (plus the day the user tapped,
/// so it's always reachable), preventing swipes into empty past/future days.
class CalendarDayScreen extends StatefulWidget {
  const CalendarDayScreen({required this.date, super.key});

  final DateTime date;

  @override
  State<CalendarDayScreen> createState() => _CalendarDayScreenState();
}

class _CalendarDayScreenState extends State<CalendarDayScreen> {
  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Whole calendar days between two dates, DST-safe (hours rounded to days).
  static int _daysBetween(DateTime from, DateTime to) =>
      (_dayOf(to).difference(_dayOf(from)).inHours / 24).round();

  late final DateTime _minDay;
  late final DateTime _maxDay;
  late final PageController _controller;
  late DateTime _current;

  @override
  void initState() {
    super.initState();
    final tapped = _dayOf(widget.date);
    var min = tapped;
    var max = tapped;
    for (final e in context.read<CounterBloc>().state.entries) {
      final d = _dayOf(e.occurredAt);
      if (d.isBefore(min)) min = d;
      if (d.isAfter(max)) max = d;
    }
    _minDay = min;
    _maxDay = max;
    _current = tapped;
    _controller = PageController(initialPage: _daysBetween(min, tapped));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  DateTime _dayAt(int index) =>
      DateTime(_minDay.year, _minDay.month, _minDay.day + index);

  @override
  Widget build(BuildContext context) {
    final locale = context.l10n.localeName;
    final amountText = context.watchAmountText();
    final count = _daysBetween(_minDay, _maxDay) + 1;

    return Scaffold(
      appBar: AppBar(
        // Locale-ordered (e.g. "5 декабря 2026 г."), not a hand-built
        // "2026 December 5".
        title: Text(DateFormat.yMMMMd(locale).format(_current)),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: count,
        onPageChanged: (index) => setState(() => _current = _dayAt(index)),
        itemBuilder: (context, index) =>
            _DayView(date: _dayAt(index), amountText: amountText),
      ),
    );
  }
}

/// The totals and transaction list for a single day — one page of
/// [CalendarDayScreen]'s day pager.
class _DayView extends StatelessWidget {
  const _DayView({required this.date, required this.amountText});

  final DateTime date;
  final AmountText amountText;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CounterBloc, CounterState>(
      builder: (context, state) {
        final items = state.entries
            .where((e) => isSameDay(e.occurredAt, date))
            .toList()
          ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

        final income = items
            .where((e) => e.amountCents > 0)
            .fold<int>(0, (s, e) => s + e.amountCents);
        final expense = items
            .where((e) => e.amountCents < 0)
            .fold<int>(0, (s, e) => s + e.amountCents);

        return Column(
          children: [
            _DaySummary(
              income: income,
              expense: expense,
              amountText: amountText,
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(context.l10n.noData))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => IncomeExpenseWidget(
                        element: items[index],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Header showing the day's total income, expense and resulting balance.
class _DaySummary extends StatelessWidget {
  const _DaySummary({
    required this.income,
    required this.expense,
    required this.amountText,
  });

  /// In cents.
  final int income;
  final int expense;
  final AmountText amountText;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final balance = income + expense;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _SummaryCell(
            label: l10n.income,
            amountCents: income,
            amountText: amountText,
            color: Colors.green.shade600,
          ),
          _SummaryCell(
            label: l10n.expense,
            amountCents: expense.abs(),
            amountText: amountText,
            color: Colors.red.shade600,
          ),
          _SummaryCell(
            label: l10n.balance,
            amountCents: balance,
            amountText: amountText,
            color: balance >= 0 ? Colors.green.shade600 : Colors.red.shade600,
          ),
        ],
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    required this.amountCents,
    required this.amountText,
    required this.color,
  });

  final String label;
  final int amountCents;
  final AmountText amountText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 4),
        Text(
          amountText(amountCents),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
