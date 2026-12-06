import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/category_select_screen.dart';
import 'package:wallet/counter/presentation/widgets/add_category_dialog.dart';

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
}
