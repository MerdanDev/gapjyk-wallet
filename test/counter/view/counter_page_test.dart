import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/counter/counter.dart';

import '../../helpers/helpers.dart';

void main() {
  late AppDependencies app;
  setUp(() async => app = await createTestApp());

  group('CounterPage', () {
    testWidgets('renders CounterPage', (tester) async {
      await tester.pumpApp(const CounterPage(), app: app);
      await tester.pump();
      expect(find.byType(CounterPage), findsOneWidget);
    });
  });

  group('CounterText', () {
    testWidgets('renders the all-time balance', (tester) async {
      await tester.runAsync(() async {
        app.bloc
          ..add(IncomeExpenseEvent(amount: 50))
          ..add(IncomeExpenseEvent(amount: -8));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpApp(const CounterText(), app: app);

      expect(find.text('42.00 TMT'), findsOneWidget);
    });

    testWidgets('drops to zero when the last entry is deleted', (tester) async {
      final uuid = await tester.runAsync(() async {
        final bloc = app.bloc..add(IncomeExpenseEvent(amount: 42));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return bloc.data.single.uuid;
      });
      await tester.pumpApp(const CounterText(), app: app);
      expect(find.text('42.00 TMT'), findsOneWidget);

      // Regression: the balance was only recomputed while the list was
      // non-empty, so deleting the last entry left the old figure up.
      await tester.runAsync(() async {
        app.bloc.add(RemoveEvent(uuid!));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();

      expect(find.text('0.00 TMT'), findsOneWidget);
    });
  });
}
