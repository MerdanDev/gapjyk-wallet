import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/home/application/notification_cubit.dart';

import '../helpers/helpers.dart';

class _MockNotificationService extends Mock implements NotificationService {}

void main() {
  late _MockNotificationService service;
  late NotificationCubit cubit;

  setUpAll(() => registerFallbackValue(DateTime(2000)));

  setUp(() async {
    await initTestPreferences();
    service = _MockNotificationService();
    when(
      () => service.scheduleNotification(
        id: any(named: 'id'),
        scheduledNotificationDateTime:
            any(named: 'scheduledNotificationDateTime'),
        title: any(named: 'title'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async {});
    when(() => service.deleteNotification(any())).thenAnswer((_) async {});
    cubit = NotificationCubit.withService(service);
  });

  tearDown(() => cubit.close());

  DateTime inDays(int days) => DateTime.now().add(Duration(days: days));

  /// The ids passed to scheduleNotification, in call order.
  List<int> scheduledIds() => verify(
        () => service.scheduleNotification(
          id: captureAny(named: 'id'),
          scheduledNotificationDateTime:
              any(named: 'scheduledNotificationDateTime'),
          title: any(named: 'title'),
          body: any(named: 'body'),
        ),
      ).captured.cast<int>();

  // Regression: the id was computed but never passed on, so every reminder
  // was scheduled as id 0 — each new one replaced the last, and delete
  // cancelled an id that was never scheduled.
  test('each reminder is scheduled under its own id', () {
    cubit
      ..addNotification(dateTime: inDays(1), title: 'a')
      ..addNotification(dateTime: inDays(2), title: 'b');

    expect(scheduledIds(), equals(cubit.state.map((n) => n.id).toList()));
    expect(cubit.state.map((n) => n.id).toSet(), hasLength(2));
  });

  test('deleting a reminder cancels the id it was scheduled with', () {
    cubit.addNotification(dateTime: inDays(1), title: 'a');
    final scheduled = scheduledIds().single;

    cubit.deleteNotification(cubit.state.single.id);

    verify(() => service.deleteNotification(scheduled)).called(1);
    expect(cubit.state, isEmpty);
  });

  // Regression: a past time was listed even though scheduling it threw, so
  // the reminder could never fire.
  test('a time that has already passed is rejected and not listed', () {
    final added = cubit.addNotification(
      dateTime: DateTime.now().subtract(const Duration(minutes: 1)),
      title: 'late',
    );

    expect(added, isFalse);
    expect(cubit.state, isEmpty);
    verifyNever(
      () => service.scheduleNotification(
        id: any(named: 'id'),
        scheduledNotificationDateTime:
            any(named: 'scheduledNotificationDateTime'),
        title: any(named: 'title'),
        body: any(named: 'body'),
      ),
    );
  });

  test('a future time is accepted', () {
    expect(cubit.addNotification(dateTime: inDays(1)), isTrue);
    expect(cubit.state, hasLength(1));
  });

  test('a new reminder never reuses the id of a pending one', () {
    cubit
      ..addNotification(dateTime: inDays(1), title: 'a')
      ..addNotification(dateTime: inDays(2), title: 'b');
    final first = cubit.state.first.id;
    final second = cubit.state.last.id;

    cubit
      ..deleteNotification(first)
      ..addNotification(dateTime: inDays(3), title: 'c');

    expect(cubit.state.last.id, isNot(equals(second)));
  });
}
