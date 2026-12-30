import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;
// The database runs in a background isolate, which wraps its errors in this.
// ignore: experimental_member_use
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart' show GoogleSignInException;
import 'package:wallet/core/drive_client.dart';

/// Delivers one report. [error] is already the safe text of [describeError].
typedef CrashSender = Future<void> Function(
  String error,
  StackTrace? stack, {
  required String step,
  required bool fatal,
});

/// Sends crashes and swallowed failures to Firebase Crashlytics, without any
/// of the user's data.
///
/// An error's message is never sent, because it can quote what the user typed:
/// a failed database write lists the row's amount and description, a parse
/// error the text it choked on, a file error the path. A report holds only
/// the error's type and code ([describeError]), the stack trace and the name
/// of the step that failed. So don't call Crashlytics directly: its own
/// `recordFlutterError`, `log` and `setCustomKey` send whatever they are given.
class CrashReporter {
  CrashReporter._();

  static CrashSender? _sender;

  /// Replaces Crashlytics, so tests can see what would be sent.
  @visibleForTesting
  // A setter alone: nothing should read it back.
  // ignore: avoid_setters_without_getters
  static set sender(CrashSender? sender) => _sender = sender;

  /// Starts reporting. No network or platform call, so it may run before the
  /// first frame, once Firebase is initialized. Debug builds report nothing.
  static void attach() {
    if (kDebugMode) return;
    final crashlytics = FirebaseCrashlytics.instance;
    _sender = (error, stack, {required step, required fatal}) =>
        crashlytics.recordError(
          error,
          stack,
          reason: step,
          fatal: fatal,
          printDetails: false,
        );
  }

  /// Turns native crash collection on, or off in debug builds.
  static Future<void> init() =>
      FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);

  /// Reports [error]. [step] names what failed; it is sent as is, so it must
  /// be a fixed text. Never throws, and does nothing before [attach].
  static void report(
    Object error,
    StackTrace? stack, {
    required String step,
    bool fatal = false,
  }) {
    final sender = _sender;
    if (sender == null || _isExpected(error)) return;
    unawaited(_send(sender, error, stack, step: step, fatal: fatal));
  }

  static Future<void> _send(
    CrashSender sender,
    Object error,
    StackTrace? stack, {
    required String step,
    required bool fatal,
  }) async {
    // Caught here: thrown on, it would come back as another uncaught error to
    // report, and so on.
    try {
      await sender(describeError(error), stack, step: step, fatal: fatal);
    } on Object catch (error, stack) {
      log('Sending a crash report failed: $error', stackTrace: stack);
    }
  }

  /// Being offline or signed out of Drive is not a fault in the app.
  static bool _isExpected(Object error) =>
      error is DriveException &&
      (error.statusCode == null || error.statusCode == 401);
}

/// What a report may say about [error]: its type, and its code when it has
/// one. Never its message; see [CrashReporter].
String describeError(Object error) {
  // Drift wraps the error that matters.
  final cause = switch (error) {
    DriftRemoteException(:final remoteCause) => remoteCause,
    DriftWrappedException(:final cause?) => cause,
    CouldNotRollBackException(:final cause) => cause,
    _ => null,
  };
  if (cause != null) return describeError(cause);

  final code = switch (error) {
    SqliteException(:final extendedResultCode) => '$extendedResultCode',
    DriveException(:final statusCode) => statusCode?.toString(),
    FileSystemException(:final osError) => osError?.errorCode.toString(),
    GoogleSignInException(:final code) => code.name,
    PlatformException(:final code) => _identifier(code),
    FirebaseException(:final code) => _identifier(code),
    _ => null,
  };
  return code == null ? '${error.runtimeType}' : '${error.runtimeType}($code)';
}

/// [code] if it looks like one. Plugins may put any text there.
String? _identifier(String code) =>
    RegExp(r'^[A-Za-z][A-Za-z0-9_\-]{0,59}$').hasMatch(code) ? code : null;
