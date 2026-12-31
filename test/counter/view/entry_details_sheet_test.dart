import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/counter/presentation/widgets/income_expense_widget.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  final entry = IncomeExpense(
    uuid: 'receipt',
    amountCents: -3550,
    description: '- **Jemi: 35,50**\n\n| Haryt | Bah. |\n| --- | --- |\n'
        '| MACCHOCOLATE | 3,50 |',
    createdAt: DateTime(2026, 12, 29),
    updatedAt: DateTime(2026, 12, 29),
  );

  testWidgets('the row previews the text; a tap lays it out', (tester) async {
    await tester.pumpApp(
      Material(child: IncomeExpenseWidget(element: entry)),
      app: app,
    );
    expect(find.textContaining('Haryt · Bah.'), findsOneWidget);
    expect(find.byType(Table), findsNothing);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.edit).last);
    await tester.pumpAndSettle();
    expect(find.byType(IncomeExpenseDialog), findsOneWidget);
  });
}
