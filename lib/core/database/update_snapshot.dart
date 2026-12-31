import 'dart:developer';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:wallet/core/crash_reporter.dart';

/// The copy of the database made just before an app update changes its tables,
/// so nobody has to back up by hand first. Only the latest one is kept.
///
/// An upgrade that fails changes nothing by itself (see `AppDatabase`); this
/// is for one that succeeds but turns out to have damaged something.
///
/// Its folder is left out of Android's cloud backup (`backup_rules.xml`,
/// `data_extraction_rules.xml`): a second copy would only use up the limit.
Future<File?> updateSnapshotFile(GeneratedDatabase db) async {
  final databases = await db.customSelect('PRAGMA database_list').get();
  final path = databases
      .firstWhere((row) => row.read<String>('name') == 'main')
      .readNullable<String>('file');
  if (path == null || path.isEmpty) return null; // in memory
  final file = File(path);
  return File(
    '${file.parent.path}/before-update/${file.uri.pathSegments.last}',
  );
}

/// Copies [db], still as the last version left it. Call outside a transaction.
///
/// A failure (a full disk, say) is reported, not thrown: keeping the user out
/// of the app would be worse than upgrading without a copy.
Future<void> takeUpdateSnapshot(GeneratedDatabase db) async {
  File? unfinished;
  try {
    final target = await updateSnapshotFile(db);
    if (target == null) return;
    await target.parent.create(recursive: true);
    unfinished = File('${target.path}.new');
    // SQLite won't write over a file left by an attempt that was cut short.
    if (unfinished.existsSync()) await unfinished.delete();
    // Unlike copying the file, this includes changes still in the journal.
    await db.customStatement('VACUUM INTO ?', [unfinished.path]);
    // Only now does the previous copy go.
    await unfinished.rename(target.path);
  } on Object catch (error, stack) {
    log('Copying the database failed: $error', stackTrace: stack);
    CrashReporter.report(error, stack, step: 'copy before database upgrade');
    try {
      if (unfinished?.existsSync() ?? false) await unfinished!.delete();
    } on Object {
      // The next upgrade deletes it.
    }
  }
}
