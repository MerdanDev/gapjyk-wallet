import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';

/// Schema version written into the Settings sheet. Bump when the workbook shape
/// changes in a way importers need to branch on.
const int backupVersion = 4;

/// Sheet (tab) names in the exported workbook. Each data type gets its own
/// sheet so the file opens as labelled tabs in Excel / Google Sheets / Numbers.
const String _sheetTransactions = 'Transactions';
const String _sheetCategories = 'Categories';
const String _sheetBudgets = 'Budgets';
const String _sheetDeleted = 'Deleted';
const String _sheetRecurring = 'Recurring';
const String _sheetSettings = 'Settings';

/// The full contents of a restore: transactions plus everything that gives them
/// meaning — the category list (including categories with no transactions),
/// monthly budgets, and the chosen currency symbol.
class BackupData {
  const BackupData({
    this.currency,
    this.categories = const [],
    this.budgets = const [],
    this.entries = const [],
    this.deletions = const [],
    this.recurring,
    this.skippedRows = 0,
  });

  final String? currency;
  final List<CounterCategory> categories;
  final List<CategoryBudget> budgets;
  final List<IncomeExpense> entries;

  /// Delete markers for entries deleted before the backup was taken. Files
  /// written before version 3 have none.
  final List<EntryDeletion> deletions;

  /// Rules for repeating transactions; null in a file written before
  /// version 4, which knew none.
  final List<RecurringEntry>? recurring;

  /// Rows that couldn't be read (e.g. a blank amount or date in a hand-edited
  /// sheet) and were left out, so the caller can tell the user. One bad row
  /// no longer aborts the whole restore.
  final int skippedRows;
}

/// Serialises a complete backup to `.xlsx` bytes. Transactions reference their
/// category by uuid (the full category lives on the Categories sheet), amounts
/// and limits are written as decimal numbers (not the cents the app holds)
/// so they read naturally and stay usable in spreadsheet formulas, and dates
/// are ISO-8601 text for unambiguous round-trips.
List<int> encodeBackup({
  required String currency,
  required List<CounterCategory> categories,
  required List<CategoryBudget> budgets,
  required List<IncomeExpense> entries,
  List<EntryDeletion> deletions = const [],
  List<RecurringEntry> recurring = const [],
}) {
  final excel = Excel.createExcel();

  final tx = excel[_sheetTransactions]
    ..appendRow(
      _textRow([
        'uuid',
        'amount',
        'description',
        'categoryUuid',
        'createdAt',
        'updatedAt',
        // Appended last so files written before it keep their column order.
        'editedAt',
        // The photo's file name only: the photo itself stays on the phone.
        'receiptImage',
      ]),
    );
  for (final e in entries) {
    tx.appendRow([
      TextCellValue(e.uuid),
      DoubleCellValue(centsToUnits(e.amountCents)),
      TextCellValue(e.description ?? ''),
      TextCellValue(e.categoryUuid ?? ''),
      TextCellValue(e.createdAt.toIso8601String()),
      TextCellValue(e.updatedAt.toIso8601String()),
      if (e.editedAt != null)
        TextCellValue(e.editedAt!.toIso8601String())
      else
        null,
      if (e.receiptImage != null) TextCellValue(e.receiptImage!) else null,
    ]);
  }

  final cat = excel[_sheetCategories]
    ..appendRow(
      _textRow([
        'uuid',
        'name',
        'type',
        'iconCode',
        'colorCode',
        'createdAt',
        'updatedAt',
        // Appended last so files written before them keep their column
        // order (older versions ignore the extra columns).
        'nameKey',
        'parentUuid',
        'archived',
      ]),
    );
  for (final c in categories) {
    cat.appendRow([
      TextCellValue(c.uuid),
      TextCellValue(c.name),
      TextCellValue(c.type.name),
      if (c.iconCode != null) IntCellValue(c.iconCode!) else null,
      if (c.colorCode != null) IntCellValue(c.colorCode!) else null,
      TextCellValue(c.createdAt.toIso8601String()),
      TextCellValue(c.updatedAt.toIso8601String()),
      if (c.nameKey != null) TextCellValue(c.nameKey!) else null,
      if (c.parentUuid != null) TextCellValue(c.parentUuid!) else null,
      BoolCellValue(c.archived),
    ]);
  }

  final bud = excel[_sheetBudgets]
    ..appendRow(
      _textRow(['categoryUuid', 'limit', 'createdAt', 'updatedAt']),
    );
  for (final b in budgets) {
    bud.appendRow([
      TextCellValue(b.categoryUuid),
      DoubleCellValue(centsToUnits(b.limitCents)),
      TextCellValue(b.createdAt.toIso8601String()),
      TextCellValue(b.updatedAt.toIso8601String()),
    ]);
  }

  // Older versions ignore a sheet they don't know.
  final deleted = excel[_sheetDeleted]
    ..appendRow(_textRow(['uuid', 'deletedAt']));
  for (final d in deletions) {
    deleted.appendRow(
      _textRow([d.uuid, d.deletedAt.toIso8601String()]),
    );
  }

  final rules = excel[_sheetRecurring]
    ..appendRow(
      _textRow([
        'uuid',
        'amount',
        'description',
        'categoryUuid',
        'repeats',
        'anchorAt',
        'nextAt',
        'paused',
        'deleted',
        'createdAt',
        'updatedAt',
      ]),
    );
  for (final r in recurring) {
    rules.appendRow([
      TextCellValue(r.uuid),
      DoubleCellValue(centsToUnits(r.amountCents)),
      TextCellValue(r.description ?? ''),
      TextCellValue(r.categoryUuid ?? ''),
      TextCellValue(r.repeats.name),
      TextCellValue(r.anchorAt.toIso8601String()),
      TextCellValue(r.nextAt.toIso8601String()),
      BoolCellValue(r.paused),
      BoolCellValue(r.deleted),
      TextCellValue(r.createdAt.toIso8601String()),
      TextCellValue(r.updatedAt.toIso8601String()),
    ]);
  }

  excel[_sheetSettings]
    ..appendRow(_textRow(['key', 'value']))
    ..appendRow(_textRow(['version', '$backupVersion']))
    ..appendRow(_textRow(['currency', currency]));

  // createExcel() seeds a blank default sheet; drop it so only our tabs remain.
  excel.delete('Sheet1');

  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('Failed to encode backup workbook');
  }
  return bytes;
}

