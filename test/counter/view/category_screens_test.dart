import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/category_colors.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/presentation/category_select_screen.dart';
import 'package:wallet/counter/presentation/widgets/add_category_dialog.dart';
import 'package:wallet/home/presentation/category_screen.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  /// Pumps a button that pushes [screen], then pushes it, so the screen has a
  /// route to pop back to.
  Future<void> push(WidgetTester tester, Widget screen) async {
    await tester.pumpApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => screen),
          ),
          child: const Text('open'),
        ),
      ),
      app: app,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('CategorySelectScreen', () {
    final target = CounterCategory(
      uuid: 'select-target',
      name: 'Target',
      type: CategoryType.expense,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

    testWidgets('lists same-type entries from other categories and moves them',
        (tester) async {
      final expense = await tester.runAsync(() async {
        final bloc = app.bloc
          ..add(IncomeExpenseEvent(amountCents: -700, description: 'lunch'))
          ..add(IncomeExpenseEvent(amountCents: 3000, description: 'salary'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return bloc.state.entries.firstWhere((e) => e.amountCents < 0);
      });

      await push(tester, CategorySelectScreen(category: target));

      // Regression: the screen listed only uncategorized entries, which no
      // longer exist, so it was always empty.
      expect(find.text('lunch'), findsOneWidget);
      expect(find.text('salary'), findsNothing);

      await tester.tap(find.byIcon(Icons.check_box_outline_blank_outlined));
      // Let the FAB finish scaling in; mid-animation it can't be hit.
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      final moved = app.bloc.state.entries.firstWhere(
        (e) => e.uuid == expense!.uuid,
      );
      expect(moved.categoryUuid, equals(target.uuid));
      expect(find.byType(CategorySelectScreen), findsNothing);
    });
  });

  group('AddCounterCategoryDialog', () {
    testWidgets('editing never saves a blank name', (tester) async {
      final cubit = app.categories
        ..addCategory(name: 'Keep me', type: CategoryType.expense);
      final category = cubit.state.lastWhere((c) => c.name == 'Keep me');

      await push(
        tester,
        AddCounterCategoryDialog(isMinus: true, value: category),
      );
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final current = cubit.state.firstWhere((c) => c.uuid == category.uuid);
      expect(current.name, equals('Keep me'));
      expect(find.byType(AddCounterCategoryDialog), findsOneWidget);
    });
  });

  group('CategoryScreen', () {
    /// The ⋮ menu of the row showing [name].
    Finder menuOf(String name) => find.descendant(
          of: find.ancestor(
            of: find.text(name),
            matching: find.byType(ListTile),
          ),
          matching: find.byIcon(Icons.more_vert),
        );

    testWidgets('a swipe archives a category, and Undo brings it back',
        (tester) async {
      await tester.pumpApp(const CategoryScreen(), app: app);
      final uuid = defaultCategoryUuid('groceries');

      await tester.drag(find.text('Groceries'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(app.categories.byUuid(uuid)?.archived, isTrue);
      // The archived section is below the active ones.
      await tester.scrollUntilVisible(
        find.text('Archived (1)'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ReorderableListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Archived (1)'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(app.categories.byUuid(uuid)?.archived, isFalse);
      expect(find.text('Archived (1)', skipOffstage: false), findsNothing);
      expect(find.text('Groceries', skipOffstage: false), findsOneWidget);
    });

    testWidgets('merges a category into another after confirming',
        (tester) async {
      await tester.pumpApp(const CategoryScreen(), app: app);

      await tester.tap(menuOf('Groceries'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Merge into…'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Food & Drinks'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
      await tester.pumpAndSettle();

      expect(app.categories.byUuid(defaultCategoryUuid('groceries')), isNull);
      expect(find.text('Groceries'), findsNothing);
    });

    testWidgets('adds a subcategory under its parent', (tester) async {
      await tester.pumpApp(const CategoryScreen(), app: app);

      await tester.tap(menuOf('Transport'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add subcategory'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Bus');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final bus = app.categories.state.last;
      expect(bus.name, equals('Bus'));
      expect(bus.parentUuid, equals(defaultCategoryUuid('transport')));
      // Shown right under its parent.
      expect(
        tester.getTopLeft(find.text('Bus')).dy,
        greaterThan(tester.getTopLeft(find.text('Transport')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Bus')).dy,
        lessThan(tester.getTopLeft(find.text('Shopping')).dy),
      );
    });

    testWidgets('lists income categories on their own tab', (tester) async {
      await tester.pumpApp(const CategoryScreen(), app: app);
      expect(find.text('Salary'), findsNothing);

      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();

      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Groceries'), findsNothing);
    });
  });

  testWidgets('a preset colour is picked in one tap', (tester) async {
    await push(tester, const AddCounterCategoryDialog(isMinus: true));
    await tester.enterText(find.byType(TextField), 'Pets');
    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();
    final teal = kCategoryPalette[8];

    await tester.tap(find.byKey(ValueKey('palette-$teal')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final pets = app.categories.state.last;
    expect(pets.name, equals('Pets'));
    expect(pets.colorCode, equals(Colors.teal.toARGB32()));
  });
}
