import 'package:flutter/material.dart';
import 'package:wallet/counter/domain/counter_category.dart';

/// Lightweight template describing a default category before it is
/// materialised into a [CounterCategory] (with uuid and timestamps).
class _DefaultCategory {
  const _DefaultCategory(
    this.key,
    this.name,
    this.type,
    this.icon,
    this.color,
  );

  /// Translation key, stored on the category as `nameKey`.
  final String key;
  final String name;
  final CategoryType type;
  final IconData icon;
  final Color color;
}

/// Stable uuids for the fallback categories assigned when an entry has no
/// category selected. Kept fixed so migration and the empty-state lookup can
/// reference them reliably.
const String kDefaultExpenseCategoryUuid = 'default-expense';
const String kDefaultIncomeCategoryUuid = 'default-income';

const List<_DefaultCategory> _defaults = <_DefaultCategory>[
  // Expenses
  _DefaultCategory(
    'foodDrinks',
    'Food & Drinks',
    CategoryType.expense,
    Icons.restaurant,
    Colors.orange,
  ),
  _DefaultCategory(
    'groceries',
    'Groceries',
    CategoryType.expense,
    Icons.local_grocery_store,
    Colors.green,
  ),
  _DefaultCategory(
    'transport',
    'Transport',
    CategoryType.expense,
    Icons.directions_car,
    Colors.blue,
  ),
  _DefaultCategory(
    'shopping',
    'Shopping',
    CategoryType.expense,
    Icons.shopping_bag,
    Colors.pink,
  ),
  _DefaultCategory(
    'bills',
    'Bills & Utilities',
    CategoryType.expense,
    Icons.receipt_long,
    Colors.teal,
  ),
  _DefaultCategory(
    'rent',
    'Rent',
    CategoryType.expense,
    Icons.home,
    Colors.brown,
  ),
  _DefaultCategory(
    'health',
    'Health',
    CategoryType.expense,
    Icons.local_hospital,
    Colors.red,
  ),
  _DefaultCategory(
    'entertainment',
    'Entertainment',
    CategoryType.expense,
    Icons.movie,
    Colors.purple,
  ),
  _DefaultCategory(
    'education',
    'Education',
    CategoryType.expense,
    Icons.school,
    Colors.indigo,
  ),
  _DefaultCategory(
    'travel',
    'Travel',
    CategoryType.expense,
    Icons.flight,
    Colors.cyan,
  ),
  // Income
  _DefaultCategory(
    'salary',
    'Salary',
    CategoryType.income,
    Icons.payments,
    Colors.green,
  ),
  _DefaultCategory(
    'business',
    'Business',
    CategoryType.income,
    Icons.business_center,
    Colors.blue,
  ),
  _DefaultCategory(
    'investments',
    'Investments',
    CategoryType.income,
    Icons.trending_up,
    Colors.teal,
  ),
  _DefaultCategory(
    'gifts',
    'Gifts',
    CategoryType.income,
    Icons.card_giftcard,
    Colors.pink,
  ),
];

/// Translation key of the fallback "Other" categories (both types).
const String kOtherCategoryKey = 'other';

/// English name of every default category by its translation key.
final Map<String, String> kDefaultCategoryKeys = {
  kOtherCategoryKey: 'Other',
  for (final d in _defaults) d.key: d.name,
};

/// The translation key of the default category named [name] in English, or
/// null. Recognises untouched defaults in data saved before keys were stored.
String? defaultCategoryKeyFor(String name) {
  for (final entry in kDefaultCategoryKeys.entries) {
    if (entry.value == name) return entry.key;
  }
  return null;
}

/// The fallback "Other" categories, one per type, assigned to entries that
/// have no category selected. They carry [kDefaultExpenseCategoryUuid] /
/// [kDefaultIncomeCategoryUuid] so they can be looked up by a stable identity.
CounterCategory _buildDefaultCategory(CategoryType type, DateTime now) {
  return CounterCategory(
    uuid: type == CategoryType.expense
        ? kDefaultExpenseCategoryUuid
        : kDefaultIncomeCategoryUuid,
    name: 'Other',
    nameKey: kOtherCategoryKey,
    type: type,
    iconCode: Icons.more_horiz.codePoint,
    colorCode: Colors.grey.toARGB32(),
    createdAt: now,
    updatedAt: now,
  );
}

/// Returns the fallback category for [type], reusing the one already present in
/// [categories] when available so embedded copies stay in sync with edits.
CounterCategory defaultCategoryFor(
  CategoryType type,
  List<CounterCategory> categories,
) {
  final uuid = type == CategoryType.expense
      ? kDefaultExpenseCategoryUuid
      : kDefaultIncomeCategoryUuid;
  for (final category in categories) {
    if (category.uuid == uuid) {
      return category;
    }
  }
  return _buildDefaultCategory(type, DateTime.now());
}

/// The fixed uuid a default category is seeded with. Every install seeds the
/// same ones, so a backup restored into a fresh install (or onto another
/// device) matches them instead of adding a second copy. Installs seeded
/// before this used random uuids; restores match those by `nameKey`.
String defaultCategoryUuid(String key) => 'default-$key';

/// Builds the list of categories pre-populated on first launch so the user
/// does not have to set everything up by hand.
List<CounterCategory> buildDefaultCategories() {
  final now = DateTime.now();
  return [
    _buildDefaultCategory(CategoryType.expense, now),
    _buildDefaultCategory(CategoryType.income, now),
    ..._defaults.map(
      (d) => CounterCategory(
        uuid: defaultCategoryUuid(d.key),
        name: d.name,
        nameKey: d.key,
        type: d.type,
        iconCode: d.icon.codePoint,
        colorCode: d.color.toARGB32(),
        createdAt: now,
        updatedAt: now,
      ),
    ),
  ];
}
