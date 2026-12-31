import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/push_notification_service.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/core/widget_period_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/home/domain/category_breakdown.dart';
import 'package:wallet/home/presentation/category_chart_painter.dart';
import 'package:wallet/home/presentation/category_chart_view.dart';
import 'package:wallet/home/presentation/charts_page.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/arb/app_localizations.dart';
import 'package:wallet/l10n/tk_intl.dart';

/// Bridges the app's balance/income/expense figures to the native home-screen
/// widgets (Android RemoteViews + iOS WidgetKit) and routes widget button taps
/// back into the app's add dialog.
///
/// Data is written through `home_widget`'s shared storage — a private
/// SharedPreferences file on Android and an App Group on iOS — which the
/// native widget then reads. The widget never mutates data itself; its buttons
/// deep-link into the app via [_scheme] URIs so the user lands on the add
/// dialog where an amount can be entered.
///
/// Tap delivery differs per platform:
///  * Android — `home_widget` reports the launching intent (matched by action),
///    surfaced via [HomeWidget.widgetClicked] /
///    [HomeWidget.initiallyLaunchedFromHomeWidget].
///  * iOS — the app runs under `FlutterSceneDelegate`, where `home_widget`'s
///    URL hooks (`application:openURL:`) are never called. A custom
///    `SceneDelegate` captures the URL instead and forwards it over
///    [_iosChannel].
class WidgetService {
  WidgetService({
    required CounterBloc bloc,
    required CounterCategoryCubit categories,
    required BudgetCubit budgets,
    required CurrencyCubit currency,
    required HideAmountsCubit hideAmounts,
    required LocalizationCubit localization,
    required WeekStartCubit weekStart,
    required WidgetPeriodCubit period,
  })  : _bloc = bloc,
        _categories = categories,
        _budgets = budgets,
        _currency = currency,
        _hideAmounts = hideAmounts,
        _localization = localization,
        _weekStart = weekStart,
        _period = period;

  final CounterBloc _bloc;
  final CounterCategoryCubit _categories;
  final BudgetCubit _budgets;
  final CurrencyCubit _currency;
  final HideAmountsCubit _hideAmounts;
  final LocalizationCubit _localization;
  final WeekStartCubit _weekStart;
  final WidgetPeriodCubit _period;

  /// iOS App Group that the Runner target and the widget extension both join.
  /// Must match the group declared in the entitlements of both targets.
  static const String _appGroupId = 'group.dev.merdan.wallet';

  /// The widgets, by their name on both sides (see [_update]).
  static const String _balanceWidget = 'WalletWidget';
  static const Map<CategoryChart, String> _chartWidgets = {
    CategoryChart.treemap: 'ChartWidget',
    CategoryChart.donut: 'DonutWidget',
    CategoryChart.bars: 'BarsWidget',
  };
  static const String _budgetWidget = 'BudgetWidget';

  /// More rows than this are too small to read on a widget.
  static const int _maxBudgets = 6;

  /// Custom URI scheme the widget buttons launch the app with. The native
  /// layouts build the deep links below verbatim, so keep them in sync:
  ///   expense → `wallet://add?type=expense`
  ///   income  → `wallet://add?type=income`
  static const String _scheme = 'wallet';

  /// Channel the iOS `SceneDelegate` uses to hand widget-tap URLs to Flutter.
  /// `onUri` is invoked for taps while running; `getInitial` is pulled at
  /// startup for the URL that cold-launched the app.
  static const MethodChannel _iosChannel =
      MethodChannel('dev.merdan.wallet/widget');

  // Shared-storage keys read by the native widget layouts.
  static const String _kBalance = 'balance';
  static const String _kIncome = 'income';
  static const String _kExpense = 'expense';
  static const String _kBalanceNegative = 'balance_negative';
  static const String _kAddExpenseLabel = 'add_expense';
  static const String _kAddIncomeLabel = 'add_income';
  static const String _kZero = 'zero';
  static const String _kPeriodLabel = 'period_label';
  static const String _kPeriodEnd = 'period_end';
  static const String _kChartTitle = 'chart_title';
  static const String _kChartIncome = 'chart_income';
  static const String _kChartExpense = 'chart_expense';
  static const String _kChartEmpty = 'chart_empty';

