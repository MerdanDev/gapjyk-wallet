import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

CounterCategory _category({
  String uuid = 'c1',
  String name = 'Food',
  CategoryType type = CategoryType.expense,
}) {
  return CounterCategory(
    uuid: uuid,
    name: name,
    type: type,
    colorCode: 4289572686,
    iconCode: 57946,
    createdAt: DateTime.parse('2024-04-22 19:53:33.549989'),
    updatedAt: DateTime.parse('2024-04-25 17:05:17.817019'),
  );
}

void main() {
  group('encodeBackup / decodeBackup (xlsx workbook)', () {
    test('round-trips entries, categories, budgets and currency', () {
      final food = _category();
      final unused = _category(uuid: 'c2', name: 'Savings');
      final entry = IncomeExpense(
        uuid: 'e1',
        amountCents: -1250,
        description: 'lunch, coffee\nand cake',
        categoryUuid: food.uuid,
        createdAt: DateTime.parse('2024-05-16 14:06:52.958501'),
        updatedAt: DateTime.parse('2024-05-16 14:06:52.958501'),
      );
      final budget = CategoryBudget(
        categoryUuid: 'c1',
        limitCents: 30000,
        createdAt: DateTime.parse('2024-05-01 00:00:00.000'),
        updatedAt: DateTime.parse('2024-05-01 00:00:00.000'),
      );

      final bytes = encodeBackup(
        currency: r'$',
        categories: [food, unused],
        budgets: [budget],
        entries: [entry],
      );
      // The workbook is a real .xlsx (ZIP container starting with "PK").
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);

      final restored = decodeBackup(bytes);

      expect(restored.currency, r'$');
      // The unused category (no transaction) survives the round-trip.
      expect(restored.categories.map((c) => c.uuid), ['c1', 'c2']);
      expect(restored.categories.first.name, 'Food');
      expect(restored.categories.first.iconCode, 57946);
      expect(restored.categories.first.colorCode, 4289572686);

      expect(restored.budgets.single.categoryUuid, 'c1');
      expect(restored.budgets.single.limitCents, 30000);

      final e = restored.entries.single;
      expect(e.uuid, 'e1');
      expect(e.amountCents, -1250);
      // Commas and newlines live natively in a spreadsheet cell.
      expect(e.description, 'lunch, coffee\nand cake');
      // The transaction refers to its category by the categoryUuid column.
      expect(e.categoryUuid, 'c1');
      expect(e.createdAt, DateTime.parse('2024-05-16 14:06:52.958501'));
    });

    test('amounts and limits are written as decimals, not cents', () {
      // Older app versions and spreadsheet formulas read decimal units.
      final bytes = encodeBackup(
        currency: 'TMT',
        categories: [_category()],
        budgets: [
          CategoryBudget(
            categoryUuid: 'c1',
            limitCents: 12050,
            createdAt: DateTime(2024),
            updatedAt: DateTime(2024),
          ),
        ],
        entries: [
          IncomeExpense(
            uuid: 'e1',
            amountCents: -1250,
            createdAt: DateTime(2024),
            updatedAt: DateTime(2024),
          ),
        ],
      );
      final excel = Excel.decodeBytes(bytes);
      double? cell(String sheet) {
        final value = excel[sheet].rows[1][1]?.value;
        return value is DoubleCellValue ? value.value : null;
      }

      expect(cell('Transactions'), -12.5);
      expect(cell('Budgets'), 120.5);
    });

    test('delete markers round-trip; older workbooks have none', () {
      final deletion = EntryDeletion(
        uuid: 'gone',
        deletedAt: DateTime.parse('2024-06-01 08:30:00.123456'),
      );
      final bytes = encodeBackup(
        currency: 'TMT',
        categories: const [],
        budgets: const [],
        entries: const [],
        deletions: [deletion],
      );
      expect(decodeBackup(bytes).deletions, equals([deletion]));

      // A version-2 workbook, written before the sheet existed.
      final excel = Excel.decodeBytes(bytes)..delete('Deleted');
      expect(decodeBackup(excel.encode()!).deletions, isEmpty);
    });

    test('empty backup produces a readable workbook with no data', () {
      final bytes = encodeBackup(
        currency: 'TMT',
        categories: [],
        budgets: [],
        entries: [],
      );
      final restored = decodeBackup(bytes);
      expect(restored.currency, 'TMT');
      expect(restored.categories, isEmpty);
      expect(restored.budgets, isEmpty);
      expect(restored.entries, isEmpty);
    });

    test('a category with no icon/color round-trips as null', () {
      final minimal = CounterCategory(
        uuid: 'c9',
        name: 'Aýlyk',
        type: CategoryType.income,
        createdAt: DateTime.parse('2024-05-11 14:02:21.045416'),
        updatedAt: DateTime.parse('2024-05-11 14:02:21.045416'),
      );
      final restored = decodeBackup(
        encodeBackup(
          currency: '',
          categories: [minimal],
          budgets: [],
          entries: [],
        ),
      );
      expect(restored.categories.single.iconCode, isNull);
      expect(restored.categories.single.colorCode, isNull);
      expect(restored.categories.single.type, CategoryType.income);
      // Not a subcategory, not archived: also what older files read as.
      expect(restored.categories.single.parentUuid, isNull);
      expect(restored.categories.single.archived, isFalse);
    });

    test('a subcategory keeps its parent, an archived category its flag', () {
      final at = DateTime(2025, 6, 7, 8);
      final parent = CounterCategory(
        uuid: 'food',
        name: 'Food',
        type: CategoryType.expense,
        archived: true,
        createdAt: at,
        updatedAt: at,
      );
      final child = CounterCategory(
        uuid: 'coffee',
        name: 'Coffee',
        type: CategoryType.expense,
        parentUuid: 'food',
        createdAt: at,
        updatedAt: at,
      );
      final restored = decodeBackup(
        encodeBackup(
          currency: '',
          categories: [parent, child],
          budgets: [],
          entries: [],
        ),
      );
      expect(restored.categories, equals([parent, child]));
    });
  });

  group('decodeBackup (legacy CSV fallback)', () {
    final rows = [
      [
        'u1',
        '-50',
        '',
        'Taksi',
        '2024-05-16 14:06:52.958501',
        '2024-05-16 14:06:52.958501',
      ].join(','),
      [
        'u2',
        '500',
        '',
        'Algy',
        '2024-05-11 14:00:49.604038',
        '2024-05-08 12:04:27.255515',
      ].join(','),
    ];

    test('parses one-transaction-per-line CSV exported by older versions', () {
      final restored = decodeBackup(utf8.encode('${rows.join('\n')}\n'));
      expect(restored.entries.map((e) => e.uuid), ['u1', 'u2']);
      expect(restored.entries.first.description, 'Taksi');
      // A legacy CSV carries only transactions.
      expect(restored.categories, isEmpty);
      expect(restored.budgets, isEmpty);
      expect(restored.currency, isNull);
    });

    test('skips blank lines instead of aborting the restore', () {
      final restored = decodeBackup(utf8.encode('${rows.first}\n\n'));
      expect(restored.entries, hasLength(1));
    });

    test('lists the categories its lines embed, once each', () {
      final food = _category();
      String withFood(String row) => [row, ...food.toListString()].join(',');
      final csv = [withFood(rows[0]), withFood(rows[1])].join('\n');

      final restored = decodeBackup(utf8.encode(csv));

      // Entries now only refer to their category, so the category has to
      // come through as a record of its own or the restore would drop it.
      expect(restored.categories, equals([food]));
      expect(restored.entries.map((e) => e.categoryUuid), ['c1', 'c1']);
    });
  });

  // A hand-edited or re-saved workbook: one bad row used to abort the whole
  // restore (a blank date threw) or restore garbage (a blank amount became 0).
  group('decodeBackup (hand-edited workbook)', () {
    /// A workbook with only a Transactions sheet holding [rows] under our
    /// header: uuid, amount, description, categoryUuid, createdAt, updatedAt.
    List<int> workbook(List<List<CellValue?>> rows) {
      final excel = Excel.createExcel();
      final sheet = excel['Transactions']
        ..appendRow(
          [
            'uuid',
            'amount',
            'description',
            'categoryUuid',
            'createdAt',
            'updatedAt',
          ].map(TextCellValue.new).toList(),
        );
      rows.forEach(sheet.appendRow);
      excel.delete('Sheet1');
      return excel.encode()!;
    }

    /// One Transactions row; omitted cells are left blank.
    List<CellValue?> row(
      String uuid, {
      double? amount,
      CellValue? createdAt,
      CellValue? updatedAt,
    }) =>
        [
          TextCellValue(uuid),
          if (amount == null) null else DoubleCellValue(amount),
          null,
          null,
          createdAt,
          updatedAt,
        ];

    const iso = '2024-05-16T14:06:52.000';
    final isoCell = TextCellValue(iso);

    test('a row without any date is skipped and counted; the rest restore', () {
      final restored = decodeBackup(
        workbook([
          row('ok', amount: -5, createdAt: isoCell, updatedAt: isoCell),
          row('no-dates', amount: -1),
        ]),
      );

      expect(restored.entries.map((e) => e.uuid), ['ok']);
      expect(restored.skippedRows, 1);
    });

    test('a row without an amount is skipped instead of restoring as 0', () {
      final restored = decodeBackup(
        workbook([row('no-amount', createdAt: isoCell, updatedAt: isoCell)]),
      );

      expect(restored.entries, isEmpty);
      expect(restored.skippedRows, 1);
    });

    test('one missing date is filled from the other', () {
      final restored = decodeBackup(
        workbook([row('half', amount: -5, updatedAt: isoCell)]),
      );

      final entry = restored.entries.single;
      expect(entry.createdAt, DateTime.parse(iso));
      expect(entry.updatedAt, DateTime.parse(iso));
    });

    test('real date cells (after re-saving in Excel) read as local time', () {
      const cell = DateTimeCellValue(
        year: 2024,
        month: 5,
        day: 16,
        hour: 14,
        minute: 6,
      );
      final restored = decodeBackup(
        workbook([row('dated', amount: -5, createdAt: cell, updatedAt: cell)]),
      );

      // Local, not UTC: a UTC read would shift the entry's time of day.
      expect(restored.entries.single.updatedAt, DateTime(2024, 5, 16, 14, 6));
    });

    test('a clean workbook reports no skipped rows', () {
      final restored = decodeBackup(
        workbook([
          row('ok', amount: -5, createdAt: isoCell, updatedAt: isoCell),
        ]),
      );
      expect(restored.skippedRows, 0);
    });
  });

  group('decodeBackup (errors)', () {
    test('a malformed legacy CSV line is skipped, not fatal', () {
      const stamp = '2024-05-16 14:06:52.958501';
      const good = 'u1,-50,,Taksi,$stamp,$stamp';
      final restored = decodeBackup(utf8.encode('$good\nu2,not-a-number\n'));

      expect(restored.entries.map((e) => e.uuid), ['u1']);
      expect(restored.skippedRows, 1);
    });

    test('throws on a file that is neither a workbook nor valid CSV', () {
      expect(
        () => decodeBackup(utf8.encode('not a real backup')),
        throwsA(isA<Object>()),
      );
    });
  });
}
