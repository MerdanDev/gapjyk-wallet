import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/counter/presentation/widgets/delete_dialog.dart';
import 'package:wallet/home/application/daily_reminder_cubit.dart';
import 'package:wallet/home/application/notification_cubit.dart';
import 'package:wallet/home/domain/scheduled_notification.dart';
import 'package:wallet/home/presentation/notification_add_screen.dart';
import 'package:wallet/l10n/l10n.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.notifications),
        actions: [
          IconButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<NotificationAddScreen>(
                  builder: (context) => const NotificationAddScreen(),
                ),
              );
            },
            icon: const Icon(Icons.notification_add_outlined),
          ),
        ],
      ),
      body: BlocBuilder<NotificationCubit, List<ScheduledNotification>>(
        builder: (context, state) {
          return ListView.builder(
            itemCount: state.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return const _DailyReminderTile();
              final notification = state[index - 1];
              // 24-hour time: `hh` was a 12-hour clock with no AM/PM.
              final format =
                  DateFormat.yMMMMd(context.l10n.localeName).add_Hm();
              return Dismissible(
                key: Key(notification.id.toString()),
                background: ColoredBox(
                  color: Colors.red.withValues(alpha: 0.4),
                ),
                confirmDismiss: (direction) async {
                  final result = await showDialog<bool>(
                    context: context,
                    builder: (context) {
                      return const DeleteDialog();
                    },
                  );
                  return result;
                },
                onDismissed: (direction) {
                  context.read<NotificationCubit>().deleteNotification(
                        notification.id,
                      );
                },
                child: ListTile(
                  title: Text(
                    [
                      format.format(notification.dateTime),
                      // A reminder saved without a title showed "- null".
                      if (notification.title != null) notification.title!,
                    ].join(' - '),
                  ),
                  subtitle: Text(notification.body ?? ''),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _DailyReminderTile extends StatelessWidget {
  const _DailyReminderTile();

  Future<void> _toggle(BuildContext context, {required bool on}) async {
    final reminder = context.read<DailyReminderCubit>();
    if (!on) return reminder.turnOff();
    final messenger = ScaffoldMessenger.of(context);
    final notAllowed = context.l10n.dailyReminderNotAllowed;
    if (!await reminder.turnOn()) {
      messenger.showSnackBar(SnackBar(content: Text(notAllowed)));
    }
  }

  Future<void> _pickTime(BuildContext context, TimeOfDay current) async {
    final reminder = context.read<DailyReminderCubit>();
    final picked = await showTimePicker(context: context, initialTime: current);
    if (picked != null) await reminder.changeTime(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:on, :time) = context.watch<DailyReminderCubit>().state;
    final at = DateFormat.Hm(l10n.localeName)
        .format(DateTime(2024, 1, 1, time.hour, time.minute));
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.edit_notifications_outlined),
          title: Text(l10n.dailyReminder),
          subtitle: Text(l10n.dailyReminderSubtitle),
          value: on,
          onChanged: (on) => _toggle(context, on: on),
        ),
        if (on)
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(l10n.dailyReminderTime),
            trailing: Text(at, style: Theme.of(context).textTheme.titleMedium),
            onTap: () => _pickTime(context, time),
          ),
        const Divider(),
      ],
    );
  }
}
