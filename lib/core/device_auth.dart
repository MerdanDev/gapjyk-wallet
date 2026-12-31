import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';
import 'package:wallet/core/crash_reporter.dart';

enum DeviceAuthResult {
  confirmed,

  /// Canceled, timed out, or too many wrong tries.
  refused,

  /// The phone has no screen lock to ask for.
  noScreenLock,
}

/// Asks for the phone's own screen lock: a fingerprint or face where set up,
/// or its PIN, pattern or password. The app never sees or keeps any of them.
class DeviceAuth {
  DeviceAuth({required String Function() reason, LocalAuthentication? plugin})
      : _reason = reason,
        _plugin = plugin ?? LocalAuthentication();

  /// Shown in the system's prompt, in the app's language.
  final String Function() _reason;
  final LocalAuthentication _plugin;

  static const _channel = MethodChannel('dev.merdan.wallet/privacy');

  Future<DeviceAuthResult> confirm() async {
    try {
      final ok = await _plugin.authenticate(
        localizedReason: _reason(),
        // Android's defaults are English; the reason says it all.
        authMessages: const [
          AndroidAuthMessages(signInTitle: 'Gapjyk', signInHint: ''),
          IOSAuthMessages(),
        ],
        // A recognized face is enough, without a tap to confirm it.
        sensitiveTransaction: false,
      );
      return ok ? DeviceAuthResult.confirmed : DeviceAuthResult.refused;
    } on LocalAuthException catch (error, stack) {
      switch (error.code) {
        case LocalAuthExceptionCode.noCredentialsSet:
          return DeviceAuthResult.noScreenLock;
        case LocalAuthExceptionCode.uiUnavailable:
        case LocalAuthExceptionCode.deviceError:
        case LocalAuthExceptionCode.unknownError:
          CrashReporter.report(error, stack, step: 'app lock');
        // The rest is the user, or the system on their behalf.
        // ignore: no_default_cases
        default:
      }
      return DeviceAuthResult.refused;
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'app lock');
      return DeviceAuthResult.refused;
    }
  }

  /// Keeps the app's content out of Android's recent-apps list. Before
  /// Android 13 that also blocks screenshots. iOS is covered in Flutter.
  Future<void> hideFromRecents({required bool hide}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('hideFromRecents', hide);
    } on MissingPluginException {
      // No Android activity, as in tests.
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'hide from recents');
    }
  }

  /// Puts the app in the background, as back does on its first screen.
  Future<void> leaveApp() => SystemNavigator.pop();
}
