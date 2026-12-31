import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/app_lock_cubit.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/device_auth.dart';
import 'package:wallet/core/drive_auth.dart';
import 'package:wallet/core/drive_sync.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/core/theme_mode_cubit.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/core/widget_period_cubit.dart';
import 'package:wallet/core/widget_service.dart';
import 'package:wallet/counter/application/budget_alerts.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/cubit/counter_cubit.dart';
import 'package:wallet/counter/cubit/recurring_cubit.dart';
import 'package:wallet/counter/cubit/saved_filters_cubit.dart';
import 'package:wallet/counter/cubit/transaction_filter_cubit.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';
import 'package:wallet/home/application/category_chart_cubit.dart';
import 'package:wallet/home/application/daily_reminder_cubit.dart';
import 'package:wallet/home/application/notification_cubit.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/arb/app_localizations.dart';

/// The app's state objects, built once around an open [repository] and
/// handed to the widget tree by [provide]. The single place that knows how
/// they depend on one another; tests build a fresh set per test.
class AppDependencies {
  /// [deviceLocale] stands in for the phone's locale, [budgetNotifier] for
  /// the budget alert, [notifications] for the reminder plugin and
  /// [driveAuth] for Google sign-in, [receiptImages] for the photo folder
  /// and [deviceAuth] for the phone's screen lock, all for tests.
  AppDependencies(
    this.repository, {
    Locale Function()? deviceLocale,
    BudgetNotifier? budgetNotifier,
    NotificationService? notifications,
    DriveAuth? driveAuth,
    ReceiptImageStore? receiptImages,
    DeviceAuth? deviceAuth,
  }) {
    this.receiptImages = receiptImages ?? ReceiptImageStore();
    final notificationService = notifications ?? NotificationService();
    reminders = NotificationCubit(notificationService);
    currency = CurrencyCubit();
    localization =
        LocalizationCubit(deviceLanguage: deviceLocale?.call().languageCode);
    dailyReminder =
        DailyReminderCubit(notificationService, localization: localization);
    weekStart = WeekStartCubit(deviceLocale: deviceLocale);
    theme = ThemeModeCubit();
    hideAmounts = HideAmountsCubit();
    appLock = AppLockCubit(
      deviceAuth ??
          DeviceAuth(
            reason: () =>
                lookupAppLocalizations(localization.state).appLockReason,
          ),
    );
    widgetPeriod = WidgetPeriodCubit();
    categoryChart = CategoryChartCubit();
    categories = CounterCategoryCubit(repository);
    budgets = BudgetCubit(repository, categories);
    alerts = BudgetAlerts(
      budgets: budgets,
      categories: categories,
      localization: localization,
      currency: currency,
      hideAmounts: hideAmounts,
      notifier: budgetNotifier,
    );
    bloc = CounterBloc(
      repository: repository,
      categories: categories,
      alerts: alerts,
      receiptImages: this.receiptImages,
    );
    recurring = RecurringCubit(
      repository,
      transactions: bloc,
      categories: categories,
    );
    filter = TransactionFilterCubit(
      repository: repository,
      transactions: bloc,
      categories: categories,
      weekStart: weekStart,
      localization: localization,
    );
    savedFilters = SavedFiltersCubit(repository);
    drive = DriveSync(auth: driveAuth);
    backup = BackupService(
      bloc: bloc,
      categories: categories,
      budgets: budgets,
      recurring: recurring,
      currency: currency,
      drive: drive,
    );
    widgets = WidgetService(
      bloc: bloc,
      categories: categories,
      budgets: budgets,
      currency: currency,
      hideAmounts: hideAmounts,
      localization: localization,
      weekStart: weekStart,
      period: widgetPeriod,
    );
  }

  final CounterRepository repository;
  late final ReceiptImageStore receiptImages;
  late final CurrencyCubit currency;
  late final LocalizationCubit localization;
  late final WeekStartCubit weekStart;
  late final ThemeModeCubit theme;
  late final HideAmountsCubit hideAmounts;
  late final AppLockCubit appLock;
  late final WidgetPeriodCubit widgetPeriod;
  late final CategoryChartCubit categoryChart;
  late final CounterCategoryCubit categories;
  late final BudgetCubit budgets;
  late final BudgetAlerts alerts;
  late final CounterBloc bloc;
  late final RecurringCubit recurring;
  late final TransactionFilterCubit filter;
  late final SavedFiltersCubit savedFilters;
  late final DriveSync drive;
  late final BackupService backup;
  late final WidgetService widgets;
  late final NotificationCubit reminders;
  late final DailyReminderCubit dailyReminder;

  /// Makes every object above readable from [child] and its routes. Placed
  /// above `MaterialApp`, so pushed routes and dialogs see them too.
  Widget provide({required Widget child}) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repository),
        RepositoryProvider.value(value: backup),
        RepositoryProvider.value(value: drive),
        RepositoryProvider.value(value: widgets),
        RepositoryProvider.value(value: receiptImages),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: currency),
          BlocProvider.value(value: localization),
          BlocProvider.value(value: weekStart),
          BlocProvider.value(value: theme),
          BlocProvider.value(value: hideAmounts),
          BlocProvider.value(value: appLock),
          BlocProvider.value(value: widgetPeriod),
          BlocProvider.value(value: categoryChart),
          BlocProvider.value(value: categories),
          BlocProvider.value(value: budgets),
          BlocProvider.value(value: bloc),
          BlocProvider.value(value: recurring),
          BlocProvider.value(value: filter),
          BlocProvider.value(value: savedFilters),
          BlocProvider.value(value: reminders),
          BlocProvider.value(value: dailyReminder),
          BlocProvider(create: (_) => CounterCubit()),
        ],
        child: child,
      ),
    );
  }

  /// Closes the blocs and cubits, dependents first. The repository is left
  /// to its owner.
  Future<void> close() async {
    await savedFilters.close();
    await filter.close();
    await recurring.close();
    await bloc.close();
    await budgets.close();
    await categories.close();
    await weekStart.close();
    await theme.close();
    await hideAmounts.close();
    await appLock.close();
    await widgetPeriod.close();
    await categoryChart.close();
    await dailyReminder.close();
    await localization.close();
    await currency.close();
    await reminders.close();
  }
}
