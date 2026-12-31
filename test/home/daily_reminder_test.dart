import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/home/application/daily_reminder_cubit.dart';
import 'package:wallet/home/presentation/notification_screen.dart';

import '../helpers/helpers.dart';

class _FakeService extends Fake implements NotificationService {
  bool allowed = true;
  Object? error;

  /// What is scheduled, by id.
  final daily = <int, (int, int, String)>{};

  @override
  Future<bool> requestPermissions() async => allowed;

  @override
  Future<void> scheduleDaily({
    required int id,
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    // ignore: only_throw_errors
    if (error != null) throw error!;
    daily[id] = (hour, minute, title);
  }

  @override
  Future<void> deleteNotification(int id) async => daily.remove(id);
}

void main() {
  late _FakeService service;
  late AppDependencies app;

  Future<void> build([Map<String, Object> values = const {}]) async {
    await initTestPreferences({KeyData.languageCode: 'en', ...values});
    app = AppDependencies(
      await CounterRepository.open(database: testDatabase()),
      notifications: service,
    );
    addTearDown(app.dailyReminder.close);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  setUp(() async {
    service = _FakeService();
    await build();
  });

  test('off until turned on, then at eight in the evening', () async {
    await app.dailyReminder.start();
    expect(service.daily, isEmpty);
    expect(await app.dailyReminder.turnOn(), isTrue);
    expect(service.daily.values.single, (20, 0, 'How was today?'));
  });

  test('stays off when it is not allowed or cannot be scheduled', () async {
    service.allowed = false;
    expect(await app.dailyReminder.turnOn(), isFalse);
    service
      ..allowed = true
      ..error = Exception();
    expect(await app.dailyReminder.turnOn(), isFalse);
    expect(app.dailyReminder.state.on, isFalse);
  });

  test('is remembered and scheduled again at the next start', () async {
    await app.dailyReminder.changeTime(const TimeOfDay(hour: 7, minute: 5));
    expect(service.daily, isEmpty);
    await app.dailyReminder.turnOn();

    final again = DailyReminderCubit(service, localization: app.localization);
    addTearDown(again.close);
    expect(again.state, app.dailyReminder.state);
    service.daily.clear();
    await again.start();
    expect(service.daily.values.single, (7, 5, 'How was today?'));

    await app.localization.changeLocale('ru');
    await pumpEventQueue();
    expect(service.daily.values.single.$3, 'Как прошёл день?');

    await again.turnOff();
    expect(service.daily, isEmpty);
    // The time is kept for when it is turned on again.
    expect(again.state.time, const TimeOfDay(hour: 7, minute: 5));
  });

  testWidgets('is set on the notifications page', (tester) async {
    service.allowed = false;
    await tester.pumpApp(const NotificationScreen(), app: app);
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Allow notifications'), findsOneWidget);
    expect(find.text('20:00'), findsNothing);

    service.allowed = true;
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    expect(find.text('20:00'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(service.daily, isEmpty);
  });
}
