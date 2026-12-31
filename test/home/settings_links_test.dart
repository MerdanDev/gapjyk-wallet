import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/home/presentation/settings_page.dart';

import '../helpers/helpers.dart';

/// Records the links the app opens instead of opening them.
class _FakeLauncher extends Fake
    with MockPlatformInterfaceMixin
    implements UrlLauncherPlatform {
  final launched = <(String, PreferredLaunchMode)>[];

  /// What the platform answers: false when nothing can open the link.
  bool opens = true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add((url, options.mode));
    return opens;
  }
}

void main() {
  late AppDependencies app;
  late _FakeLauncher launcher;
  late UrlLauncherPlatform original;
  setUp(() async {
    app = await createTestApp();
    original = UrlLauncherPlatform.instance;
    launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
  });
  tearDown(() => UrlLauncherPlatform.instance = original);

  Future<void> tap(WidgetTester tester, String tile) async {
    await tester.pumpApp(const SettingsPage(), app: app);
    await tester.scrollUntilVisible(
      find.text(tile),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(tile));
    await tester.pumpAndSettle();
  }

  testWidgets("rating opens the production app's Play Store listing",
      (tester) async {
    await tap(tester, 'Rate the app');

    // Regression: the link was built from the running package name, which
    // in dev builds (`dev.merdan.wallet.dev`) has no listing.
    expect(
      launcher.launched,
      equals([
        (
          'https://play.google.com/store/apps/details?id=dev.merdan.wallet',
          PreferredLaunchMode.externalApplication,
        ),
      ]),
    );
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when nothing can open the listing', (tester) async {
    launcher.opens = false;

    await tap(tester, 'Rate the app');

    expect(
      find.text("Couldn't open the store. Please try again later."),
      findsOneWidget,
    );
  });

  testWidgets('opens the privacy policy, or shows its address', (tester) async {
    const page = 'https://merdandev.github.io/gapjyk-wallet/';
    await tap(tester, 'Privacy Policy');
    expect(
      launcher.launched,
      equals([(page, PreferredLaunchMode.externalApplication)]),
    );
    expect(find.byType(SnackBar), findsNothing);

    launcher.opens = false;
    await tap(tester, 'Privacy Policy');
    expect(find.textContaining(page), findsOneWidget);
  });
}
