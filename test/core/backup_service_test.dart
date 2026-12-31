import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/office_encryption.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

import '../helpers/helpers.dart';

/// Mirrors BackupService's naming so assertions don't depend on today's date.
final _backupName = RegExp(r'^gapjyk-backup-\d{4}-\d{2}-\d{2}\.xlsx$');

void main() {
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;
  late Directory backupsDir;

  late AppDependencies app;
  setUp(() async {
    app = await createTestApp();
    await SingletonSharedPreference.setAutoBackupEnabled(value: true);

    // Point path_provider at a throwaway dir. On the test host both
    // Platform.isAndroid and isIOS are false, so only the private (support-dir)
    // copy is written — no channel is needed for the durable copy.
    tempDir = Directory.systemTemp.createTempSync('backup_test');
    backupsDir = Directory('${tempDir.path}/backups');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') return tempDir.path;
      return null;
    });

    // A transaction so backupNow has something worth saving (it skips an empty
    // store to avoid overwriting a good same-day backup).
    app.bloc.add(
      RestoreBackUp(
        list: [
          IncomeExpense(
            uuid: 'test-entry',
            amountCents: 1250,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('BackupService.backupNow', () {
    test('writes a dated workbook that round-trips the data', () async {
      await app.backup.backupNow();

      final files = backupsDir.listSync().whereType<File>().toList();
      expect(files, hasLength(1));
      final name = files.single.uri.pathSegments.last;
      expect(name, matches(_backupName));

      final restored = decodeBackup(files.single.readAsBytesSync());
      expect(restored.entries.map((e) => e.uuid), contains('test-entry'));
    });

    test('a failing durable copy still records the private backup', () async {
      final service = app.backup;
      final original = service.writeDurable;
      addTearDown(() => service.writeDurable = original);
      service.writeDurable = (_, __) async => throw Exception('no Downloads');

      await service.backupNow();

      // Regression: the timestamp was only written after both copies, so a
      // durable failure left "last backup" stale though the private copy (the
      // one "restore latest" reads) was saved.
      expect(backupsDir.listSync().whereType<File>(), hasLength(1));
      expect(service.lastBackupAt, isNotNull);
    });

    test('turning backups on requests storage access, then backs up', () async {
      final service = app.backup;
      final original = service.requestDurableAccess;
      addTearDown(() => service.requestDurableAccess = original);
      var requests = 0;
      service.requestDurableAccess = () async => requests++;

      await service.setEnabled(value: false);
      expect(requests, 0);

      await service.setEnabled(value: true);

      // Regression: the Android 6-9 storage permission was declared but never
      // requested, so the durable copy always failed there.
      expect(requests, 1);
      expect(backupsDir.listSync().whereType<File>(), hasLength(1));
    });

    test('a failed permission request still takes the backup', () async {
      final service = app.backup;
      final original = service.requestDurableAccess;
      addTearDown(() => service.requestDurableAccess = original);
      service.requestDurableAccess = () async => throw Exception('denied');

      await service.setEnabled(value: true);

      expect(backupsDir.listSync().whereType<File>(), hasLength(1));
    });

    test('does nothing when the store is empty', () async {
      app.bloc.add(RemoveEvent(app.bloc.state.entries.single.uuid));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await app.backup.backupNow();

      final present = backupsDir.existsSync()
          ? backupsDir.listSync()
          : <FileSystemEntity>[];
      expect(present, isEmpty);
    });

    test('does nothing when disabled', () async {
      await SingletonSharedPreference.setAutoBackupEnabled(value: false);

      await app.backup.backupNow();

      final present = backupsDir.existsSync()
          ? backupsDir.listSync()
          : <FileSystemEntity>[];
      expect(present, isEmpty);
    });

    test('prunes to the newest 14 dated backups', () async {
      backupsDir.createSync(recursive: true);
      // 20 older dated files; date-based names sort chronologically.
      for (var day = 1; day <= 20; day++) {
        final d = day.toString().padLeft(2, '0');
        File('${backupsDir.path}/gapjyk-backup-2026-01-$d.xlsx')
            .writeAsBytesSync(const [0]);
      }

      await app.backup.backupNow();

      final names = backupsDir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .toList()
        ..sort();
      expect(names, hasLength(14));
      // Today's backup is the newest, so it must survive the prune.
      expect(names.where(_backupName.hasMatch), isNotEmpty);
      // The oldest pre-seeded files are the ones dropped.
      expect(names, isNot(contains('gapjyk-backup-2026-01-01.xlsx')));
    });
  });

  group('password-protected backups', () {
    test('are written protected, and open with the set password', () async {
      await app.backup.setPassword('sesame');
      expect(app.backup.encrypting.value, isTrue);
      await app.backup.backupNow();

      final bytes =
          backupsDir.listSync().whereType<File>().single.readAsBytesSync();
      expect(isEncryptedOfficeFile(bytes), isTrue);
      expect(
        () => decodeBackup(bytes),
        throwsA(anything),
        reason: 'not readable without the password',
      );

      final restored = await app.backup.decode(bytes);
      expect(restored.entries.map((e) => e.uuid), contains('test-entry'));
    });

    test('ask for the password when the stored one is missing or wrong',
        () async {
      await app.backup.setPassword('old');
      final bytes = await app.backup.encodeForExport();
      await app.backup.setPassword(null);
      expect(app.backup.encrypting.value, isFalse);

      // None stored: ask, without calling it wrong.
      await expectLater(
        app.backup.decode(bytes),
        throwsA(
          isA<BackupPasswordNeeded>()
              .having((e) => e.wrongPassword, 'wrongPassword', isFalse),
        ),
      );
      // A typed password that doesn't fit is wrong.
      await expectLater(
        app.backup.decode(bytes, password: 'new'),
        throwsA(
          isA<BackupPasswordNeeded>()
              .having((e) => e.wrongPassword, 'wrongPassword', isTrue),
        ),
      );
      final restored = await app.backup.decode(bytes, password: 'old');
      expect(restored.entries, isNotEmpty);
    });

    test('the password survives a restart; turning it off writes plain files',
        () async {
      await app.backup.setPassword('kept');
      final restarted = BackupService(
        bloc: app.bloc,
        categories: app.categories,
        budgets: app.budgets,
        recurring: app.recurring,
        currency: app.currency,
      );
      expect(
        isEncryptedOfficeFile(await restarted.encodeForExport()),
        isTrue,
      );

      await restarted.setPassword(null);
      expect(
        isEncryptedOfficeFile(await restarted.encodeForExport()),
        isFalse,
      );
    });
  });
}
