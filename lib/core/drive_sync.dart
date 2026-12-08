import 'dart:developer';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:wallet/core/drive_auth.dart';
import 'package:wallet/core/drive_client.dart';
import 'package:wallet/core/shared_preference.dart';

/// Optional sync to the user's own Google Drive: the same backup the app
/// writes on open and close is also uploaded to a "Gapjyk" folder there
/// (see `BackupService.backupNow`). Only ever the signed-in user's Drive;
/// the app has no storage of its own.
class DriveSync {
  DriveSync({DriveAuth? auth, http.Client? httpClient})
      : _auth = auth ?? GoogleDriveAuth() {
    _client = DriveClient(auth: _auth, httpClient: httpClient);
  }

  final DriveAuth _auth;
  late final DriveClient _client;

  bool get enabled => SingletonSharedPreference.loadDriveSyncEnabled();

  /// The Google account backups go to, for display.
  String? get account => SingletonSharedPreference.loadDriveAccount();

  DateTime? get lastUploadAt =>
      SingletonSharedPreference.loadLastDriveUploadAt();

  /// Signs the user in, asks for Drive access and turns sync on. Throws
  /// [DriveSignInCanceled] when they back out.
  Future<void> turnOn() async {
    final email = await _auth.connect();
    await SingletonSharedPreference.setDriveAccount(email);
    await SingletonSharedPreference.setDriveSyncEnabled(value: true);
  }

  /// Turns sync off and withdraws the app's Drive access. Backups already in
  /// Drive stay there.
  Future<void> turnOff() async {
    await SingletonSharedPreference.setDriveSyncEnabled(value: false);
    await SingletonSharedPreference.clearDriveAccount();
    try {
      await _auth.disconnect();
    } on Object catch (error, stack) {
      log('Google sign-out failed: $error', stackTrace: stack);
    }
  }

  /// Uploads a backup when sync is on, then trashes all but the newest
  /// [retain] backups whose names start with [prefix]. Throws on failure.
  Future<void> upload(
    String fileName,
    Uint8List bytes, {
    required String prefix,
    required int retain,
  }) async {
    if (!enabled) return;
    await _client.upload(fileName, bytes);
    await SingletonSharedPreference.setLastDriveUploadAt(DateTime.now());
    await _client.prune(prefix, retain);
  }

  /// The backups in the user's Drive, newest first. Signs in first when
  /// needed (restoring after a reinstall), without turning sync on.
  Future<List<DriveBackupFile>> backups(String prefix) async {
    if (await _auth.accessToken() == null) await _auth.connect();
    return _client.list(prefix);
  }

  Future<Uint8List> download(DriveBackupFile file) => _client.download(file.id);
}
