import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/drive_auth.dart';
import 'package:wallet/core/drive_client.dart';
import 'package:wallet/core/office_encryption.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/l10n/l10n.dart';

/// Restoring a backup, shared by Settings and onboarding so both behave the
/// same: pick or find the file, unlock it if it is password-protected, ask
/// Replace or Merge, apply it, and offer the backup's currency.

/// Lets the user pick a backup file and restores it. True when restored.
Future<bool> restoreBackupFromFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failedMessage = context.l10n.restoreFailed;

  // Accept the current `.xlsx` workbook and legacy `.csv` exports; the
  // format is detected from the file contents on read.
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['xlsx', 'csv'],
  );
  // User canceled the picker
  if (result == null) return false;

  final path = result.files.single.path;
  if (path == null) {
    messenger.showSnackBar(SnackBar(content: Text(failedMessage)));
    return false;
  }
  final Uint8List bytes;
  try {
    bytes = await File(path).readAsBytes();
  } on Object {
    messenger.showSnackBar(SnackBar(content: Text(failedMessage)));
    return false;
  }
  if (!context.mounted) return false;
  return restoreBackupBytes(context, bytes);
}

/// Lets the user pick one of the backups in their Google Drive (signing in
/// first when needed) and restores it. True when restored.
Future<bool> restoreBackupFromDrive(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<BackupService>();
  final l10n = context.l10n;
  void fail(Object error, StackTrace stack) {
    log('Restoring from Drive failed: $error', stackTrace: stack);
    CrashReporter.report(error, stack, step: 'Drive restore');
    messenger.showSnackBar(SnackBar(content: Text(l10n.driveFailed)));
  }

  final List<DriveBackupFile> files;
  try {
    files = await _withProgress(context, service.driveBackups());
  } on DriveSignInCanceled {
    return false;
  } on Object catch (error, stack) {
    fail(error, stack);
    return false;
  }
  if (files.isEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.noDriveBackups)));
    return false;
  }
  if (!context.mounted) return false;
  final picked = await showDialog<DriveBackupFile>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.chooseBackup),
      children: [
        for (final file in files)
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(_backupDay(file.name, l10n.localeName)),
            subtitle: file.modifiedTime == null
                ? null
                : Text(
                    DateFormat.Hm(l10n.localeName)
                        .format(file.modifiedTime!.toLocal()),
                  ),
            onTap: () => Navigator.pop(context, file),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return false;

  final Uint8List bytes;
  try {
    bytes = await _withProgress(context, service.downloadDriveBackup(picked));
  } on Object catch (error, stack) {
    fail(error, stack);
    return false;
  }
  if (!context.mounted) return false;
  return restoreBackupBytes(context, bytes);
}

/// "9 December 2026" for `gapjyk-backup-2026-12-09.xlsx`; the name itself
/// when it carries no date.
String _backupDay(String fileName, String locale) {
  final match = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(fileName);
  final day = match == null ? null : DateTime.tryParse(match.group(1)!);
  return day == null ? fileName : DateFormat.yMMMMd(locale).format(day);
}

/// Shows a spinner over the screen until [work] is done.
Future<T> _withProgress<T>(BuildContext context, Future<T> work) async {
  final navigator = Navigator.of(context);
  var open = true;
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ).whenComplete(() => open = false),
  );
  try {
    return await work;
  } finally {
    if (open) navigator.pop();
  }
}

/// Restores the newest automatic backup. True when restored.
Future<bool> restoreLatestAutoBackup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failedMessage = context.l10n.restoreFailed;
  final bytes = await context.read<BackupService>().latestPrivateBackup();
  if (bytes == null) {
    messenger.showSnackBar(SnackBar(content: Text(failedMessage)));
    return false;
  }
  if (!context.mounted) return false;
  return restoreBackupBytes(context, bytes);
}

