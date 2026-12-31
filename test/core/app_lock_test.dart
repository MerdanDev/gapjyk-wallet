import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/app_lock_cubit.dart';
import 'package:wallet/core/app_lock_gate.dart';
import 'package:wallet/core/device_auth.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/home/presentation/settings_page.dart';
import 'package:wallet/l10n/l10n.dart';

import '../helpers/helpers.dart';

/// Answers from [answer], or waits for [pending] when set.
class _FakeAuth implements DeviceAuth {
  DeviceAuthResult answer = DeviceAuthResult.confirmed;
  Completer<DeviceAuthResult>? pending;
  int asked = 0;
  int left = 0;
  bool? hidden;

  @override
  Future<DeviceAuthResult> confirm() async {
    asked++;
    return pending == null ? answer : await pending!.future;
  }

  @override
  Future<void> hideFromRecents({required bool hide}) async => hidden = hide;

  @override
  Future<void> leaveApp() async => left++;
}

class _FakePlugin implements LocalAuthentication {
  _FakePlugin(this.result);

  /// A bool, or the error to throw.
  final Object result;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Object? authMessages,
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    // Or a phone without a fingerprint could never be unlocked.
    expect(biometricOnly, isFalse);
    expect(localizedReason, 'why');
    // ignore: only_throw_errors
    return result is bool ? result as bool : throw result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeAuth auth;
  late DateTime now;

  setUp(() {
    auth = _FakeAuth();
    now = DateTime(2027, 1, 1, 12);
  });

