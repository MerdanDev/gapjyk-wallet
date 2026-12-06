import 'dart:ui';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/l10n/l10n.dart';

import '../helpers/helpers.dart';

void main() {
  setUp(resetAppState);

  final ru = lookupAppLocalizations(const Locale('ru'));
  final en = lookupAppLocalizations(const Locale('en'));

  CounterCategory category({String name = 'Rent', String? nameKey}) =>
      CounterCategory(
        uuid: 'c',
        name: name,
        nameKey: nameKey,
        type: CategoryType.expense,
        createdAt: DateTime(2024),
        updatedAt: DateTime(2024),
      );

  test('every default key has a translation', () {
    for (final MapEntry(:key, :value) in kDefaultCategoryKeys.entries) {
      final c = category(name: value, nameKey: key);
      // Regression: defaults were stored and shown in English only.
      expect(c.displayName(ru), isNot(equals(value)), reason: key);
      expect(c.displayName(en), equals(value), reason: key);
    }
  });

  test('a category without a key shows its stored name', () {
    final custom = category(name: 'Аренда квартиры');
    expect(custom.displayName(ru), equals('Аренда квартиры'));
  });

  test('seeded defaults carry their keys', () {
    final keys = buildDefaultCategories().map((c) => c.nameKey).toSet();
    expect(keys, containsAll(kDefaultCategoryKeys.keys));
  });

  test('data saved before keys existed gets them from the English name', () {
    final map = category().toMap()..remove('nameKey');
    expect(CounterCategory.fromMap(map).nameKey, equals('rent'));
    // A stored null (a renamed default) stays null.
    final renamed = category().toMap();
    expect(CounterCategory.fromMap(renamed).nameKey, isNull);
  });

  test('renaming drops the key; other edits keep it', () {
    final cubit = CounterCategoryCubit.instance;
    final before = cubit.state;
    addTearDown(() => cubit.replaceAll(before));
    final rent = before.firstWhere((c) => c.nameKey == 'rent');

    cubit.updateCategory(uuid: rent.uuid, colorCode: 0xFF000000);
    expect(
      cubit.state.firstWhere((c) => c.uuid == rent.uuid).nameKey,
      equals('rent'),
    );

    cubit.updateCategory(uuid: rent.uuid, name: 'Flat');
    final renamed = cubit.state.firstWhere((c) => c.uuid == rent.uuid);
    expect(renamed.nameKey, isNull);
    expect(renamed.displayName(ru), equals('Flat'));
  });

  test('backups keep the key, and older backups infer it', () {
    final bytes = encodeBackup(
      currency: r'$',
      categories: [
        category(nameKey: 'rent'),
        category(name: 'Gifts').copyWith(uuid: 'renamed'),
      ],
      budgets: const [],
      entries: const [],
    );
    final restored = decodeBackup(bytes).categories;
    expect(restored.first.nameKey, equals('rent'));
    // Written without a key, but it has a default's English name.
    expect(restored.last.nameKey, equals('gifts'));

    // A workbook from before the column existed.
    final excel = Excel.decodeBytes(bytes);
    final sheet = excel['Categories'];
    for (var r = 0; r < sheet.maxRows; r++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: r),
        null,
      );
    }
    final old = decodeBackup(excel.encode()!).categories;
    expect(old.first.nameKey, equals('rent'));
  });
}
