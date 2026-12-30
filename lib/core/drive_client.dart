import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show appFlavor;
import 'package:http/http.dart' as http;
import 'package:wallet/core/drive_auth.dart';

/// A backup file in the user's Drive.
class DriveBackupFile {
  const DriveBackupFile({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.size,
  });

  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int? size;
}

/// Drive answered with an error, or could not be reached.
class DriveException implements Exception {
  const DriveException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'DriveException($statusCode): $message';
}

/// The backups in a "Gapjyk" folder ([folderName]) of the user's own Google
/// Drive, through the Drive REST API (v3). With the `drive.file` scope the app
/// sees only what it created there, and the user sees ordinary `.xlsx` files
/// they can open in Sheets or Excel.
class DriveClient {
  /// [flavor] picks the folder; the running build's unless a test says.
  DriveClient({
    required DriveAuth auth,
    http.Client? httpClient,
    String? flavor = appFlavor,
  })  : folderName = flavor == 'development' ? 'Gapjyk Dev' : 'Gapjyk',
        _auth = auth,
        _http = httpClient ?? http.Client();

  final DriveAuth _auth;
  final http.Client _http;

  /// Development builds sign in to the same Google project as the released
  /// app, so they see its files. In one folder a day's dev backup would
  /// replace the real one, which has the same name.
  final String folderName;

  static const _folderType = 'application/vnd.google-apps.folder';
  static const _xlsxType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';

  String? _folderId;

  /// Writes [bytes] as [fileName] in the Gapjyk folder, replacing a file of
  /// that name (backups are named by date, so same-day uploads overwrite).
  Future<void> upload(String fileName, Uint8List bytes) async {
    final folder = await _folder(create: true);
    final existing = await _find(
      "name = '${_quote(fileName)}' and '$folder' in parents "
      'and trashed = false',
    );
    if (existing.isNotEmpty) {
      await _send(
        'PATCH',
        Uri.parse('$_upload/${existing.first.id}?uploadType=media'),
        headers: {'Content-Type': _xlsxType},
        body: bytes,
      );
      return;
    }
    const boundary = 'gapjyk-backup-boundary';
    final metadata = jsonEncode({
      'name': fileName,
      'parents': [folder],
      'mimeType': _xlsxType,
    });
    final body = BytesBuilder(copy: false)
      ..add(
        utf8.encode(
          '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$metadata\r\n'
          '--$boundary\r\n'
          'Content-Type: $_xlsxType\r\n\r\n',
        ),
      )
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));
    await _send(
      'POST',
      Uri.parse('$_upload?uploadType=multipart'),
      headers: {'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body.takeBytes(),
    );
  }

  /// The backups in the Gapjyk folder whose names start with [prefix],
  /// newest first (names carry the date).
  Future<List<DriveBackupFile>> list(String prefix) async {
    final folder = await _folder(create: false);
    if (folder == null) return const [];
    final files = await _find(
      "name contains '${_quote(prefix)}' and '$folder' in parents "
      'and trashed = false',
    );
    return files.where((f) => f.name.startsWith(prefix)).toList()
      ..sort((a, b) => b.name.compareTo(a.name));
  }

  Future<Uint8List> download(String id) async {
    final response = await _send('GET', Uri.parse('$_api/$id?alt=media'));
    return response.bodyBytes;
  }

  /// Moves all but the newest [retain] backups to the user's Drive trash,
  /// where they can still be recovered for 30 days.
  Future<void> prune(String prefix, int retain) async {
    for (final file in (await list(prefix)).skip(retain)) {
      await _send(
        'PATCH',
        Uri.parse('$_api/${file.id}'),
        headers: {'Content-Type': 'application/json'},
        body: utf8.encode(jsonEncode({'trashed': true})),
      );
    }
  }

  /// The Gapjyk folder's id, made when [create] and missing.
  Future<String?> _folder({required bool create}) async {
    if (_folderId != null) return _folderId;
    final found = await _find(
      "name = '$folderName' and mimeType = '$_folderType' "
      'and trashed = false',
    );
    if (found.isNotEmpty) return _folderId = found.first.id;
    if (!create) return null;
    final response = await _send(
      'POST',
      Uri.parse('$_api?fields=id'),
      headers: {'Content-Type': 'application/json'},
      body: utf8.encode(
        jsonEncode({'name': folderName, 'mimeType': _folderType}),
      ),
    );
    return _folderId = (jsonDecode(response.body) as Map)['id'] as String;
  }

  Future<List<DriveBackupFile>> _find(String query) async {
    final uri = Uri.parse(_api).replace(
      queryParameters: {
        'q': query,
        'spaces': 'drive',
        'pageSize': '1000',
        'fields': 'files(id,name,modifiedTime,size)',
      },
    );
    final response = await _send('GET', uri);
    final files = (jsonDecode(response.body) as Map)['files'] as List? ?? [];
    return [
      for (final f in files.cast<Map<String, dynamic>>())
        DriveBackupFile(
          id: f['id'] as String,
          name: f['name'] as String,
          modifiedTime: DateTime.tryParse(f['modifiedTime'] as String? ?? ''),
          size: int.tryParse(f['size'] as String? ?? ''),
        ),
    ];
  }

  /// Sends a request with the user's token. A rejected token is dropped and
  /// the request tried once more with a fresh one.
  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    for (var attempt = 0;; attempt++) {
      final token = await _auth.accessToken();
      if (token == null) {
        throw const DriveException('Not signed in', statusCode: 401);
      }
      final request = http.Request(method, uri)
        ..headers.addAll({...headers, 'Authorization': 'Bearer $token'});
      if (body != null) request.bodyBytes = body;
      final http.Response response;
      try {
        response = await http.Response.fromStream(await _http.send(request));
      } on Object catch (e) {
        throw DriveException('$e');
      }
      if (response.statusCode == 401 && attempt == 0) {
        await _auth.invalidate(token);
        continue;
      }
      if (response.statusCode >= 300) {
        // A folder trashed meanwhile: look it up again next time.
        if (response.statusCode == 404) _folderId = null;
        throw DriveException(
          response.body,
          statusCode: response.statusCode,
        );
      }
      return response;
    }
  }

  static String _quote(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}