/// Parses backup file [bytes], transparently handling both the current `.xlsx`
/// workbook and the legacy line-based CSV (one transaction per line) that
/// earlier versions exported. The format is detected from the bytes, so a
/// `.csv` backup taken before this change still restores.
///
/// Throws when [bytes] is neither a readable workbook nor parseable CSV — the
/// caller surfaces that to the user rather than restoring partial data.
BackupData decodeBackup(List<int> bytes) {
  // `.xlsx` is a ZIP container; its files always start with the "PK" signature.
  final isZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  if (isZip) {
    return _decodeWorkbook(Excel.decodeBytes(bytes));
  }
  return _decodeLegacyCsv(utf8.decode(bytes));
}

BackupData _decodeWorkbook(Excel excel) {
  var skipped = 0;

  final categories = <CounterCategory>[];
  for (final row in _dataRows(excel, _sheetCategories, 'uuid')) {
    final uuid = _text(row, 0);
    if (uuid == null || uuid.isEmpty) continue;
    final (createdAt, updatedAt) = _datePair(_date(row, 5), _date(row, 6));
    final name = _text(row, 1) ?? '';
    final nameKey = _text(row, 7);
    categories.add(
      CounterCategory(
        uuid: uuid,
        name: name,
        // Older backups have no key column: recognise untouched defaults by
        // their English name.
        nameKey: (nameKey == null || nameKey.isEmpty)
            ? defaultCategoryKeyFor(name)
            : nameKey,
        type: CategoryType.fromString(_text(row, 2) ?? 'expense'),
        iconCode: _int(row, 3),
        colorCode: _int(row, 4),
        parentUuid: _blankToNull(_text(row, 8)),
        archived: _bool(row, 9),
        // A category is worth keeping even without dates; the epoch makes it
        // lose any merge against a dated local copy.
        createdAt: createdAt ?? _unknownDate,
        updatedAt: updatedAt ?? _unknownDate,
      ),
    );
  }
  final entries = <IncomeExpense>[];
  for (final row in _dataRows(excel, _sheetTransactions, 'uuid')) {
    final uuid = _text(row, 0);
    if (uuid == null || uuid.isEmpty) continue;
    final amount = _num(row, 1);
    final (createdAt, updatedAt) = _datePair(_date(row, 4), _date(row, 5));
    // Without an amount or any date there is nothing meaningful to restore
    // (an amount used to default to 0, and a blank date threw for the whole
    // file).
    if (amount == null || createdAt == null || updatedAt == null) {
      skipped++;
      continue;
    }
    final description = _text(row, 2);
    entries.add(
      IncomeExpense(
        uuid: uuid,
        amountCents: toCents(amount),
        description:
            (description == null || description.isEmpty) ? null : description,
        categoryUuid: _blankToNull(_text(row, 3)),
        createdAt: createdAt,
        updatedAt: updatedAt,
        editedAt: _date(row, 6),
        receiptImage: _blankToNull(_text(row, 7)),
      ),
    );
  }

  final budgets = <CategoryBudget>[];
  for (final row in _dataRows(excel, _sheetBudgets, 'categoryUuid')) {
    final uuid = _text(row, 0);
    if (uuid == null || uuid.isEmpty) continue;
    final limit = _num(row, 1);
    if (limit == null) {
      skipped++;
      continue;
    }
    final (createdAt, updatedAt) = _datePair(_date(row, 2), _date(row, 3));
    budgets.add(
      CategoryBudget(
        categoryUuid: uuid,
        limitCents: toCents(limit),
        createdAt: createdAt ?? _unknownDate,
        updatedAt: updatedAt ?? _unknownDate,
      ),
    );
  }

  final deletions = <EntryDeletion>[];
  for (final row in _dataRows(excel, _sheetDeleted, 'uuid')) {
    final uuid = _text(row, 0);
    if (uuid == null || uuid.isEmpty) continue;
    final deletedAt = _date(row, 1);
    if (deletedAt == null) {
      skipped++;
      continue;
    }
    deletions.add(EntryDeletion(uuid: uuid, deletedAt: deletedAt));
  }

  List<RecurringEntry>? recurring;
  if (excel.tables.containsKey(_sheetRecurring)) {
    recurring = [];
    for (final row in _dataRows(excel, _sheetRecurring, 'uuid')) {
      final uuid = _text(row, 0);
      if (uuid == null || uuid.isEmpty) continue;
      final amount = _num(row, 1);
      final repeats = Recurrence.tryParse(_text(row, 4));
      final (anchorAt, nextAt) = _datePair(_date(row, 5), _date(row, 6));
      if (amount == null ||
          repeats == null ||
          anchorAt == null ||
          nextAt == null) {
        skipped++;
        continue;
      }
      final (createdAt, updatedAt) = _datePair(_date(row, 9), _date(row, 10));
      recurring.add(
        RecurringEntry(
          uuid: uuid,
          amountCents: toCents(amount),
          description: _blankToNull(_text(row, 2)),
          categoryUuid: _blankToNull(_text(row, 3)),
          repeats: repeats,
          anchorAt: anchorAt,
          nextAt: nextAt,
          paused: _bool(row, 7),
          deleted: _bool(row, 8),
          createdAt: createdAt ?? _unknownDate,
          updatedAt: updatedAt ?? _unknownDate,
        ),
      );
    }
  }

  String? currency;
  for (final row in _dataRows(excel, _sheetSettings, 'key')) {
    if (_text(row, 0) == 'currency') currency = _text(row, 1);
  }

  return BackupData(
    currency: currency,
    categories: categories,
    budgets: budgets,
    entries: entries,
    deletions: deletions,
    recurring: recurring,
    skippedRows: skipped,
  );
}

