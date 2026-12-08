import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/office_encryption.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/home/presentation/backup_restore_flow.dart';

import '../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  /// A protected backup with one entry. Fewer key rounds than real backups
  /// keep the test quick; the format is the same.
  Uint8List protectedBackup(String password) {
    final now = DateTime.now();
    final plain = Uint8List.fromList(
      encodeBackup(
        currency: '',
        categories: const [],
        budgets: const [],
        entries: [
          IncomeExpense(
            uuid: 'from-backup',
            amountCents: 4200,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      ),
    );
    return encryptOfficeFile(plain, password, spinCount: 100);
  }

  /// Lets the decryption isolate finish, then the UI catch up.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a protected backup asks for its password, then restores',
      (tester) async {
    final bytes = protectedBackup('right password');
    await tester.pumpApp(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => restoreBackupBytes(context, bytes),
            child: const Text('restore'),
          ),
        ),
      ),
      app: app,
    );

    await tester.tap(find.text('restore'));
    await settle(tester);
    expect(
      find.text('This backup is password-protected. Enter its password.'),
      findsOneWidget,
    );
    expect(find.text('Wrong password'), findsNothing);

    await tester.enterText(find.byType(TextField), 'guess');
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.text('Wrong password'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'right password');
    await tester.tap(find.text('Open'));
    await settle(tester);
    await tester.tap(find.text('Replace'));
    await settle(tester);

    expect(
      app.bloc.state.entries.map((e) => e.uuid),
      contains('from-backup'),
    );
  });
}
