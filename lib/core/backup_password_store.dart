import 'dart:developer';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:wallet/core/crash_reporter.dart';

/// Keeps the backup password in the platform's secure storage (Keystore on
/// Android, Keychain on iOS), never in SharedPreferences, which Android's
/// own device backup uploads.
class BackupPasswordStore {
  BackupPasswordStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'backupPassword';

  /// The password, or null when none is set or it can't be read (secure
  /// storage does not move to a new phone with the rest of the data).
  Future<String?> read() async {
    try {
      final value = await _storage.read(key: _key);
      return (value == null || value.isEmpty) ? null : value;
    } on Object catch (error, stack) {
      log('Reading the backup password failed: $error', stackTrace: stack);
      CrashReporter.report(error, stack, step: 'reading backup password');
      return null;
    }
  }

  /// Sets the password; null removes it.
  Future<void> write(String? password) => password == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: password);
}