BackupData _decodeLegacyCsv(String content) {
  // Legacy CSV: one IncomeExpense per line. Blank lines are skipped so a
  // trailing newline (or a stray blank) doesn't abort the whole restore, and
  // a malformed line is skipped and counted rather than failing the file.
  final entries = <IncomeExpense>[];
  // The CSV has no category list: each line carries its category inline.
  final categories = <String, CounterCategory>{};
  var skipped = 0;
  for (final line in const LineSplitter().convert(content)) {
    if (line.trim().isEmpty) continue;
    try {
      final row = line.split(',');
      final entry = IncomeExpense.fromList(row);
      final category = IncomeExpense.embeddedCategoryOfRow(row);
      if (category != null) {
        categories.putIfAbsent(category.uuid, () => category);
      }
      entries.add(entry);
    } on Object {
      skipped++;
    }
  }
  // Nothing readable at all: this isn't a backup, so fail rather than report
  // an empty "successful" restore.
  if (entries.isEmpty && skipped > 0) {
    throw const FormatException('Not a backup file');
  }
  return BackupData(
    categories: categories.values.toList(),
    entries: entries,
    skippedRows: skipped,
  );
}

/// Rows of [sheetName] with the header stripped. The first row is dropped only
/// when it actually looks like our header (first cell == [headerFirstCell]), so
/// a hand-edited sheet without a header still restores every data row.
Iterable<List<Data?>> _dataRows(
  Excel excel,
  String sheetName,
  String headerFirstCell,
) {
  final sheet = excel.tables[sheetName];
  if (sheet == null) return const [];
  final rows = sheet.rows;
  if (rows.isEmpty) return const [];
  final first = rows.first.isEmpty ? null : rows.first.first?.value?.toString();
  return first == headerFirstCell ? rows.skip(1) : rows;
}

