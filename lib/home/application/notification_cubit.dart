import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:wallet/core/notification_service.dart';
import 'package:wallet/home/domain/scheduled_notification.dart';
import 'package:wallet/home/infrastructure/notification_repository.dart';

class NotificationCubit extends Cubit<List<ScheduledNotification>> {
  factory NotificationCubit() => instance;

  NotificationCubit._internal(this._service) : super([]) {
    final data = NotificationRepository.getNotificationList()
      ..removeWhere(
        (element) => 0 < DateTime.now().compareTo(element.dateTime),
      );
    NotificationRepository.setNotificationList(data);
    emit(data);
  }

  /// A non-singleton instance backed by [service], so tests can check what
  /// gets scheduled and cancelled without the real plugin.
  @visibleForTesting
  NotificationCubit.withService(NotificationService service)
      : this._internal(service);

  static NotificationCubit instance =
      NotificationCubit._internal(NotificationService());

  final NotificationService _service;

  /// Schedules a reminder and returns true, or returns false (changing
  /// nothing) when [dateTime] is not in the future: the plugin throws for a
  /// past time, and the reminder used to be listed anyway though it could
  /// never fire.
  bool addNotification({
    required DateTime dateTime,
    String? title,
    String? body,
    String? payLoad,
  }) {
    if (!dateTime.isAfter(DateTime.now())) return false;

    // One past the highest live id, so a new reminder never reuses the id of
    // one that is still pending (which would silently replace it).
    final id = state.fold<int>(0, (max, n) => n.id > max ? n.id : max) + 1;
    final data = [
      ...state,
      ScheduledNotification(
        id: id,
        dateTime: dateTime,
        body: body,
        title: title,
        payLoad: payLoad,
      ),
    ];

    // The id must be passed through: the plugin replaces any pending
    // notification with the same id, and deleteNotification cancels by it.
    _service.scheduleNotification(
      id: id,
      scheduledNotificationDateTime: dateTime,
      body: body,
      title: title,
    );
    NotificationRepository.setNotificationList(data);
    emit(data);
    return true;
  }

  void deleteNotification(int id) {
    final data = state.where((element) => element.id != id).toList();

    _service.deleteNotification(id);
    NotificationRepository.setNotificationList(data);
    emit(data);
  }
}
