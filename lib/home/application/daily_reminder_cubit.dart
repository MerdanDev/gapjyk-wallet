import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/arb/app_localizations.dart';

/// Whether the daily reminder is on, and when it comes. The time is kept
/// while it is off.
typedef DailyReminder = ({bool on, TimeOfDay time});

/// One notification a day to record the day's spending, off by default.
class DailyReminderCubit extends Cubit<DailyReminder> {
  DailyReminderCubit(this._service, {required LocalizationCubit localization})
      : _localization = localization,
        super(_load());

  static const defaultTime = TimeOfDay(hour: 20, minute: 0);

  /// Far from the ids of the user's own reminders, which count up from 1.
  static const notificationId = 0x7ffffffe;

  final NotificationService _service;
  final LocalizationCubit _localization;
  StreamSubscription<Object?>? _localizationSubscription;
  AppLifecycleListener? _lifecycle;

  static DailyReminder _load() {
    final minutes = SingletonSharedPreference.loadDailyReminderMinutes();
    return (
      on: SingletonSharedPreference.loadDailyReminderOn(),
      time: minutes == null
          ? defaultTime
          : TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60),
    );
  }

  /// Keeps the scheduled notification right from now on: in the app's
  /// language, and at the chosen time on this phone's clock. It repeats at a
  /// fixed UTC time, so a trip or a change to summer time moves it until the
  /// app is next opened. Call once the plugin is set up.
  Future<void> start() async {
    _localizationSubscription ??=
        _localization.stream.listen((_) => unawaited(_refresh()));
    _lifecycle ??= AppLifecycleListener(onResume: () => unawaited(_refresh()));
    await _refresh();
  }

  Future<void> _refresh() async {
    if (state.on) await _schedule(state.time);
  }

  /// Returns false, changing nothing, when notifications are not allowed or
  /// it could not be scheduled.
  Future<bool> turnOn() async {
    try {
      if (!await _service.requestPermissions()) return false;
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'notification permission');
      return false;
    }
    if (!await _schedule(state.time)) return false;
    await _set((on: true, time: state.time));
    return true;
  }

  Future<void> turnOff() async {
    await _set((on: false, time: state.time));
    try {
      await _service.deleteNotification(notificationId);
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'cancel daily reminder');
    }
  }

  Future<void> changeTime(TimeOfDay time) async {
    await _set((on: state.on, time: time));
    await _refresh();
  }

  Future<void> _set(DailyReminder value) async {
    emit(value);
    await SingletonSharedPreference.setDailyReminder(
      on: value.on,
      minutes: value.time.hour * 60 + value.time.minute,
    );
  }

  Future<bool> _schedule(TimeOfDay time) async {
    try {
      final l10n = lookupAppLocalizations(_localization.state);
      await _service.scheduleDaily(
        id: notificationId,
        hour: time.hour,
        minute: time.minute,
        title: l10n.dailyReminderTitle,
        body: l10n.dailyReminderBody,
      );
      return true;
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'schedule daily reminder');
      return false;
    }
  }

  @override
  Future<void> close() async {
    _lifecycle?.dispose();
    await _localizationSubscription?.cancel();
    return super.close();
  }
}
