import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  late Directory photos;
  late ReceiptImageStore store;
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  setUp(() async {
    await initTestPreferences({KeyData.languageCode: 'en'});
    photos = Directory.systemTemp.createTempSync('undo_photos');
    addTearDown(() => photos.deleteSync(recursive: true));
    store = ReceiptImageStore(directory: () async => photos);
    app = AppDependencies(
      await CounterRepository.open(database: testDatabase()),
      receiptImages: store,
    );
    await settle();
    app.bloc.add(
      IncomeExpenseEvent(
        amountCents: -500,
        description: 'tea',
        receiptImage: await store.save(Uint8List.fromList([1])),
      ),
    );
    await settle();
  });

  test('undo brings back the entry with its photo', () async {
    final entry = app.bloc.state.entries.single;
    app.bloc.add(RemoveEvent(entry.uuid, undoable: true));
    await settle();
    expect(app.bloc.state.balanceCents, 0);
    expect(app.bloc.deletions, hasLength(1));

    app.bloc
      ..add(UndoRemoveEvent(entry))
      ..add(UndoRemoveEvent(entry));
    await settle();
    final back = app.bloc.state.entries.single;
    expect(back.copyWith(editedAt: entry.editedAt), entry);
    expect(app.bloc.deletions, isEmpty);
    expect(app.repository.getIncomeExpenseList(), [back]);
    expect(await store.find(entry.receiptImage!), isNotNull);
  });

  test('merging a backup made before the undo does not delete it', () async {
    final entry = app.bloc.state.entries.single;
    app.bloc.add(RemoveEvent(entry.uuid, undoable: true));
    await settle();
    final backup = decodeBackup(app.backup.encodeCurrent());
    expect(backup.deletions, hasLength(1));
    app.bloc.add(UndoRemoveEvent(entry));
    await settle();
    app.backup.restore(backup, replace: false);
    await settle();
    expect(app.bloc.state.entries, hasLength(1));
  });

  test('the photo goes once undo is no longer offered', () async {
    final entry = app.bloc.state.entries.single;
    app.bloc.add(RemoveEvent(entry.uuid, undoable: true));
    await settle();
    expect(await store.find(entry.receiptImage!), isNotNull);
    app.bloc.add(RemoveFinalEvent(entry));
    await settle();
    expect(await store.find(entry.receiptImage!), isNull);
  });

  group('swiping', () {
    /// The list follows the bloc through streams opened in `setUp`, outside
    /// the test's fake clock.
    Future<void> update(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.runAsync(settle);
      await tester.pumpAndSettle();
    }

    Future<void> swipe(WidgetTester tester) async {
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(IncomeExpenseWidget),
        const Offset(-600, 0),
      );
      await update(tester);
      expect(app.bloc.state.entries, isEmpty);
      expect(find.byType(IncomeExpenseWidget), findsNothing);
      expect(find.text('Transaction deleted'), findsOneWidget);
    }

    testWidgets('deletes at once, and Undo restores', (tester) async {
      await swipe(tester);
      await tester.tap(find.text('Undo'));
      await update(tester);
      expect(app.bloc.state.entries, hasLength(1));
      expect(find.byType(IncomeExpenseWidget), findsOneWidget);
    });

    testWidgets('the offer goes away by itself', (tester) async {
      await swipe(tester);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      expect(app.bloc.state.entries, isEmpty);
    });
  });
}
