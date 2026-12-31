import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wallet/core/backup_password_store.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/drive_client.dart';
import 'package:wallet/core/drive_sync.dart';
import 'package:wallet/core/durable_backup_channel.dart';
import 'package:wallet/core/office_encryption.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/cubit/recurring_cubit.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

/// Opt-in automatic backups.
///
/// When enabled, a complete snapshot is written on app open and close (wired in
/// `bootstrap.dart` and the root lifecycle observer) to two places:
///  * a **private** copy under the app support dir, used by "restore latest";
///  * a **durable** copy that survives uninstall — `Download/Gapjyk/` on
///    Android (via [DurableBackupChannel]), the Files-exposed Documents dir on
///    iOS.
///
/// Files are named `gapjyk-backup-YYYY-MM-DD.xlsx`, so same-day writes
/// overwrite and only [_retain] days are kept. The workbook is produced by the
/// same [encodeBackup] used for manual export, from the live state.
///
/// With Google Drive sync on ([DriveSync]), each of these backups is also
/// uploaded to the user's own Drive, independently of the local copies.
///
/// With a backup password set, every backup (automatic and manual) is
/// password-protected the way Excel does it, so it still opens in a
/// spreadsheet app, after asking for the password.
class BackupService {
  BackupService({
    required CounterBloc bloc,
    required CounterCategoryCubit categories,
    required BudgetCubit budgets,
    required RecurringCubit recurring,
    required CurrencyCubit currency,
    BackupPasswordStore? passwords,
    DriveSync? drive,
  })  : _bloc = bloc,
        _drive = drive ?? DriveSync(),
        _categories = categories,
        _budgets = budgets,
        _recurring = recurring,
        _currency = currency,
        _passwords = passwords ?? BackupPasswordStore() {
    _passwordLoaded = _passwords.read().then((value) {
      _password = value;
      encrypting.value = value != null;
    });
  }

  final CounterBloc _bloc;
  final CounterCategoryCubit _categories;
  final BudgetCubit _budgets;
  final RecurringCubit _recurring;
  final CurrencyCubit _currency;
  final BackupPasswordStore _passwords;
  final DriveSync _drive;

  /// Read from secure storage once, at startup.
  late final Future<void> _passwordLoaded;
  String? _password;

  /// Whether backups are password-protected.
  final ValueNotifier<bool> encrypting = ValueNotifier(false);

  /// Sets the backup password, or with null stops protecting backups.
  /// Backups already written keep the password they were made with.
  Future<void> setPassword(String? password) async {
    await _passwordLoaded;
    await _passwords.write(password);
    _password = password;
    encrypting.value = password != null;
  }

  /// How many dated backups to keep in each location.
  static const int _retain = 14;

  static const String _prefix = 'gapjyk-backup-';

  bool get _driveOn => _drive.enabled;
  static const String _suffix = '.xlsx';

  bool _inProgress = false;

  bool get enabled => SingletonSharedPreference.loadAutoBackupEnabled();

  DateTime? get lastBackupAt =>
      SingletonSharedPreference.loadLastAutoBackupAt();

  /// Turns automatic backup on or off. Enabling triggers an immediate backup so
  /// the user has one straight away and can see it land.
  ///
  /// Enabling is also when storage permission is requested (Android 6–9
  /// only), since the user just asked for backups. If it's denied, backups
  /// still run and keep the private copy; the durable write fails and is
  /// logged.
  Future<void> setEnabled({required bool value}) async {
    await SingletonSharedPreference.setAutoBackupEnabled(value: value);
    if (value) {
      try {
        await requestDurableAccess();
      } on Object catch (error, stack) {
        log('Storage permission request failed: $error', stackTrace: stack);
      }
      await backupNow();
    }
  }

  /// Requests what the durable copy needs: storage permission on Android
  /// 6–9, nothing elsewhere. Replaceable so tests can observe the call, which
  /// the host platform never reaches.
  @visibleForTesting
  Future<void> Function() requestDurableAccess = () async {
    if (Platform.isAndroid) {
      await DurableBackupChannel.ensureStoragePermission();
    }
  };

