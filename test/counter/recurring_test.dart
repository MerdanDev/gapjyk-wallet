import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/home/presentation/recurring_page.dart';

import '../helpers/helpers.dart';

RecurringEntry _rule(
  Recurrence repeats,
  DateTime anchor, {
  String uuid = 'rent',
  DateTime? next,
  int amountCents = -30000,
  bool paused = false,
  bool deleted = false,
  DateTime? updatedAt,
}) =>
    RecurringEntry(
      uuid: uuid,
      amountCents: amountCents,
      description: 'Rent',
      repeats: repeats,
      anchorAt: anchor,
      nextAt: next ?? anchor,
      paused: paused,
      deleted: deleted,
      createdAt: anchor,
      updatedAt: updatedAt ?? anchor,
    );

void main() {
  group('RecurringEntry', () {
    test('a rule for the 31st uses the last day of shorter months', () {
      final rule = _rule(Recurrence.monthly, DateTime(2027, 1, 31, 9));
      expect(rule.dueAt(DateTime(2027, 5)), [
        DateTime(2027, 1, 31, 9),
        DateTime(2027, 2, 28, 9),
        DateTime(2027, 3, 31, 9),
        DateTime(2027, 4, 30, 9),
      ]);
    });

    test('29 February falls on the 28th in other years', () {
      final rule = _rule(Recurrence.yearly, DateTime(2024, 2, 29));
      expect(rule.firstAfter(DateTime(2024, 3)), DateTime(2025, 2, 28));
      expect(rule.firstAfter(DateTime(2027, 3)), DateTime(2028, 2, 29));
    });

    test('firstAfter is the earliest later occurrence, near and far', () {
      final anchor = DateTime(2024, 1, 31, 8, 30);
      for (final repeats in Recurrence.values) {
        final rule = _rule(repeats, anchor);
        // Walked one by one, compared with the jump straight to it.
        var at = anchor;
        final end = DateTime(2030);
        while (at.isBefore(end)) {
          final next = rule.firstAfter(at);
          expect(next.isAfter(at), isTrue);
          expect(
            rule.firstAfter(next.subtract(const Duration(microseconds: 1))),
            next,
          );
          expect((next.hour, next.minute), (8, 30));
          at = next;
        }
        expect(rule.firstAfter(DateTime(2020)), anchor);
      }
    });

    test('is due from its exact time; not when paused or deleted', () {
      final at = DateTime(2027, 1, 1, 9);
      final early = at.subtract(const Duration(minutes: 1));
      expect(_rule(Recurrence.weekly, at).dueAt(early), isEmpty);
      expect(_rule(Recurrence.weekly, at).dueAt(at), [at]);
      expect(_rule(Recurrence.weekly, at, paused: true).dueAt(at), isEmpty);
      expect(_rule(Recurrence.weekly, at, deleted: true).dueAt(at), isEmpty);
    });
  });

  group('RecurringCubit', () {
    late AppDependencies app;
    late DateTime now;
    setUp(() async {
      app = await createTestApp();
      now = DateTime.now();
    });
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 20));
    DateTime daysAgo(int n) =>
        DateTime(now.year, now.month, now.day - n, now.hour, now.minute);

    test('adds every missed occurrence once, with its own date', () async {
      await app.recurring.replaceAll([_rule(Recurrence.daily, daysAgo(3))]);
      await settle();
      expect(
        app.bloc.state.entries.map((e) => e.occurredAt),
        [daysAgo(3), daysAgo(2), daysAgo(1), daysAgo(0)],
      );
      expect(app.bloc.state.balanceCents, -120000);
      // The fallback category, as for any entry without one.
      expect(app.bloc.state.entries.first.categoryUuid, isNotNull);
      expect(app.recurring.state.single.nextAt.isAfter(now), isTrue);
      expect(app.repository.getRecurringEntries(), app.recurring.state);

      await app.recurring.postDue();
      await Future.wait([app.recurring.postDue(), app.recurring.postDue()]);
      expect(app.bloc.state.entries, hasLength(4));
    });

    test('an occurrence the user deleted does not come back', () async {
      final rule = _rule(Recurrence.daily, daysAgo(1));
      await app.recurring.replaceAll([rule]);
      app.bloc.add(RemoveEvent(rule.entryUuid(daysAgo(1))));
      await settle();
      // An older backup, from before either was added.
      await app.recurring.replaceAll([rule]);
      await settle();
      expect(
        app.bloc.state.entries.map((e) => e.uuid),
        [rule.entryUuid(daysAgo(0))],
      );
    });

    test('resuming skips what was missed while paused', () async {
      await app.recurring.replaceAll(
        [_rule(Recurrence.daily, daysAgo(5), paused: true)],
      );
      app.recurring.setPaused('rent', paused: false);
      await app.recurring.postDue();
      expect(app.bloc.state.entries, isEmpty);
      expect(app.recurring.state.single.nextAt.isAfter(now), isTrue);
    });

    test('an edit keeps the 31st unless the date is changed', () async {
      final next = DateTime(now.year + 1, 2, 28, 9);
      await app.recurring.replaceAll([
        _rule(Recurrence.monthly, DateTime(now.year, 1, 31, 9), next: next),
      ]);
      await app.recurring.edit(
        'rent',
        amountCents: -100,
        repeats: Recurrence.monthly,
        next: next,
      );
      var rule = app.recurring.state.single;
      expect((rule.amountCents, rule.description), (-100, null));
      expect(rule.firstAfter(next).day, 31);

      final moved = DateTime(now.year + 1, 2, 10, 9);
      await app.recurring.edit(
        'rent',
        amountCents: -100,
        repeats: Recurrence.monthly,
        next: moved,
      );
      rule = app.recurring.state.single;
      expect(rule.firstAfter(moved), DateTime(now.year + 1, 3, 10, 9));
    });

    test('a merge keeps the latest change, a deletion included', () async {
      final future = DateTime(now.year + 1, 1, 5);
      final rule = _rule(Recurrence.monthly, future, updatedAt: daysAgo(9));
      await app.recurring.replaceAll([rule]);
      app.recurring.delete('rent');
      await app.recurring.restoreBackup([rule]);
      expect(app.recurring.active, isEmpty);

      final newer = _rule(
        Recurrence.monthly,
        future,
        amountCents: -5,
        updatedAt: now.add(const Duration(minutes: 1)),
      );
      await app.recurring.restoreBackup([newer]);
      expect(app.recurring.active, [newer]);
    });

    test('follows a merged category', () async {
      final categories = app.categories.activeOf(CategoryType.expense);
      final (from, to) = (categories[1].uuid, categories[2].uuid);
      app.recurring.add(
        amountCents: -1,
        repeats: Recurrence.weekly,
        first: now.add(const Duration(days: 1)),
        categoryUuid: from,
      );
      app.categories.mergeCategory(sourceUuid: from, targetUuid: to);
      await settle();
      expect(app.recurring.state.single.categoryUuid, to);
    });

    test('a backup carries the rules; one without them keeps ours', () async {
      final rules = [
        _rule(Recurrence.yearly, DateTime(now.year + 1), paused: true),
        _rule(Recurrence.daily, DateTime(now.year), uuid: 'x', deleted: true),
      ];
      await app.recurring.replaceAll(rules);
      final backup = decodeBackup(app.backup.encodeCurrent());
      expect(backup.recurring, rules);
      expect(backup.skippedRows, 0);

      app.backup.restore(const BackupData(), replace: true);
      await settle();
      expect(app.recurring.state, rules);
      await app.recurring.replaceAll([]);
      app.backup.restore(backup, replace: true);
      await settle();
      expect(app.recurring.state, rules);
    });
  });

  group('screens', () {
    late AppDependencies app;
    setUp(() async => app = await createTestApp());

    testWidgets('a new transaction can repeat', (tester) async {
      await tester.pumpApp(const IncomeExpenseDialog(isMinus: true), app: app);
      await tester.enterText(find.byType(TextField).first, '300');
      await tester.ensureVisible(find.text('Repeat: Never'));
      await tester.tap(find.text('Repeat: Never'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every month'));
      await tester.pumpAndSettle();
      expect(find.text('Repeat: Every month'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(app.bloc.state.entries.single.amountCents, -30000);
      final rule = app.recurring.active.single;
      expect((rule.amountCents, rule.repeats), (-30000, Recurrence.monthly));
      expect(rule.nextAt.isAfter(DateTime.now()), isTrue);
    });

    testWidgets('the page lists, pauses, edits and deletes a rule',
        (tester) async {
      await tester.pumpApp(const RecurringPage(), app: app);
      expect(find.textContaining('Nothing repeats yet'), findsOneWidget);
      app.recurring.add(
        amountCents: -30000,
        repeats: Recurrence.monthly,
        first: DateTime(DateTime.now().year + 1, 1, 5, 9),
        description: 'Rent',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Every month · next Jan 5'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('Every month · paused'), findsOneWidget);

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text('Next date'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '350');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('-350.00'), findsOneWidget);
      expect(app.bloc.state.entries, isEmpty);

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing repeats yet'), findsOneWidget);
    });
  });
}