  /// Followed by the name of the chart.
  static const String _kChartImage = 'chart_image_';
  static const String _kBudgetTitle = 'budget_title';
  static const String _kBudgetImage = 'budget_image';
  static const String _kBudgetEmpty = 'budget_empty';

  bool _initialized = false;

  /// The most recent tap awaiting navigation. Held until the navigator is
  /// mounted (cold launch) and onboarding is complete.
  Uri? _pendingUri;

  bool _syncing = false;
  bool _syncAgain = false;

  /// What the widgets last received, to skip pushing the same again.
  Object? _lastTotals;
  Object? _lastCharts;
  List<ChartSlice>? _lastSlices;
  Object? _lastBudgets;
  List<ChartSlice>? _lastBudgetSlices;

  /// Registers the app group, wires up tap handling, pushes an initial
  /// snapshot, and re-syncs whenever something the widgets show changes. Call
  /// once at startup.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await HomeWidget.setAppGroupId(_appGroupId);

    // Android: home_widget reports the launching/relaunching intent.
    HomeWidget.widgetClicked.listen(_handleUri);
    unawaited(HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleUri));

    // iOS: taps arrive over the custom scene channel instead.
    if (Platform.isIOS) {
      _iosChannel.setMethodCallHandler((call) async {
        if (call.method == 'onUri') {
          _handleUri(_tryParse(call.arguments));
        }
        return null;
      });
      unawaited(_consumeIosInitial());
    }

    for (final changes in <Stream<Object?>>[
      _bloc.stream,
      _categories.stream,
      _budgets.stream,
      _currency.stream,
      _hideAmounts.stream,
      _localization.stream,
      _weekStart.stream,
      _period.stream,
    ]) {
      changes.listen((_) => unawaited(sync()));
    }
    // Back in the app after midnight, "today" is another day. Kept for the
    // app's lifetime, like this service.
    AppLifecycleListener(onResume: () => unawaited(sync()));
    await sync();
  }

  /// Pushes what the native widgets show. Safe to call after any change;
  /// failures are swallowed so it never breaks the main flow. One run at a
  /// time: a change during one is picked up by another right after it, so an
  /// older chart can't land on top of a newer one.
  Future<void> sync() async {
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _pushTotals();
        await _pushCharts();
        await _pushBudgets();
      } while (_syncAgain);
    } finally {
      _syncing = false;
    }
  }

  /// The all-time balance, and the income and expense of the chosen period.
  Future<void> _pushTotals() async {
    final entries = _bloc.state.entries;
    final symbol = _currency.state;
    final hidden = _hideAmounts.state;
    final amountText = amountTextFor(symbol, hidden: hidden);
    final all = totalsIn(entries, null);
    final balance = all.income - all.expense;
    final period = _period.state.periodAround(
      DateTime.now(),
      firstWeekday: _weekStart.firstWeekday,
    );
    final totals = totalsIn(entries, period);

    // Most edits (a description, say) leave the totals alone; only push when
    // something the widget shows has changed.
    final shown = (
      balance,
      totals,
      symbol,
      hidden,
      _localization.state,
      _period.state,
      period
    );
    if (shown == _lastTotals) return;
    _lastTotals = shown;
    try {
      // In the app's own language, which can differ from the phone's.
      final l10n = _localizations();
      await _save({
        _kBalance: amountText(balance),
        _kIncome: amountText(totals.income),
        _kExpense: amountText(totals.expense),
        _kZero: amountText(0),
        _kPeriodLabel: widgetPeriodLabel(l10n, _period.state),
        _kPeriodEnd: _millis(period?.$2),
        _kAddExpenseLabel: l10n.addExpense,
        _kAddIncomeLabel: l10n.addIncome,
      });
      await HomeWidget.saveWidgetData<bool>(
        _kBalanceNegative,
        !hidden && balance < 0,
      );
      await _update(_balanceWidget);
    } on Object catch (error, stack) {
      _lastTotals = null;
      _failed(error, stack);
    }
  }

  /// The chart widgets: a month's income and expense, and its expenses by
  /// category as a picture drawn here, one per kind of chart. They name the
  /// month, so they stay true after it ends without the app being opened.
  Future<void> _pushCharts() async {
    final entries = _bloc.state.entries;
    final symbol = _currency.state;
    final hidden = _hideAmounts.state;
    final amountText = amountTextFor(symbol, hidden: hidden);
    final month = latestExpenseMonth(entries, DateTime.now());
    final totals = totalsIn(entries, month);
    final l10n = _localizations();
    final slices = chartSlices(
      categoryBreakdown(
        entries,
        type: CategoryType.expense,
        period: month,
        resolve: _categories.resolve,
        budgetFor: _budgets.budgetFor,
      ),
      l10n,
    );

    final shown = (totals, symbol, hidden, _localization.state, month);
    if (shown == _lastCharts && listEquals(slices, _lastSlices)) return;
    _lastCharts = shown;
    _lastSlices = slices;
    try {
      await _save({
        _kChartTitle: await _monthName(month.$1),
        _kChartIncome: amountText(totals.income),
        _kChartExpense: amountText(totals.expense),
        _kChartEmpty: l10n.noData,
      });
      for (final chart in CategoryChart.values) {
        await _savePicture(
          '$_kChartImage${chart.name}',
          slices.isEmpty
              ? null
              : await renderCategoryChart(
                  chart,
                  slices,
                  size: const Size(320, 160),
                ),
        );
        await _update(_chartWidgets[chart]!);
      }
    } on Object catch (error, stack) {
      _lastCharts = null;
      _failed(error, stack);
    }
  }

  /// The budget widget: how much of each budget this month has used, the
  /// overall one first, then the fullest.
  Future<void> _pushBudgets() async {
    final entries = _bloc.state.entries;
    final symbol = _currency.state;
    final hidden = _hideAmounts.state;
    final amountText = amountTextFor(symbol, hidden: hidden);
    final now = DateTime.now();
    final l10n = _localizations();
    final slices = <ChartSlice>[];
    for (final category in _categories.activeOf(CategoryType.expense)) {
      final limit = _budgets.budgetFor(category.uuid)?.limitCents ?? 0;
      if (limit <= 0) continue;
      final spent =
          spentThisMonth(entries, _categories.withChildren(category.uuid));
      slices.add(
        ChartSlice(
          label: category.displayName(l10n),
          color: budgetSliceColor(category, slices.length),
          cents: spent,
          limitCents: limit,
          note: l10n.budgetSpentOfLimit(
            amountText(spent),
            amountText(limit),
          ),
        ),
      );
    }
    slices.sort(
      (a, b) => (b.cents / b.limitCents!).compareTo(a.cents / a.limitCents!),
    );

    final overall = _budgets.overall?.limitCents ?? 0;
    if (overall > 0) {
      final spent = totalSpentThisMonth(entries);
      slices.insert(
        0,
        ChartSlice(
          label: l10n.overallBudget,
          color: const Color(0xFF2196F3),
          cents: spent,
          limitCents: overall,
          note: l10n.budgetSpentOfLimit(
            amountText(spent),
            amountText(overall),
          ),
        ),
      );
    }

    final shown = (symbol, hidden, _localization.state, now.year, now.month);
    if (shown == _lastBudgets && listEquals(slices, _lastBudgetSlices)) return;
    _lastBudgets = shown;
    _lastBudgetSlices = slices;
    try {
      await _save({
        _kBudgetTitle: '${l10n.budgets} · ${await _monthName(now)}',
        _kBudgetEmpty: l10n.budgetsSubtitle,
      });
      await _savePicture(
        _kBudgetImage,
        slices.isEmpty
            ? null
            : await renderBudgetStatus(
                slices.take(_maxBudgets).toList(),
                width: 320,
              ),
      );
      await _update(_budgetWidget);
    } on Object catch (error, stack) {
      _lastBudgets = null;
      _failed(error, stack);
    }
  }

  /// "August 2026" in the app's language.
  Future<String> _monthName(DateTime month) async {
    final locale = Locale(_localization.state.languageCode);
    // They bring the month names; right after a language change, or this
    // early, the app may not have loaded them yet.
    for (final delegate in <LocalizationsDelegate<Object?>>[
      GlobalMaterialLocalizations.delegate,
      TkMaterialLocalizations.delegate,
    ]) {
      if (delegate.isSupported(locale)) await delegate.load(locale);
    }
    return DateFormat.yMMMM(_localizations().localeName).format(month);
  }

  /// Saves a picture for the native side; null deletes the last one.
  static Future<void> _savePicture(String key, Uint8List? png) async {
    if (png == null) {
      await HomeWidget.saveWidgetData<String>(key, null);
    } else {
      await HomeWidget.saveFile(key, png, extension: 'png');
    }
  }

  /// Redraws the widgets named [name] (the iOS kind; on Android, the class
  /// `<name>Provider`). The class goes in full: by default the plugin looks
  /// for it under the app's id, which in a development build ends in `.dev`.
  static Future<void> _update(String name) => HomeWidget.updateWidget(
        qualifiedAndroidName: 'dev.merdan.wallet.${name}Provider',
        iOSName: name,
      );

  /// Never lets a widget problem bubble into business logic; the next change
  /// tries again.
  static void _failed(Object error, StackTrace stack) {
    log('Updating a home-screen widget failed: $error', stackTrace: stack);
    CrashReporter.report(error, stack, step: 'home-screen widget');
  }

  static Future<void> _save(Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      await HomeWidget.saveWidgetData<String>(key, value);
    }
  }

  /// When a period ends, for the native side: from then on it shows zeros
  /// instead of the past period's figures, until the app runs again. As text,
  /// since the platforms store a Dart int differently; empty for no end.
  static String _millis(DateTime? end) =>
      end == null ? '' : '${end.millisecondsSinceEpoch}';

  /// Pulls the URL that cold-launched the app from the iOS scene channel,
  /// retrying briefly because the `SceneDelegate` may not have created the
  /// channel yet when this runs during bootstrap.
  Future<void> _consumeIosInitial() async {
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        final initial = await _iosChannel.invokeMethod<String>('getInitial');
        if (initial != null) _handleUri(Uri.tryParse(initial));
        return;
      } on MissingPluginException {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      } catch (_) {
        return;
      }
    }
  }

  Uri? _tryParse(Object? value) => value is String ? Uri.tryParse(value) : null;

  /// Resolves [AppLocalizations] for the app's selected locale without a
  /// BuildContext. Falls back to English if that locale isn't supported, so a
  /// device-locale default never aborts the widget sync.
  AppLocalizations _localizations() {
    final locale = _localization.state;
    try {
      return lookupAppLocalizations(Locale(locale.languageCode));
    } catch (_) {
      return lookupAppLocalizations(const Locale('en'));
    }
  }

  /// Validates a widget deep link and queues it for navigation.
  void _handleUri(Uri? uri) {
    if (uri == null) return;
    if (uri.scheme != _scheme || uri.host != 'add') return;
    _pendingUri = uri;
    unawaited(_consumePending());
  }

  /// Opens the add dialog matching the queued tap. Waits for the navigator to
  /// mount (cold launch delivers the tap during bootstrap, before `runApp`
  /// builds the widget tree) and routes through the global [navigatorKey]
  /// because the tap is handled outside any widget's build context.
  Future<void> _consumePending() async {
    final uri = _pendingUri;
    if (uri == null) return;

    for (var i = 0; navigatorKey.currentState == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    // A widget on the home screen implies onboarding is done, but guard so we
    // never push the add dialog over the onboarding flow.
    if (!SingletonSharedPreference.loadOnboardingCompleted()) {
      _pendingUri = null;
      return;
    }

    // Superseded by a newer tap while we were waiting.
    if (!identical(_pendingUri, uri)) return;
    _pendingUri = null;

    final isMinus = uri.queryParameters['type'] != 'income';
    await navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => IncomeExpenseDialog(isMinus: isMinus),
        fullscreenDialog: true,
      ),
    );
  }
}

/// The name of a period of `WidgetPeriodCubit.options`.
String widgetPeriodLabel(AppLocalizations l10n, DateFilter period) =>
    switch (period) {
      DateFilter.day => l10n.today,
      DateFilter.week => l10n.thisWeek,
      DateFilter.month => l10n.thisMonth,
      DateFilter.year => l10n.thisYear,
      DateFilter.all || DateFilter.custom => l10n.allTime,
    };
