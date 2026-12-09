import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/domain/category_tree.dart';
import 'package:wallet/counter/domain/counter_category.dart';

void main() {
  final t = DateTime(2025);
  CounterCategory cat(
    String uuid, {
    String? parent,
    String? nameKey,
    String? name,
    CategoryType type = CategoryType.expense,
  }) =>
      CounterCategory(
        uuid: uuid,
        name: name ?? uuid,
        nameKey: nameKey,
        type: type,
        parentUuid: parent,
        createdAt: t,
        updatedAt: t,
      );
  List<String> uuids(List<CounterCategory> list) =>
      [for (final c in list) c.uuid];

  group('treeOrder', () {
    test('puts subcategories under their parent, each in list order', () {
      final list = [
        cat('coffee', parent: 'food'),
        cat('food'),
        cat('bus', parent: 'transport'),
        cat('transport'),
        cat('lunch', parent: 'food'),
      ];
      expect(
        uuids(treeOrder(list)),
        equals(['food', 'coffee', 'lunch', 'transport', 'bus']),
      );
    });

    test('shows a subcategory whose parent is missing as top-level', () {
      expect(
        uuids(treeOrder([cat('a'), cat('orphan', parent: 'gone')])),
        equals(['a', 'orphan']),
      );
    });
  });

  group('moveInTree', () {
    // food(coffee, lunch), transport(bus), rent
    final rows = treeOrder([
      cat('food'),
      cat('coffee', parent: 'food'),
      cat('lunch', parent: 'food'),
      cat('transport'),
      cat('bus', parent: 'transport'),
      cat('rent'),
    ]);

    test('moves a top-level category with its subcategories', () {
      // "food" dropped at the end.
      expect(
        moveInTree(rows, 0, rows.length),
        equals(['transport', 'bus', 'rent', 'food', 'coffee', 'lunch']),
      );
      // "rent" dropped before "food".
      expect(
        moveInTree(rows, 5, 0),
        equals(['rent', 'food', 'coffee', 'lunch', 'transport', 'bus']),
      );
    });

    test('a top-level category dropped inside a group lands after it', () {
      // "rent" dropped between "coffee" and "lunch".
      expect(
        moveInTree(rows, 5, 2),
        equals(['food', 'coffee', 'lunch', 'rent', 'transport', 'bus']),
      );
    });

    test('a subcategory moves only among its siblings', () {
      // "lunch" before "coffee".
      expect(
        moveInTree(rows, 2, 1),
        equals(['food', 'lunch', 'coffee', 'transport', 'bus', 'rent']),
      );
      // "coffee" dropped past its group, at the very end: last sibling.
      expect(
        moveInTree(rows, 1, rows.length),
        equals(['food', 'lunch', 'coffee', 'transport', 'bus', 'rent']),
      );
      // "lunch" dropped above its parent: first sibling.
      expect(
        moveInTree(rows, 2, 0),
        equals(['food', 'lunch', 'coffee', 'transport', 'bus', 'rent']),
      );
    });
  });

  group('isSameCategory', () {
    test('matches unedited defaults by key, whatever their uuid', () {
      expect(
        isSameCategory(
          cat('a', nameKey: 'foodDrinks'),
          cat('b', nameKey: 'foodDrinks'),
        ),
        isTrue,
      );
      expect(
        isSameCategory(
          cat('a', nameKey: 'foodDrinks'),
          cat('b', nameKey: 'groceries'),
        ),
        isFalse,
      );
    });

    test('matches user names ignoring case and spacing', () {
      expect(
        isSameCategory(cat('a', name: 'Coffee'), cat('b', name: ' coffee ')),
        isTrue,
      );
      // A renamed default is not the default it came from.
      expect(
        isSameCategory(
          cat('a', name: 'Food & Drinks', nameKey: 'foodDrinks'),
          cat('b', name: 'Food & Drinks'),
        ),
        isFalse,
      );
    });

    test('needs the same type and parent', () {
      expect(
        isSameCategory(
          cat('a', name: 'Gifts'),
          cat('b', name: 'Gifts', type: CategoryType.income),
        ),
        isFalse,
      );
      expect(
        isSameCategory(
          cat('a', name: 'Coffee', parent: 'food'),
          cat('b', name: 'Coffee'),
        ),
        isFalse,
      );
    });
  });
}