  /// Writes a snapshot to both local locations when automatic backup is on,
  /// and uploads it to Google Drive when Drive sync is on. No-op when both
  /// are off or when there is nothing worth backing up (no transactions) —
  /// the latter guard stops an emptied session from overwriting a good
  /// same-day backup. Never throws: backup is best-effort and must not
  /// disrupt app open/close.
  Future<void> backupNow() async {
    if ((!enabled && !_driveOn) || _inProgress) return;
    final entries = _bloc.state.entries;
    if (entries.isEmpty) return;

    _inProgress = true;
    try {
      final bytes = await encodeForExport();
      final fileName = '$_prefix${_dateStamp(DateTime.now())}$_suffix';

      if (_driveOn) {
        // Separate from the local copies: one failing leaves the other.
        try {
          await _drive.upload(
            fileName,
            bytes,
            prefix: _prefix,
            retain: _retain,
          );
        } on Object catch (error, stack) {
          log('Drive upload failed: $error', stackTrace: stack);
          CrashReporter.report(error, stack, step: 'Drive upload');
        }
      }
      if (!enabled) return;

      // The private copy is what "restore latest" reads, so it alone marks a
      // successful backup. The durable copy is attempted separately: when it
      // failed (e.g. Downloads unwritable) the private copy was already saved
      // but the "last backup" time went stale.
      await _writePrivate(fileName, bytes);
      await SingletonSharedPreference.setLastAutoBackupAt(DateTime.now());

      try {
        await writeDurable(fileName, bytes);
      } on Object catch (error, stack) {
        log('Durable backup copy failed: $error', stackTrace: stack);
        CrashReporter.report(error, stack, step: 'durable backup');
      }
    } on Object catch (error, stack) {
      log('Automatic backup failed: $error', stackTrace: stack);
      CrashReporter.report(error, stack, step: 'automatic backup');
    } finally {
      _inProgress = false;
    }
  }

  /// The live state as backup workbook bytes: entries, categories, budgets,
  /// recurring rules, delete markers and the currency. Shared by automatic
  /// and manual backups.
  List<int> encodeCurrent() => encodeBackup(
        currency: _currency.state,
        categories: _categories.state,
        budgets: _budgets.state,
        recurring: _recurring.state,
        entries: _bloc.state.entries,
        deletions: _bloc.deletions,
      );

  /// The live state as the bytes of a backup file: the [encodeCurrent]
  /// workbook, password-protected when a backup password is set. The
  /// protection is slow on purpose (it makes guessing slow), so it runs in
  /// another isolate.
  Future<Uint8List> encodeForExport() async {
    final bytes = Uint8List.fromList(encodeCurrent());
    await _passwordLoaded;
    final password = _password;
    if (password == null) return bytes;
    return Isolate.run(() => encryptOfficeFile(bytes, password));
  }

  /// Reads the backup file [bytes]. A password-protected file is opened
  /// with [password], else with the backup password set here. Throws
  /// [BackupPasswordNeeded] when neither opens it (so the caller can ask),
  /// [UnsupportedEncryptionException] for protection this app can't open,
  /// and any other error for a file that isn't a backup.
  Future<BackupData> decode(Uint8List bytes, {String? password}) async {
    if (!isEncryptedOfficeFile(bytes)) return decodeBackup(bytes);
    await _passwordLoaded;
    final key = password ?? _password;
    if (key == null) throw const BackupPasswordNeeded(wrongPassword: false);
    try {
      final plain = await Isolate.run(() => decryptOfficeFile(bytes, key));
      return decodeBackup(plain);
    } on WrongPasswordException {
      // A typed password was wrong; the stored one just doesn't fit this
      // file, which is no mistake of the user's.
      throw BackupPasswordNeeded(wrongPassword: password != null);
    }
  }

