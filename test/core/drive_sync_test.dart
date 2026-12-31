import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/drive_auth.dart';
import 'package:wallet/core/drive_client.dart';
import 'package:wallet/core/drive_sync.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

import '../helpers/helpers.dart';

/// Signs in as one user, with a token that can be expired on purpose.
class FakeDriveAuth implements DriveAuth {
  String? token;
  int connects = 0;
  final invalidated = <String>[];

  @override
  Future<String> connect() async {
    connects++;
    token = 'token-$connects';
    return 'me@example.com';
  }

  @override
  Future<String?> accessToken() async => token;

  @override
  Future<void> invalidate(String token) async {
    invalidated.add(token);
    this.token = 'fresh';
  }

  @override
  Future<void> disconnect() async => token = null;
}

class DriveFile {
  DriveFile(this.id, this.name, this.mimeType, this.parents, [this.bytes]);

  final String id;
  final String name;
  final String mimeType;
  final List<String> parents;
  Uint8List? bytes;
  bool trashed = false;
}

/// Just enough of the Drive v3 REST API for the backup client: queries,
/// folder creation, multipart and media uploads, trashing and downloads.
class FakeDrive {
  final files = <String, DriveFile>{};
  final requests = <String>[];

  /// Tokens the server rejects, as if expired.
  final rejected = <String>{};
  var _ids = 0;

  late final client = MockClient(_handle);

  List<DriveFile> get live => files.values.where((f) => !f.trashed).toList();

  Future<http.Response> _handle(http.Request request) async {
    final token = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (token == null || rejected.contains(token)) {
      return http.Response('{"error":"auth"}', 401);
    }
    final uri = request.url;
    requests.add('${request.method} ${uri.path}');
    final upload = uri.path.startsWith('/upload/');
    final id = uri.pathSegments.length > 3 ? uri.pathSegments.last : null;

    if (request.method == 'GET' && id == null) {
      final matches = live.where(_matcher(uri.queryParameters['q']!));
      return _json({
        'files': [
          for (final f in matches)
            {
              'id': f.id,
              'name': f.name,
              'modifiedTime': '2026-12-09T10:00:00Z',
              if (f.bytes != null) 'size': '${f.bytes!.length}',
            },
        ],
      });
    }
    if (request.method == 'GET') {
      return http.Response.bytes(files[id]!.bytes!, 200);
    }
    if (request.method == 'POST' && !upload) {
      final meta = jsonDecode(request.body) as Map<String, dynamic>;
      final file = _add(meta, null);
      return _json({'id': file.id});
    }
    if (request.method == 'POST') {
      final (meta, bytes) = _multipart(request);
      final file = _add(meta, bytes);
      return _json({'id': file.id});
    }
    if (request.method == 'PATCH' && upload) {
      files[id]!.bytes = request.bodyBytes;
      return _json({'id': id});
    }
    if (request.method == 'PATCH') {
      final meta = jsonDecode(request.body) as Map<String, dynamic>;
      files[id]!.trashed = meta['trashed'] as bool;
      return _json({'id': id});
    }
    return http.Response('unexpected', 400);
  }

  DriveFile _add(Map<String, dynamic> meta, Uint8List? bytes) {
    final file = DriveFile(
      'id${_ids++}',
      meta['name'] as String,
      meta['mimeType'] as String? ?? '',
      [for (final p in meta['parents'] as List? ?? const []) p as String],
      bytes,
    );
    return files[file.id] = file;
  }

  static http.Response _json(Object body) => http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );

  /// The metadata and media parts of a multipart upload.
  static (Map<String, dynamic>, Uint8List) _multipart(http.Request r) {
    final boundary = r.headers['Content-Type']!.split('boundary=').last;
    final text = latin1.decode(r.bodyBytes);
    final parts = text.split('--$boundary');
    String body(String part) => part.substring(part.indexOf('\r\n\r\n') + 4);
    final meta = jsonDecode(body(parts[1]).trim()) as Map<String, dynamic>;
    final media = body(parts[2]);
    return (
      meta,
      Uint8List.fromList(
        latin1.encode(media.substring(0, media.length - 2)),
      ),
    );
  }

  /// Understands the `and`-joined clauses the client sends.
  static bool Function(DriveFile) _matcher(String query) {
    final tests = <bool Function(DriveFile)>[];
    for (final clause in query.split(' and ')) {
      // Clauses without a quoted value (`trashed = false`) the fake
      // answers by only listing live files.
      final value = RegExp("'([^']*)'").firstMatch(clause)?.group(1);
      if (value == null) continue;
      if (clause.startsWith('name =')) {
        tests.add((f) => f.name == value);
      } else if (clause.startsWith('name contains')) {
        tests.add((f) => f.name.contains(value));
      } else if (clause.startsWith('mimeType =')) {
        tests.add((f) => f.mimeType == value);
      } else if (clause.contains('in parents')) {
        tests.add((f) => f.parents.contains(value));
      }
    }
    return (f) => tests.every((t) => t(f));
  }
}

