import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:wallet/core/device_auth.dart';
import 'package:wallet/core/shared_preference.dart';

class AppLockState extends Equatable {
  const AppLockState({
    required this.enabled,
    required this.locked,
    this.covered = false,
  });

  final bool enabled;
  final bool locked;

  /// On iOS, while the app is not in front: the system photographs it then
  /// for the app switcher.
  final bool covered;

  @override
  List<Object?> get props => [enabled, locked, covered];
}

/// The optional app lock: asks for the phone's screen lock when the app
/// starts, and when it returns after more than [grace] away.
///
/// Built before `MaterialApp`, so it hears the back button first and can
/// keep it from closing screens behind the lock.
class AppLockCubit extends Cubit<AppLockState> with WidgetsBindingObserver {
  AppLockCubit(this._auth, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(_initial()) {
    WidgetsBinding.instance.addObserver(this);
    if (state.enabled) unawaited(_auth.hideFromRecents(hide: true));
  }

  static AppLockState _initial() {
    final enabled = SingletonSharedPreference.loadAppLock();
    return AppLockState(enabled: enabled, locked: enabled);
  }

  /// Long enough to photograph a receipt or pick a backup file.
  static const grace = Duration(minutes: 1);

  final DeviceAuth _auth;
  final DateTime Function() _now;

  bool _asking = false;
  DateTime? _leftAt;

  /// Whether coming back should ask by itself. Not when it was the system's
  /// prompt that covered the app, or canceling it would bring it up again.
  bool _askOnReturn = false;

  /// Asks for the screen lock, and opens the app when it is given. A phone
  /// whose screen lock was removed has nothing to ask for, and opens: the
  /// alternative is shutting the user out of their own data.
  Future<void> unlock() async {
    if (!state.locked) return;
    final result = await _ask();
    if (result == null || result == DeviceAuthResult.refused || isClosed) {
      return;
    }
    _emit(locked: false);
  }

  /// Turns the lock on or off, once the user has passed it. Null when
  /// another prompt is already up.
  Future<DeviceAuthResult?> setEnabled({required bool value}) async {
    if (value == state.enabled) return DeviceAuthResult.confirmed;
    final result = await _ask();
    final allowed = result == DeviceAuthResult.confirmed ||
        (!value && result == DeviceAuthResult.noScreenLock);
    if (!allowed || isClosed) return result;
    await SingletonSharedPreference.setAppLock(value: value);
    await _auth.hideFromRecents(hide: value);
    if (!isClosed) _emit(enabled: value, locked: false);
    return result;
  }

  Future<DeviceAuthResult?> _ask() async {
    if (_asking) return null;
    _asking = true;
    var result = DeviceAuthResult.refused;
    try {
      return result = await _auth.confirm();
    } finally {
      _asking = false;
      if (result != DeviceAuthResult.refused) {
        _leftAt = null;
        _askOnReturn = false;
      } else if (WidgetsBinding.instance.lifecycleState ==
          AppLifecycleState.resumed) {
        // Returned while the prompt was up.
        _returned();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _emit(
        covered: this.state.enabled && state != AppLifecycleState.resumed,
      );
    }
    if (state == AppLifecycleState.paused) {
      _leftAt ??= _now();
      if (!_asking) _askOnReturn = true;
    } else if (state == AppLifecycleState.resumed && !_asking) {
      _returned();
    }
  }

  void _returned() {
    final leftAt = _leftAt;
    final ask = _askOnReturn;
    _leftAt = null;
    _askOnReturn = false;
    if (isClosed || !state.enabled || leftAt == null) return;
    final away = _now().difference(leftAt);
    // Negative when the clock was set back meanwhile.
    if (!state.locked && !away.isNegative && away < grace) return;
    _emit(locked: true);
    if (ask) unawaited(unlock());
  }

  /// Behind the lock, back leaves the app instead of closing what is open.
  @override
  Future<bool> didPopRoute() async {
    if (!state.locked) return false;
    await _auth.leaveApp();
    return true;
  }

  void _emit({bool? enabled, bool? locked, bool? covered}) => emit(
        AppLockState(
          enabled: enabled ?? state.enabled,
          locked: locked ?? state.locked,
          covered: covered ?? state.covered,
        ),
      );

  @override
  Future<void> close() {
    WidgetsBinding.instance.removeObserver(this);
    return super.close();
  }
}