List<CellValue?> _textRow(List<String> values) =>
    values.map<CellValue?>(TextCellValue.new).toList();

String? _text(List<Data?> row, int i) =>
    i < row.length ? row[i]?.value?.toString() : null;

String? _blankToNull(String? s) => (s == null || s.isEmpty) ? null : s;

double? _num(List<Data?> row, int i) {
  final v = i < row.length ? row[i]?.value : null;
  return switch (v) {
    IntCellValue() => v.value.toDouble(),
    DoubleCellValue() => v.value,
    TextCellValue() => double.tryParse(v.value.toString()),
    _ => null,
  };
}

int? _int(List<Data?> row, int i) {
  final v = i < row.length ? row[i]?.value : null;
  return switch (v) {
    IntCellValue() => v.value,
    DoubleCellValue() => v.value.toInt(),
    TextCellValue() => int.tryParse(v.value.toString()),
    _ => null,
  };
}

/// A TRUE/FALSE cell, or its text after a round-trip through another app.
/// Blank or unreadable is false.
bool _bool(List<Data?> row, int i) {
  final v = i < row.length ? row[i]?.value : null;
  return switch (v) {
    BoolCellValue() => v.value,
    TextCellValue() => v.value.toString().trim().toLowerCase() == 'true',
    IntCellValue() => v.value != 0,
    _ => false,
  };
}

/// Stand-in for a category or budget date missing from a hand-edited sheet.
final DateTime _unknownDate = DateTime.fromMillisecondsSinceEpoch(0);

/// Reads a date written as ISO-8601 text — or, after the workbook was re-saved
/// in Excel / Google Sheets, a real date cell. Date cells are read as local
/// time: their text form is UTC, which would shift the entry's time. Returns
/// null when the cell is blank or unreadable.
DateTime? _date(List<Data?> row, int i) {
  final v = i < row.length ? row[i]?.value : null;
  return switch (v) {
    DateTimeCellValue() => v.asDateTimeLocal(),
    DateCellValue() => v.asDateTimeLocal(),
    TextCellValue() => DateTime.tryParse(v.value.toString().trim()),
    _ => null,
  };
}

/// Fills a missing createdAt / updatedAt from the other, so one blank cell
/// doesn't lose the row.
(DateTime?, DateTime?) _datePair(DateTime? createdAt, DateTime? updatedAt) =>
    (createdAt ?? updatedAt, updatedAt ?? createdAt);
