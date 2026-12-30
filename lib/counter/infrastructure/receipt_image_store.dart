import 'dart:developer';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// The receipt photos attached to entries, as files in the app's private
/// storage. An entry holds only its photo's file name.
///
/// Photos are not part of a backup (a spreadsheet), so a restored entry may
/// name one that isn't on this phone.
class ReceiptImageStore {
  ReceiptImageStore({Future<Directory> Function()? directory})
      : _directory = directory ?? _defaultDirectory;

  final Future<Directory> Function() _directory;

  // Excluded from Android's device backup by this name: see
  // android/app/src/main/res/xml/backup_rules.xml.
  static Future<Directory> _defaultDirectory() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/receipts');

  static final _validName = RegExp(r'^[\w-]+\.jpg$');

  /// Saves [jpeg] and returns the name to keep in the entry.
  Future<String> save(Uint8List jpeg) async {
    final dir = await _directory();
    await dir.create(recursive: true);
    final name = '${const Uuid().v4()}.jpg';
    await File('${dir.path}/$name').writeAsBytes(jpeg, flush: true);
    return name;
  }

  /// The photo called [name], or null when it isn't on this phone.
  Future<File?> find(String name) async {
    // The name may come from a hand-edited backup: never leave the folder.
    if (!_validName.hasMatch(name)) return null;
    final file = File('${(await _directory()).path}/$name');
    return file.existsSync() ? file : null;
  }

  /// Deletes the photo called [name], if there is one. A failure only leaves
  /// a file behind, so it is logged.
  Future<void> delete(String name) async {
    try {
      await (await find(name))?.delete();
    } on Object catch (error) {
      log('Deleting a receipt photo failed: $error');
    }
  }
}
