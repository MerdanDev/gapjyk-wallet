import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/drive_client.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/sqlite_store.dart';

typedef _Report = ({String error, String step, bool fatal});

void main() {
  late List<_Report> reports;

  setUp(() {
    reports = [];
    CrashReporter.sender = (
      error,
      stack, {
      required step,
      required fatal,
    }) async =>
        reports.add((error: error, step: step, fatal: fatal));
  });
  tearDown(() => CrashReporter.sender = null);

  group('describeError', () {
    test('keeps the type and code, never the message', () {
      final cases = <Object, String>{
        const FormatException('Bad amount', 'lunch with Aman 12.50'):
            'FormatException',
        const FileSystemException(
          'Cannot open',
          '/secret/lunch.xlsx',
          OSError('No space left', 28),
        ): 'FileSystemException(28)',
        PlatformException(code: 'write_failed', message: 'lunch 12.50'):
            'PlatformException(write_failed)',
        const DriveException('{"user":"a@b.c"}', statusCode: 403):
            'DriveException(403)',
        StateError('lunch 12.50'): 'StateError',
        'lunch 12.50': 'String',
      };
      for (final MapEntry(key: error, value: expected) in cases.entries) {
        expect(describeError(error), expected);
      }
    });

    test('drops a platform code that is really a message', () {
      expect(
        describeError(PlatformException(code: 'lunch with Aman 12.50')),
        'PlatformException',
      );
      expect(
        describeError(PlatformException(code: '1250')),
        'PlatformException',
      );
    });

    test('names the error drift wrapped', () {
      final cause = SqliteException(
        extendedResultCode: 13,
        message: 'database or disk is full',
        causingStatement: 'INSERT INTO entries',
        parametersToStatement: ['lunch', 1250],
      );
      expect(
        describeError(DriftWrappedException(message: 'lunch', cause: cause)),
        'SqliteException(13)',
      );
    });
  });

  test('a failed save is reported without the entry', () async {
    // In the background, as in the app: errors arrive wrapped.
    final dir = Directory.systemTemp.createTempSync('crash_reporter_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = AppDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/wallet.sqlite')),
    );
    final store = await SqliteStore.open(db);
    await db.customStatement(
      'CREATE TRIGGER fail BEFORE INSERT ON entries '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    final now = DateTime(2026);
    await store.saveEntries([
      IncomeExpense(
        uuid: 'u1',
        amountCents: -1250,
        description: 'lunch with Aman',
        categoryUuid: 'default-other',
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    await store.close();

    expect(reports, hasLength(1));
    expect(reports.single.step, 'SQLite write');
    expect(reports.single.fatal, isFalse);
    expect(reports.single.error, matches(r'^SqliteException\(\d+\)$'));
  });

  test('being offline or signed out of Drive is not reported', () {
    for (final error in const [
      DriveException('no network'),
      DriveException('Not signed in', statusCode: 401),
    ]) {
      CrashReporter.report(error, StackTrace.current, step: 'Drive upload');
    }
    expect(reports, isEmpty);
  });

  test('a report that cannot be sent is dropped', () async {
    var calls = 0;
    CrashReporter.sender = (error, stack, {required step, required fatal}) {
      calls++;
      throw StateError('no channel');
    };
    CrashReporter.report(StateError('x'), null, step: 'uncaught');
    await pumpEventQueue();
    expect(calls, 1);
  });

  test('does nothing before attach', () {
    CrashReporter.sender = null;
    expect(
      () => CrashReporter.report(StateError('x'), null, step: 'uncaught'),
      returnsNormally,
    );
  });
}
