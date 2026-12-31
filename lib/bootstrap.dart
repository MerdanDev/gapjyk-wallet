import 'dart:async';
import 'dart:developer';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/analytics_service.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/database_error_app.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/core/push_notification_service.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/cubit/recurring_cubit.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/firebase_options.dart';

class AppBlocObserver extends BlocObserver {
  const AppBlocObserver();

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    log('onChange(${bloc.runtimeType}, $change)');
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    log('onError(${bloc.runtimeType}, $error, $stackTrace)');
    super.onError(bloc, error, stackTrace);
  }
}

Future<void> bootstrap(
  FutureOr<Widget> Function() builder, {
  FutureOr<void> Function(CounterRepository repository)? onPrefsReady,
}) async {
  FlutterError.onError = (details) {
    log(details.exceptionAsString(), stackTrace: details.stack);
    // Silent ones are failures Flutter expects, such as an image not loading.
    if (details.silent) return;
    CrashReporter.report(
      details.exception,
      details.stack,
      step: details.library ?? 'Flutter',
      fatal: true,
    );
  };
  WidgetsFlutterBinding.ensureInitialized();
  // Everything uncaught outside the framework, including a database that
  // fails to open below.
  PlatformDispatcher.instance.onError = (error, stack) {
    log('Uncaught error: $error', stackTrace: stack);
    CrashReporter.report(error, stack, step: 'uncaught', fatal: true);
    return true;
  };

  // Firebase core is the only external init that must run before the first
  // frame: the root App reads AnalyticsService.observer while building. Guarded
  // and time-boxed so a failed/slow init degrades analytics + push instead of
  // stranding the app on the splash screen (see the getToken() hang this
  // pattern was hardened against).
  await _guard('Firebase.initializeApp', () async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    CrashReporter.attach();
    AnalyticsService.attach();
  });

  Bloc.observer = const AppBlocObserver();

  // Required before runApp: App.build reads onboarding/currency from here.
  final pref = await SharedPreferences.getInstance();
  SingletonSharedPreference.init(pref);

  await _start(builder, onPrefsReady: onPrefsReady);
}

/// Opens the data and shows the app, or a way to try again.
Future<void> _start(
  FutureOr<Widget> Function() builder, {
  FutureOr<void> Function(CounterRepository repository)? onPrefsReady,
}) async {
  // Also before runApp: the blocs and cubits read their initial lists from
  // it synchronously. Local I/O only (open, and on the first launch after
  // the upgrade a one-time copy of the JSON store), so not time-boxed like
  // the network-bound steps; a failure before that copy falls back to
  // SharedPreferences inside open.
  final CounterRepository repository;
  try {
    repository = await CounterRepository.open();
  } on Object catch (error, stack) {
    // Without this the app would stay on the splash screen. Nothing else
    // runs, so no backup of an empty app replaces a good one.
    log('Opening the database failed: $error', stackTrace: stack);
    CrashReporter.report(error, stack, step: 'open database', fatal: true);
    runApp(
      DatabaseErrorApp(
        onRetry: () => _start(builder, onPrefsReady: onPrefsReady),
      ),
    );
    return;
  }

  // Optional hook (dev flavor only) to prime storage before the blocs and
  // cubits read their initial state — e.g. seeding demo data.
  if (onPrefsReady != null) {
    await onPrefsReady(repository);
  }

  // Add cross-flavor configuration here

  final dependencies = AppDependencies(repository);
  runApp(dependencies.provide(child: await builder()));

  // Everything below is off the first-frame critical path. Fired after runApp
  // and individually guarded + timed out, so a slow or throwing plugin can
  // never block startup — the app is already on screen.
  unawaited(_initInBackground(dependencies));
}

/// Runs the non-essential startup work once the UI is already up. Each step is
/// isolated by [_guard] so one failure neither aborts the rest nor surfaces to
/// the user.
Future<void> _initInBackground(AppDependencies dependencies) async {
  // First, so the widgets and the backup below include what has come due.
  await _guard('RecurringCubit.postDue', dependencies.recurring.postDue);
  WidgetsBinding.instance
      .addObserver(_RecurringLifecycleObserver(dependencies.recurring));

  await _guard('timezones', () async => tz.initializeTimeZones());

  await _guard('CrashReporter.init', CrashReporter.init);

  // Anonymous usage analytics (DAU/WAU/MAU) — no user is identified.
  await _guard('AnalyticsService.init', AnalyticsService.init);

  final notificationService = NotificationService();
  await _guard(
    'NotificationService.init',
    notificationService.initNotification,
  );
  await _guard('DailyReminderCubit.start', dependencies.dailyReminder.start);
  // Wire FCM up after the local plugin so its Android channels already exist
  // and foreground pushes can be rendered through the same plugin.
  await _guard(
    'PushNotificationService.init',
    () => PushNotificationService(notificationService).init(),
  );

  // Bridge balance/income/expense to the home-screen widget and start
  // listening for its button taps.
  await _guard('WidgetService.init', dependencies.widgets.init);

  // Automatic backup: register the on-close trigger, then take the on-open
  // snapshot. Both no-op unless the user enabled the feature.
  final backup = dependencies.backup;
  WidgetsBinding.instance.addObserver(_BackupLifecycleObserver(backup));
  await _guard('BackupService.backupNow(open)', backup.backupNow);
}

/// Fires an automatic backup when the app is sent to the background, pairing
/// with the on-open snapshot above to give the on-open / on-close cadence the
/// backup feature promises.
class _BackupLifecycleObserver extends WidgetsBindingObserver {
  _BackupLifecycleObserver(this._backup);

  final BackupService _backup;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_backup.backupNow());
    }
  }
}

/// Adds what came due while the app was in the background.
class _RecurringLifecycleObserver extends WidgetsBindingObserver {
  _RecurringLifecycleObserver(this._recurring);

  final RecurringCubit _recurring;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_recurring.postDue());
  }
}

/// Runs [task] with a timeout, swallowing and logging any error so a single
/// misbehaving startup step cannot hang or crash bootstrap. [label] identifies
/// the step in logs.
Future<void> _guard(
  String label,
  FutureOr<void> Function() task, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  try {
    await Future<void>.sync(task).timeout(timeout);
  } on Object catch (error, stack) {
    log(
      'bootstrap step "$label" failed (continuing): $error',
      stackTrace: stack,
    );
    // A timeout is mostly the user taking their time over a permission dialog.
    if (error is! TimeoutException) {
      CrashReporter.report(error, stack, step: label);
    }
  }
}