/// Reads backup file [bytes] (asking for its password when the stored one
/// doesn't open it) and applies it. True when restored.
Future<bool> restoreBackupBytes(BuildContext context, Uint8List bytes) async {
  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<BackupService>();
  final l10n = context.l10n;

  String? password;
  var wrongPassword = false;
  while (true) {
    try {
      final backup = await service.decode(bytes, password: password);
      if (!context.mounted) return false;
      return _applyBackup(context, backup);
    } on BackupPasswordNeeded catch (e) {
      wrongPassword = e.wrongPassword;
    } on UnsupportedEncryptionException {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.unsupportedEncryption)),
      );
      return false;
    } on Object catch (error, stack) {
      // A malformed or non-backup file throws while parsing; surface it
      // instead of crashing with no feedback.
      CrashReporter.report(error, stack, step: 'reading a backup');
      messenger.showSnackBar(SnackBar(content: Text(l10n.restoreFailed)));
      return false;
    }
    if (!context.mounted) return false;
    password = await showDialog<String>(
      context: context,
      builder: (_) => _UnlockDialog(wrongPassword: wrongPassword),
    );
    if (password == null) return false;
  }
}

/// Applies a decoded [backup] to the live state.
Future<bool> _applyBackup(BuildContext context, BackupData backup) async {
  final messenger = ScaffoldMessenger.of(context);
  final service = context.read<BackupService>();
  final currencyCubit = context.read<CurrencyCubit>();
  // Rows the decoder couldn't read were left out; say so rather than
  // reporting a clean success.
  final successMessage = backup.skippedRows > 0
      ? context.l10n.restoreSkippedRows(backup.skippedRows)
      : context.l10n.restoreSuccess;

  // Merging used to be the only option, so entries deleted since the
  // backup came back; let the user choose each time.
  final replace = await _askRestoreMode(context);
  if (replace == null) return false;
  service.restore(backup, replace: replace);

  // The currency is a personal choice, so only adopt the backup's when it
  // actually differs and the user confirms — never overwrite it silently.
  final currency = backup.currency;
  if (currency != null &&
      currency.isNotEmpty &&
      currency != currencyCubit.state &&
      context.mounted &&
      await _confirmCurrencyChange(context, currency)) {
    await currencyCubit.changeSymbol(currency);
  }

  messenger.showSnackBar(SnackBar(content: Text(successMessage)));
  return true;
}

/// Asks whether a restore replaces the current data (true) or merges into
/// it (false); null when dismissed.
Future<bool?> _askRestoreMode(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(context.l10n.restoreModeTitle),
        content: Text(context.l10n.restoreModePrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.restoreMerge),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.restoreReplace),
          ),
        ],
      );
    },
  );
}

Future<bool> _confirmCurrencyChange(BuildContext context, String symbol) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(context.l10n.currency),
        content: Text(context.l10n.restoreCurrencyPrompt(symbol)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.restoreCurrencyConfirm),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// Asks for a protected backup's password.
class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.wrongPassword});

  final bool wrongPassword;

  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.restoreModeTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.encryptedBackupPrompt),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: l10n.password,
              errorText: widget.wrongPassword ? l10n.wrongPassword : null,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.open)),
      ],
    );
  }
}

/// Asks for a new backup password twice, with a warning that it can't be
/// recovered. Returns it, or null when canceled.
Future<String?> askNewBackupPassword(BuildContext context) =>
    showDialog<String>(
      context: context,
      builder: (_) => const _NewPasswordDialog(),
    );

class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog();

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  String? _error;

  /// Long enough to be a password; length matters far more than the rules.
  static const _minLength = 4;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    setState(() {
      _error = _password.text.length < _minLength
          ? l10n.passwordTooShort
          : _password.text != _repeat.text
              ? l10n.passwordsDontMatch
              : null;
    });
    if (_error == null) Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.backupPassword),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.backupPasswordWarning),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(
                labelText: l10n.password,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _repeat,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.repeatPassword,
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.save)),
      ],
    );
  }
}