  /// Through the states between the two, as the system does.
  void leave() {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);
    }
  }

  void comeBack() {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);
    }
  }

  group('AppLockCubit', () {
    late AppLockCubit lock;
    Future<void> start({required bool enabled}) async {
      await initTestPreferences({KeyData.appLock: enabled});
      TestWidgetsFlutterBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      lock = AppLockCubit(auth, now: () => now);
      addTearDown(lock.close);
    }

    test('off by default: never locks or asks', () async {
      await start(enabled: false);
      leave();
      now = now.add(const Duration(days: 1));
      comeBack();
      await pumpEventQueue();
      expect(lock.state.locked, isFalse);
      expect(auth.asked, 0);
      expect(auth.hidden, isNull);
    });

    test('starts locked, and opens only when confirmed', () async {
      await start(enabled: true);
      expect(lock.state.locked, isTrue);
      expect(auth.hidden, isTrue);
      auth.answer = DeviceAuthResult.refused;
      await lock.unlock();
      expect(lock.state.locked, isTrue);
      auth.answer = DeviceAuthResult.confirmed;
      await lock.unlock();
      expect(lock.state.locked, isFalse);
    });

    test('opens when the phone no longer has a screen lock', () async {
      await start(enabled: true);
      auth.answer = DeviceAuthResult.noScreenLock;
      await lock.unlock();
      expect(lock.state, const AppLockState(enabled: true, locked: false));
    });

    test('locks after a minute away, not before', () async {
      await start(enabled: true);
      await lock.unlock();
      auth.answer = DeviceAuthResult.refused;

      leave();
      now = now.add(const Duration(seconds: 59));
      comeBack();
      await pumpEventQueue();
      expect(lock.state.locked, isFalse);
      expect(auth.asked, 1);

      leave();
      now = now.add(AppLockCubit.grace);
      comeBack();
      expect(lock.state.locked, isTrue);
      await pumpEventQueue();
      expect(auth.asked, 2);
    });

    test('locks when the clock was set back while away', () async {
      await start(enabled: true);
      await lock.unlock();
      leave();
      now = now.subtract(const Duration(hours: 1));
      comeBack();
      expect(lock.state.locked, isTrue);
    });

    test('canceling a prompt that covered the app does not ask again',
        () async {
      await start(enabled: true);
      // Older Androids ask for the PIN on a screen of their own.
      auth.pending = Completer();
      final unlocking = lock.unlock();
      leave();
      auth.pending!.complete(DeviceAuthResult.refused);
      await unlocking;
      comeBack();
      await pumpEventQueue();
      expect(lock.state.locked, isTrue);
      expect(auth.asked, 1);

      // Coming back from elsewhere does ask.
      auth.pending = null;
      leave();
      comeBack();
      await pumpEventQueue();
      expect(auth.asked, 2);
      expect(lock.state.locked, isFalse);
    });

    test('a slow PIN entry does not lock the app again', () async {
      await start(enabled: true);
      auth.pending = Completer();
      final unlocking = lock.unlock();
      leave();
      now = now.add(const Duration(minutes: 5));
      auth.pending!.complete(DeviceAuthResult.confirmed);
      await unlocking;
      comeBack();
      await pumpEventQueue();
      expect(lock.state.locked, isFalse);
      expect(auth.asked, 1);
    });

    test('leaving during a prompt in Settings still locks', () async {
      await start(enabled: true);
      await lock.unlock();
      auth.pending = Completer();
      final change = lock.setEnabled(value: false);
      leave();
      now = now.add(const Duration(hours: 1));
      comeBack();
      auth.pending!.complete(DeviceAuthResult.refused);
      await change;
      expect(lock.state, const AppLockState(enabled: true, locked: true));
    });

    test('turning it on or off needs the screen lock', () async {
      await start(enabled: false);
      auth.answer = DeviceAuthResult.noScreenLock;
      expect(
        await lock.setEnabled(value: true),
        DeviceAuthResult.noScreenLock,
      );
      expect(lock.state.enabled, isFalse);

      auth.answer = DeviceAuthResult.confirmed;
      await lock.setEnabled(value: true);
      expect(lock.state, const AppLockState(enabled: true, locked: false));
      expect(SingletonSharedPreference.loadAppLock(), isTrue);
      expect(auth.hidden, isTrue);

      auth.answer = DeviceAuthResult.refused;
      await lock.setEnabled(value: false);
      expect(lock.state.enabled, isTrue);

      auth.answer = DeviceAuthResult.confirmed;
      await lock.setEnabled(value: false);
      expect(SingletonSharedPreference.loadAppLock(), isFalse);
      expect(auth.hidden, isFalse);
    });

    testWidgets(
      'iOS covers the app in the app switcher',
      (tester) async {
        await start(enabled: true);
        await lock.unlock();
        leave();
        expect(lock.state.covered, isTrue);
        comeBack();
        expect(lock.state, const AppLockState(enabled: true, locked: false));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  });

  group('DeviceAuth', () {
    Future<DeviceAuthResult> result(Object plugin) =>
        DeviceAuth(reason: () => 'why', plugin: _FakePlugin(plugin)).confirm();
    LocalAuthException error(LocalAuthExceptionCode code) =>
        LocalAuthException(code: code);

    test('only a confirmed prompt or a missing screen lock opens', () async {
      expect(await result(true), DeviceAuthResult.confirmed);
      expect(await result(false), DeviceAuthResult.refused);
      expect(await result(Exception()), DeviceAuthResult.refused);
      for (final code in LocalAuthExceptionCode.values) {
        expect(
          await result(error(code)),
          code == LocalAuthExceptionCode.noCredentialsSet
              ? DeviceAuthResult.noScreenLock
              : DeviceAuthResult.refused,
        );
      }
    });
  });

  group('screens', () {
    late AppDependencies app;
    Future<AppDependencies> build({required bool enabled}) async {
      await initTestPreferences({KeyData.appLock: enabled});
      TestWidgetsFlutterBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final app = AppDependencies(
        await CounterRepository.open(database: testDatabase()),
        deviceAuth: auth,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      addTearDown(app.appLock.close);
      return app;
    }

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
          app.provide(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Text('first'),
              builder: (context, child) => AppLockGate(child: child!),
            ),
          ),
        );

    group('locked', () {
      setUp(() async => app = await build(enabled: true));

      testWidgets('hides what is open, keeps it, and takes back', (t) async {
        auth.answer = DeviceAuthResult.refused;
        await pump(t);
        await t.pumpAndSettle();
        expect(auth.asked, 1);
        expect(find.text('first'), findsNothing);
        expect(find.text('Gapjyk is locked'), findsOneWidget);

        // As a widget's quick-add button does, behind the lock.
        final navigator = t
            .state<NavigatorState>(find.byType(Navigator, skipOffstage: false));
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: TextField(autofocus: true)),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(t.testTextInput.isVisible, isFalse);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(auth.left, 1);

        auth.answer = DeviceAuthResult.confirmed;
        await t.tap(find.text('Unlock'));
        await t.pumpAndSettle();
        expect(find.text('Gapjyk is locked'), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        // Unlocked, back works as usual.
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text('first'), findsOneWidget);
        expect(auth.left, 1);
      });
    });

    group('settings', () {
      setUp(() async => app = await build(enabled: false));

      testWidgets('says why it cannot be turned on', (t) async {
        auth.answer = DeviceAuthResult.noScreenLock;
        await t.pumpApp(const SettingsPage(), app: app);
        final tile = find.widgetWithText(SwitchListTile, 'App lock');
        await t.scrollUntilVisible(tile, 100);
        await t.tap(tile);
        await t.pumpAndSettle();
        expect(find.textContaining('Set a screen lock'), findsOneWidget);
        expect(t.widget<SwitchListTile>(tile).value, isFalse);

        auth.answer = DeviceAuthResult.confirmed;
        await t.tap(tile);
        await t.pumpAndSettle();
        expect(t.widget<SwitchListTile>(tile).value, isTrue);
      });
    });
  });
}
