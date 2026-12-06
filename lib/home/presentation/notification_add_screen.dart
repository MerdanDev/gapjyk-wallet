import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/home/application/notification_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

class NotificationAddScreen extends StatefulWidget {
  const NotificationAddScreen({super.key});

  @override
  State<NotificationAddScreen> createState() => _NotificationAddScreenState();
}

class _NotificationAddScreenState extends State<NotificationAddScreen> {
  /// Defaults to the top of the next hour, so saving without touching the
  /// pickers schedules something that can actually fire.
  DateTime date = _nextHour(DateTime.now());
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();

  static DateTime _nextHour(DateTime now) =>
      DateTime(now.year, now.month, now.day, now.hour + 1);

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _save() {
    final added = context.read<NotificationCubit>().addNotification(
          dateTime: date,
          title:
              _titleController.text.isNotEmpty ? _titleController.text : null,
          body: _bodyController.text.isNotEmpty ? _bodyController.text : null,
        );
    if (!added) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.reminderInPast)),
      );
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.l10n.localeName;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.addNotification),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                ElevatedButton(
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date.isBefore(now) ? now : date,
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() {
                        date = date.copyWith(
                          year: picked.year,
                          month: picked.month,
                          day: picked.day,
                        );
                      });
                    }
                  },
                  child: Text(DateFormat.yMMMd(locale).format(date)),
                ),
                const SizedBox(width: 20),
                ElevatedButton(
                  onPressed: () async {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(date),
                    );
                    if (time != null) {
                      setState(() {
                        date = date.copyWith(
                          hour: time.hour,
                          minute: time.minute,
                        );
                      });
                    }
                  },
                  child: Text(DateFormat.Hm(locale).format(date)),
                ),
              ],
            ),
          ),
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              hintText: context.l10n.notificationTitle,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _bodyController,
            decoration: InputDecoration(
              hintText: context.l10n.notificationBody,
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: SizedBox(
        width: MediaQuery.of(context).size.width,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ElevatedButton(
            onPressed: _save,
            child: Text(context.l10n.save),
          ),
        ),
      ),
    );
  }
}
