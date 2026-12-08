import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/home/home.dart';

import '../../helpers/helpers.dart';

void main() {
  setUpAll(() {
    // Must precede setupFirebaseCoreMocks: it installs a mock host API on the
    // test binary messenger, which needs the binding to exist. setUpAll runs
    // before the setUp below that would otherwise initialize it.
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
  });

  late AppDependencies app;
  setUp(() async {
    // App shows OnboardingScreen until this flag is set, so seed it to reach
    // HomeScreen.
    app = await createTestApp({KeyData.onboardingCompleted: true});
    // App.build reads AnalyticsService.observer, which resolves
    // FirebaseAnalytics.instance and throws [core/no-app] without this.
    await Firebase.initializeApp();
  });

  group('App', () {
    testWidgets('renders HomeScreen with CounterPage', (tester) async {
      // Provided the way bootstrap does it.
      await tester.pumpWidget(app.provide(child: const App()));
      // Let the LocalizationOverride and PageView build their first frame.
      await tester.pump();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(CounterPage), findsOneWidget);
    });

    testWidgets('applies the theme chosen in Settings', (tester) async {
      await tester.pumpWidget(app.provide(child: const App()));
      await tester.pump();
      ThemeMode mode() =>
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
      expect(mode(), ThemeMode.system);

      await tester.runAsync(() => app.theme.change(ThemeMode.dark));
      await tester.pump();
      expect(mode(), ThemeMode.dark);
    });
  });
}