  /// Applies a decoded [backup] to the live state. With [replace], the app's
  /// entries, categories and budgets become exactly the backup's; otherwise
  /// the backup is merged in, the most recent change to each record winning,
  /// a deletion included. The currency is left to the caller to confirm.
  void restore(BackupData backup, {required bool replace}) {
    final categories = _categories;
    final budgets = _budgets;
    if (replace) {
      categories.replaceAll(backup.categories);
      budgets
        ..replaceAll(backup.budgets)
        ..pruneOrphans();
    } else {
      // Categories and budgets first so transactions and their category
      // references land against an up-to-date set. A backup category that
      // is a twin of a local one (e.g. a default seeded by a fresh install)
      // is redirected to it: its entries and budget follow, rather than
      // adding a duplicate.
      categories.restoreBackup(backup.categories);
      budgets.restoreBackup(backup.budgets);
    }
    _bloc.add(
      RestoreBackUp(
        list: backup.entries,
        deletions: backup.deletions,
        replace: replace,
      ),
    );
    // Last, as it adds what is due to the restored entries. A file from
    // before there were rules says nothing about them: ours stay.
    final recurring = backup.recurring;
    if (recurring != null) {
      unawaited(
        replace
            ? _recurring.replaceAll(recurring)
            : _recurring.restoreBackup(recurring),
      );
    }
  }

  /// The most recent private backup file, or null when none exists. Used by
  /// the Settings "restore latest automatic backup" action; [decode] reads
  /// it.
  Future<Uint8List?> latestPrivateBackup() async {
    try {
      final dir = await _privateDir();
      final files = _datedBackups(dir);
      if (files.isEmpty) return null;
      return await files.first.readAsBytes();
    } on Object catch (error, stack) {
      log('Reading latest backup failed: $error', stackTrace: stack);
      CrashReporter.report(error, stack, step: 'reading latest backup');
      return null;
    }
  }

  /// The backups in the user's Google Drive, newest first; signs in first
  /// when needed. Throws when Drive is unreachable.
  Future<List<DriveBackupFile>> driveBackups() => _drive.backups(_prefix);

  Future<Uint8List> downloadDriveBackup(DriveBackupFile file) =>
      _drive.download(file);

  Future<void> _writePrivate(String fileName, Uint8List bytes) async {
    final dir = await _privateDir();
    await File('${dir.path}/$fileName').writeAsBytes(bytes);
    _pruneDir(dir);
  }

  /// Writes the durable (survives-uninstall) copy. Replaceable so tests can
  /// simulate a failure, which the host platform otherwise never reaches.
  @visibleForTesting
  late Future<void> Function(String fileName, Uint8List bytes) writeDurable =
      _writeDurable;

  Future<void> _writeDurable(String fileName, Uint8List bytes) async {
    if (Platform.isAndroid) {
      await DurableBackupChannel.writeDownload(fileName, bytes);
      await DurableBackupChannel.pruneDownloads(_retain);
      return;
    }
    if (Platform.isIOS) {
      // Documents is exposed in the Files app (see Info.plist), so this copy is
      // user-accessible and survives app updates.
      final dir = await getApplicationDocumentsDirectory();
      await File('${dir.path}/$fileName').writeAsBytes(bytes);
      _pruneDir(dir);
    }
  }

  Future<Directory> _privateDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/backups');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Dated backup files in [dir], newest first. Names are date-based, so a
  /// lexical-descending sort is chronological.
  List<File> _datedBackups(Directory dir) {
    if (!dir.existsSync()) return const [];
    final files = dir.listSync().whereType<File>().where((f) {
      final name = f.uri.pathSegments.last;
      return name.startsWith(_prefix) && name.endsWith(_suffix);
    }).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  void _pruneDir(Directory dir) {
    final files = _datedBackups(dir);
    for (final file in files.skip(_retain)) {
      try {
        file.deleteSync();
      } on Object {
        // Best-effort cleanup; a file we can't delete isn't fatal.
      }
    }
  }

  String _dateStamp(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }
}

/// A password-protected backup that the given (or stored) password does not
/// open. [wrongPassword] tells a mistyped password from none given yet.
class BackupPasswordNeeded implements Exception {
  const BackupPasswordNeeded({required this.wrongPassword});

  final bool wrongPassword;
}
