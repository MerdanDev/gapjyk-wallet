import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/scan_save.dart';
import 'package:wallet/counter/infrastructure/receipt_scanner_service.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/counter/presentation/widgets/receipt_photo.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  /// Pumps a button that opens [dialog], then opens it. The dialog pops itself
  /// on save, so it needs a route underneath to return to.
  Future<void> openDialog(WidgetTester tester, Widget dialog) async {
    await tester.pumpApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            // The harness provides blocs below MaterialApp, so a dialog route
            // can't see them (the app provides them above it). Re-provide.
            builder: (_) => BlocProvider<CounterBloc>.value(
              value: app.bloc,
              child: dialog,
            ),
          ),
          child: const Text('open'),
        ),
      ),
      app: app,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<IncomeExpense> seed(int amountCents) async {
    final bloc = app.bloc
      ..add(
        IncomeExpenseEvent(amountCents: amountCents, updatedAt: DateTime(2024)),
      );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return bloc.state.entries.last;
  }

  TextField amountField(WidgetTester tester, String hint) =>
      tester.widget<TextField>(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == hint,
        ),
      );

  testWidgets('editing 12.50 shows "50" cents and saves it unchanged',
      (tester) async {
    final entry = await tester.runAsync(() => seed(-1250));

    await openDialog(
      tester,
      IncomeExpenseDialog(isMinus: true, value: entry),
    );

    expect(amountField(tester, '0').controller!.text, equals('12'));
    expect(amountField(tester, '00').controller!.text, equals('50'));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    final saved =
        app.bloc.state.entries.firstWhere((e) => e.uuid == entry!.uuid);
    expect(saved.amountCents, equals(-1250));
  });

  testWidgets('typing a single cents digit means tenths', (tester) async {
    await openDialog(tester, const IncomeExpenseDialog(isMinus: true));

    await tester.enterText(
      find.byWidget(amountField(tester, '0')),
      '12',
    );
    await tester.enterText(
      find.byWidget(amountField(tester, '00')),
      '5',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    expect(app.bloc.state.entries.last.amountCents, equals(-1250));
  });

  testWidgets('saving without an amount shows an error and keeps the dialog',
      (tester) async {
    final before = app.bloc.state.entries.length;
    await openDialog(tester, const IncomeExpenseDialog(isMinus: true));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Regression: this used to close the dialog without saving or saying why.
    expect(find.text('Enter a valid amount'), findsOneWidget);
    expect(find.byType(IncomeExpenseDialog), findsOneWidget);
    expect(app.bloc.state.entries, hasLength(before));
  });

  testWidgets('a zero amount is rejected too', (tester) async {
    await openDialog(tester, const IncomeExpenseDialog(isMinus: true));

    await tester.enterText(find.byWidget(amountField(tester, '0')), '0');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid amount'), findsOneWidget);
  });

  testWidgets('emptying the description on edit clears it', (tester) async {
    final entry = await tester.runAsync(() async {
      final bloc = app.bloc
        ..add(IncomeExpenseEvent(amountCents: -300, description: 'coffee'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return bloc.state.entries.last;
    });
    await openDialog(tester, IncomeExpenseDialog(isMinus: true, value: entry));

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Description',
      ),
      '',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    final saved =
        app.bloc.state.entries.firstWhere((e) => e.uuid == entry!.uuid);
    expect(saved.description, isNull);
  });

  for (final (label, at) in [
    ('future-dated', DateTime.now().add(const Duration(days: 30))),
    ('pre-2000', DateTime(1995, 6, 1, 9)),
  ]) {
    testWidgets('the date picker opens for a $label entry', (tester) async {
      final entry = IncomeExpense(
        uuid: 'picker-$label',
        amountCents: -400,
        createdAt: at,
        updatedAt: at,
      );
      await openDialog(
        tester,
        IncomeExpenseDialog(isMinus: true, value: entry),
      );

      await tester.ensureVisible(find.byIcon(Icons.event));
      await tester.tap(find.byIcon(Icons.event));
      await tester.pumpAndSettle();

      // Regression: the picker's range ended today and began in 2000, so an
      // entry outside it tripped the initialDate assertion.
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });
  }

  group('scanning a receipt', () {
    setUp(() {
      final original = IncomeExpenseDialog.scannerFactory;
      IncomeExpenseDialog.scannerFactory = _FakeScanner.new;
      addTearDown(() => IncomeExpenseDialog.scannerFactory = original);
    });

    Future<String> scanAndReadDescription(WidgetTester tester) async {
      await openDialog(tester, const IncomeExpenseDialog(isMinus: true));
      await tester.tap(find.byIcon(Icons.document_scanner));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();

      expect(amountField(tester, '0').controller!.text, equals('42'));
      return tester
          .widget<TextField>(
            find.byWidgetPredicate(
              (w) => w is TextField && w.decoration?.hintText == 'Description',
            ),
          )
          .controller!
          .text;
    }

    testWidgets('fills only the amount by default', (tester) async {
      // Regression: every scan dumped the whole receipt into the description.
      expect(await scanAndReadDescription(tester), isEmpty);
    });

    testWidgets('adds the receipt text when turned on in settings',
        (tester) async {
      await SingletonSharedPreference.setScanSave(ScanSave.text);
      expect(await scanAndReadDescription(tester), equals('SHOP\nTOTAL 42.00'));
      expect(find.byType(ReceiptThumbnail), findsNothing);
    });

    testWidgets('keeps the photo when chosen, and can drop it again',
        (tester) async {
      await SingletonSharedPreference.setScanSave(ScanSave.photo);
      expect(await scanAndReadDescription(tester), isEmpty);

      final remove = find.byTooltip('Remove photo');
      await tester.scrollUntilVisible(
        remove,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Clear of the save button, which floats over the end of the form.
      await tester.ensureVisible(remove);
      await tester.pump();
      expect(find.byType(ReceiptThumbnail), findsOneWidget);
      await tester.tap(remove);
      await tester.pump();
      expect(find.byType(ReceiptThumbnail), findsNothing);
    });
  });
}

class _FakeScanner extends ReceiptScannerService {
  @override
  Future<ReceiptScanResult?> scan(ImageSource source) async =>
      ReceiptScanResult(
        fullText: 'SHOP\nTOTAL 42.00',
        amountCents: 4200,
        photo: img.encodeJpg(img.Image(width: 8, height: 12)),
      );
}