void main() {
  late FakeDrive drive;
  late FakeDriveAuth auth;
  late DriveClient client;
  setUp(() {
    drive = FakeDrive();
    auth = FakeDriveAuth()..token = 'token';
    client = DriveClient(auth: auth, httpClient: drive.client);
  });

  Uint8List bytes(int n) => Uint8List.fromList(List.filled(n, n % 256));

  group('DriveClient', () {
    test('uploads into one Gapjyk folder, replacing a same-named file',
        () async {
      await client.upload('gapjyk-backup-2026-12-08.xlsx', bytes(10));
      await client.upload('gapjyk-backup-2026-12-09.xlsx', bytes(20));
      await client.upload('gapjyk-backup-2026-12-09.xlsx', bytes(30));

      final folders = drive.live.where((f) => f.name == 'Gapjyk').toList();
      expect(folders, hasLength(1));
      final backups = drive.live.where((f) => f.name.endsWith('.xlsx'));
      expect(backups, hasLength(2));
      final folderId = folders.single.id;
      expect(backups.every((f) => f.parents.single == folderId), isTrue);
      expect(
        drive.live
            .singleWhere((f) => f.name == 'gapjyk-backup-2026-12-09.xlsx')
            .bytes,
        bytes(30),
      );
    });

    test('a development build never touches the real backups', () async {
      const name = 'gapjyk-backup-2026-12-30.xlsx';
      await client.upload(name, bytes(10));
      final dev = DriveClient(
        auth: auth,
        httpClient: drive.client,
        flavor: 'development',
      );
      // Regression: the same-day dev backup replaced the real one.
      await dev.upload(name, bytes(20));
      await dev.prune('gapjyk-backup-', 0);

      final real = await client.list('gapjyk-backup-');
      expect(await client.download(real.single.id), bytes(10));
      expect(await dev.list('gapjyk-backup-'), isEmpty);
      expect(drive.live.map((f) => f.name), contains('Gapjyk Dev'));
    });

    test('lists newest first, downloads, and trashes beyond the newest few',
        () async {
      for (final day in ['05', '07', '06', '08']) {
        await client.upload('gapjyk-backup-2026-12-$day.xlsx', bytes(5));
      }
      final listed = await client.list('gapjyk-backup-');
      expect(
        listed.map((f) => f.name.substring(22, 24)),
        ['08', '07', '06', '05'],
      );
      expect(await client.download(listed.first.id), bytes(5));

      await client.prune('gapjyk-backup-', 2);
      expect(
        (await client.list('gapjyk-backup-')).map((f) => f.name),
        ['gapjyk-backup-2026-12-08.xlsx', 'gapjyk-backup-2026-12-07.xlsx'],
      );
      // Trashed, not deleted: the user can still recover them.
      expect(drive.files.values.where((f) => f.trashed), hasLength(2));
    });

    test('lists nothing before the folder exists', () async {
      expect(await client.list('gapjyk-backup-'), isEmpty);
      expect(drive.live, isEmpty);
    });

    test('an expired token is dropped and the request retried', () async {
      drive.rejected.add('token');
      await client.upload('gapjyk-backup-2026-12-09.xlsx', bytes(3));

      expect(auth.invalidated, ['token']);
      expect(drive.live, hasLength(2));
    });

    test('without a token nothing is sent', () async {
      auth.token = null;
      await expectLater(
        client.upload('gapjyk-backup-2026-12-09.xlsx', bytes(3)),
        throwsA(isA<DriveException>()),
      );
      expect(drive.requests, isEmpty);
    });
  });

  group('DriveSync with backups', () {
    late AppDependencies app;
    late DriveSync sync;
    late BackupService backup;
    setUp(() async {
      app = await createTestApp();
      app.bloc.add(
        RestoreBackUp(
          list: [
            IncomeExpense(
              uuid: 'synced-entry',
              amountCents: 990,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      auth.token = null;
      sync = DriveSync(auth: auth, httpClient: drive.client);
      backup = BackupService(
        bloc: app.bloc,
        categories: app.categories,
        budgets: app.budgets,
        recurring: app.recurring,
        currency: app.currency,
        drive: sync,
      );
    });

    test('off: backing up sends nothing', () async {
      await backup.backupNow();
      expect(drive.requests, isEmpty);
    });

    test('on: each backup lands in Drive, even with local backups off',
        () async {
      await sync.turnOn();
      expect(sync.account, 'me@example.com');
      expect(SingletonSharedPreference.loadAutoBackupEnabled(), isFalse);

      await backup.backupNow();

      final file = drive.live.singleWhere((f) => f.name.endsWith('.xlsx'));
      expect(file.name, matches(r'^gapjyk-backup-\d{4}-\d{2}-\d{2}\.xlsx$'));
      expect(
        decodeBackup(file.bytes!).entries.map((e) => e.uuid),
        ['synced-entry'],
      );
      expect(sync.lastUploadAt, isNotNull);
      // Drive alone wrote no local copy.
      expect(SingletonSharedPreference.loadLastAutoBackupAt(), isNull);
    });

    test('restoring lists Drive backups, signing in only if needed', () async {
      await sync.turnOn();
      await backup.backupNow();
      await sync.turnOff();
      expect(auth.token, isNull);
      expect(sync.enabled, isFalse);

      final files = await backup.driveBackups();
      expect(auth.connects, 2);
      expect(sync.enabled, isFalse, reason: 'restoring does not turn it on');
      final restored =
          decodeBackup(await backup.downloadDriveBackup(files.single));
      expect(restored.entries.single.uuid, 'synced-entry');
    });
  });
}
