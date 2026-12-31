import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wallet/core/app_lock_cubit.dart';
import 'package:wallet/core/backup_service.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/core/device_auth.dart';
import 'package:wallet/core/drive_auth.dart';
import 'package:wallet/core/drive_sync.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/theme_mode_cubit.dart';
import 'package:wallet/core/week_start_cubit.dart';
import 'package:wallet/core/widget_period_cubit.dart';
import 'package:wallet/core/widget_service.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/scan_save.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/home/presentation/backup_restore_flow.dart';
import 'package:wallet/home/presentation/budget_page.dart';
import 'package:wallet/home/presentation/category_screen.dart';
import 'package:wallet/home/presentation/recurring_page.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

/// The app's Play Store listing, where "Rate the app" sends the user. Fixed
/// to the production id: dev builds carry a suffix
/// (`dev.merdan.wallet.dev`) that has no listing, so a link built from the
/// running package name led nowhere.
final Uri _playStoreListing = Uri.parse(
  'https://play.google.com/store/apps/details?id=dev.merdan.wallet',
);

/// The privacy policy: `index.html` at the root of this repo, served by GitHub
/// Pages. The Play listing links to the same page.
final Uri _privacyPolicyPage = Uri.parse(
  'https://merdandev.github.io/gapjyk-wallet/',
);

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _editCurrency(BuildContext context, String current) async {
    final currency = context.read<CurrencyCubit>();
    final controller = TextEditingController(text: current);
    final symbol = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(context.l10n.currency),
          content: TextField(
            controller: controller,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            autofocus: true,
            decoration: InputDecoration(
              labelText: context.l10n.currencySymbol,
              hintText: context.l10n.currencyHint,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(context.l10n.save),
            ),
          ],
        );
      },
    );
    if (symbol != null) await currency.changeSymbol(symbol);
  }

  Future<void> _toggleAppLock(BuildContext context, {required bool on}) async {
    final messenger = ScaffoldMessenger.of(context);
    final noScreenLock = context.l10n.appLockUnavailable;
    final result = await context.read<AppLockCubit>().setEnabled(value: on);
    if (on && result == DeviceAuthResult.noScreenLock) {
      messenger.showSnackBar(SnackBar(content: Text(noScreenLock)));
    }
  }

  Future<void> _toggleEncryption(
    BuildContext context, {
    required bool on,
  }) async {
    final service = context.read<BackupService>();
    if (!on) return service.setPassword(null);
    final password = await askNewBackupPassword(context);
    if (password != null) await service.setPassword(password);
  }

  Future<void> _toggleAutoBackup(
    BuildContext context, {
    required bool on,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final enabledMessage = context.l10n.autoBackupEnabledMessage;

    await context.read<BackupService>().setEnabled(value: on);
    if (!mounted) return;
    setState(() {});
    if (on) {
      messenger.showSnackBar(SnackBar(content: Text(enabledMessage)));
    }
  }

  String _autoBackupSubtitle(BuildContext context) {
    final last = context.read<BackupService>().lastBackupAt;
    if (last == null) return context.l10n.autoBackupSubtitle;
    return context.l10n.autoBackupLast(_stamp(last));
  }

  /// `2026-12-09 18:05`.
  static String _stamp(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} '
        '${two(at.hour)}:${two(at.minute)}';
  }

  Future<void> _toggleDrive(BuildContext context, {required bool on}) async {
    final drive = context.read<DriveSync>();
    final backup = context.read<BackupService>();
    final messenger = ScaffoldMessenger.of(context);
    final failedMessage = context.l10n.driveFailed;
    if (!on) {
      await drive.turnOff();
      if (mounted) setState(() {});
      return;
    }
    try {
      await drive.turnOn();
    } on DriveSignInCanceled {
      return;
    } on Object catch (error, stack) {
      messenger.showSnackBar(SnackBar(content: Text(failedMessage)));
      debugPrint('Google Drive sign-in failed: $error');
      CrashReporter.report(error, stack, step: 'Drive sign-in');
      return;
    }
    if (mounted) setState(() {});
    // The first upload now, so the user sees the folder appear.
    await backup.backupNow();
    if (mounted) setState(() {});
  }

  String _driveSubtitle(BuildContext context, DriveSync drive) {
    final account = drive.account;
    if (!drive.enabled || account == null) {
      return context.l10n.driveSyncSubtitle;
    }
    final last = drive.lastUploadAt;
    return last == null
        ? account
        : context.l10n.driveLastUpload(account, _stamp(last));
  }

  /// "Monday", or "Device default (Sunday)" for [WeekStart.device].
  String _weekStartLabel(BuildContext context, WeekStart value) {
    final locale = context.l10n.localeName;
    // 2024-01-01 was a Monday, so day N of that month has DateTime weekday N.
    String dayName(int weekday) =>
        DateFormat.EEEE(locale).format(DateTime(2024, 1, weekday));
    return switch (value) {
      WeekStart.device => context.l10n.weekStartDevice(
          dayName(context.read<WeekStartCubit>().deviceFirstWeekday),
        ),
      WeekStart.monday => dayName(DateTime.monday),
      WeekStart.sunday => dayName(DateTime.sunday),
      WeekStart.saturday => dayName(DateTime.saturday),
    };
  }

  Future<void> _pickWeekStart(BuildContext context, WeekStart current) async {
    final weekStart = context.read<WeekStartCubit>();
    final picked = await showDialog<WeekStart>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.firstDayOfWeek),
        children: [
          for (final option in WeekStart.values)
            ListTile(
              title: Text(_weekStartLabel(context, option)),
              trailing: option == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (picked != null) await weekStart.change(picked);
  }

  Future<void> _pickWidgetPeriod(
    BuildContext context,
    DateFilter current,
  ) async {
    final period = context.read<WidgetPeriodCubit>();
    final picked = await showDialog<DateFilter>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.widgetPeriod),
        children: [
          for (final option in WidgetPeriodCubit.options)
            ListTile(
              title: Text(widgetPeriodLabel(context.l10n, option)),
              trailing: option == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (picked != null) await period.change(picked);
  }

  String _themeLabel(BuildContext context, ThemeMode mode) => switch (mode) {
        ThemeMode.system => context.l10n.themeSystem,
        ThemeMode.light => context.l10n.themeLight,
        ThemeMode.dark => context.l10n.themeDark,
      };

  Future<void> _pickTheme(BuildContext context, ThemeMode current) async {
    final theme = context.read<ThemeModeCubit>();
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.theme),
        children: [
          for (final option in ThemeMode.values)
            ListTile(
              title: Text(_themeLabel(context, option)),
              trailing: option == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (picked != null) await theme.change(picked);
  }

  String _scanSaveLabel(BuildContext context, ScanSave value) =>
      switch (value) {
        ScanSave.amount => context.l10n.scanSaveAmount,
        ScanSave.text => context.l10n.scanSaveText,
        ScanSave.photo => context.l10n.scanSavePhoto,
        ScanSave.both => context.l10n.scanSaveBoth,
      };

  Future<void> _pickScanSave(BuildContext context) async {
    final current = SingletonSharedPreference.loadScanSave();
    final picked = await showDialog<ScanSave>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.scanSave),
        children: [
          for (final option in ScanSave.values)
            ListTile(
              title: Text(_scanSaveLabel(context, option)),
              trailing: option == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, option),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              context.l10n.scanSavePhotoNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
    if (picked == null) return;
    await SingletonSharedPreference.setScanSave(picked);
    if (mounted) setState(() {});
  }

  Future<void> _restorePreUpdate(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final bloc = context.read<CounterBloc>();
    final repository = context.read<CounterRepository>();
    final backup = context.read<BackupService>();
    final successMessage = context.l10n.restoreSuccess;
    final failedMessage = context.l10n.restoreFailed;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(context.l10n.restorePreUpdate),
          content: Text(context.l10n.restorePreUpdateConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.restorePreUpdate),
            ),
          ],
        );
      },
    );
    if (!(confirmed ?? false)) return;
    if (repository.hasUpdateSnapshot) {
      String message;
      try {
        backup.restore(await repository.loadUpdateSnapshot(), replace: true);
        message = successMessage;
      } on Object catch (error, stack) {
        CrashReporter.report(error, stack, step: 'restoring the update copy');
        message = failedMessage;
      }
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } else {
      // The older copy, from before the app kept its data in SQLite.
      // Wait for the bloc to actually apply the restore (which also clears the
      // snapshot) before rebuilding, so the now-redundant restore tile is gone
      // on the next frame rather than lingering for a beat.
      final applied = bloc.stream.first;
      bloc.add(RestorePreUpdateBackup());
      await applied;
      messenger.showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
      if (mounted) setState(() {});
    }
  }

  /// Opens [page] outside the app, or shows [failedMessage]. Outside, so the
  /// Play Store app takes its own link where installed (a browser otherwise).
  Future<void> _open(
    BuildContext context,
    Uri page, {
    required String failedMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    bool opened;
    try {
      opened = await launchUrl(
        page,
        mode: LaunchMode.externalApplication,
      );
    } on Object {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        SnackBar(content: Text(failedMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.settings),
      ),
      body: ListView(
        children: [
          _SectionTitle(context.l10n.settingsGeneral),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(context.l10n.languageSettings),
            onTap: () async {
              final localization = context.read<LocalizationCubit>();
              final selectedLanguage = await showDialog<String>(
                context: context,
                builder: (BuildContext context) {
                  return SimpleDialog(
                    title: Text(context.l10n.selectLanguage),
                    children: [
                      ListTile(
                        onTap: () => Navigator.pop(context, 'tk'),
                        title: const Text('Türkmen'),
                      ),
                      ListTile(
                        onTap: () => Navigator.pop(context, 'en'),
                        title: const Text('English'),
                      ),
                      ListTile(
                        onTap: () => Navigator.pop(context, 'ru'),
                        title: const Text('Русский'),
                      ),
                    ],
                  );
                },
              );
              if (selectedLanguage != null) {
                await localization.changeLocale(selectedLanguage);
              }
            },
          ),
          BlocBuilder<CurrencyCubit, String>(
            builder: (context, symbol) {
              return ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: Text(context.l10n.currency),
                subtitle: symbol.isNotEmpty ? Text(symbol) : null,
                onTap: () => _editCurrency(context, symbol),
              );
            },
          ),
          BlocBuilder<ThemeModeCubit, ThemeMode>(
            builder: (context, mode) {
              return ListTile(
                leading: const Icon(Icons.brightness_6_outlined),
                title: Text(context.l10n.theme),
                subtitle: Text(_themeLabel(context, mode)),
                onTap: () => _pickTheme(context, mode),
              );
            },
          ),
          BlocBuilder<WeekStartCubit, WeekStart>(
            builder: (context, weekStart) {
              return ListTile(
                leading: const Icon(Icons.calendar_view_week_outlined),
                title: Text(context.l10n.firstDayOfWeek),
                subtitle: Text(_weekStartLabel(context, weekStart)),
                onTap: () => _pickWeekStart(context, weekStart),
              );
            },
          ),
          BlocBuilder<WidgetPeriodCubit, DateFilter>(
            builder: (context, period) {
              return ListTile(
                leading: const Icon(Icons.widgets_outlined),
                title: Text(context.l10n.widgetPeriod),
                subtitle: Text(widgetPeriodLabel(context.l10n, period)),
                onTap: () => _pickWidgetPeriod(context, period),
              );
            },
          ),
          _SectionTitle(context.l10n.settingsPrivacy),
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: Text(context.l10n.appLock),
            subtitle: Text(context.l10n.appLockSubtitle),
            value: context.watch<AppLockCubit>().state.enabled,
            onChanged: (on) => _toggleAppLock(context, on: on),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_outlined),
            title: Text(context.l10n.hideAmounts),
            subtitle: Text(context.l10n.hideAmountsSubtitle),
            value: context.watch<HideAmountsCubit>().state,
            onChanged: (_) => context.read<HideAmountsCubit>().toggle(),
          ),
          _SectionTitle(context.l10n.settingsCategoriesBudgets),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: Text(context.l10n.categories),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<CategoryScreen>(
                  builder: (context) {
                    return const CategoryScreen();
                  },
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.pie_chart_outline),
            title: Text(context.l10n.budgets),
            subtitle: Text(context.l10n.budgetsSubtitle),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<BudgetPage>(
                  builder: (context) {
                    return const BudgetPage();
                  },
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.repeat),
            title: Text(context.l10n.recurring),
            subtitle: Text(context.l10n.recurringSubtitle),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RecurringPage()),
            ),
          ),
          _SectionTitle(context.l10n.settingsReceipts),
          ListTile(
            leading: const Icon(Icons.document_scanner_outlined),
            title: Text(context.l10n.scanSave),
            subtitle: Text(
              _scanSaveLabel(context, SingletonSharedPreference.loadScanSave()),
            ),
            onTap: () => _pickScanSave(context),
          ),
          _SectionTitle(context.l10n.settingsAutoBackup),
          SwitchListTile(
            secondary: const Icon(Icons.cloud_sync_outlined),
            title: Text(context.l10n.autoBackup),
            subtitle: Text(_autoBackupSubtitle(context)),
            value: context.read<BackupService>().enabled,
            onChanged: (on) => _toggleAutoBackup(context, on: on),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.add_to_drive),
            title: Text(context.l10n.driveSync),
            subtitle: Text(
              _driveSubtitle(context, context.read<DriveSync>()),
            ),
            value: context.read<DriveSync>().enabled,
            onChanged: (on) => _toggleDrive(context, on: on),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: context.read<BackupService>().encrypting,
            builder: (context, on, _) => SwitchListTile(
              secondary: const Icon(Icons.lock_outline),
              title: Text(context.l10n.encryptBackups),
              subtitle: Text(context.l10n.encryptBackupsSubtitle),
              value: on,
              onChanged: (on) => _toggleEncryption(context, on: on),
            ),
          ),
          _SectionTitle(context.l10n.settingsBackupRestore),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(context.l10n.backUp),
            onTap: () async {
              const name = 'back_up.xlsx';
              final messenger = ScaffoldMessenger.of(context);
              final dialogTitle = context.l10n.select_output_file;
              final savedPrefix = context.l10n.save_success;

              // A complete snapshot as a spreadsheet workbook: one tab each for
              // transactions, the full category list (including unused ones),
              // monthly budgets, delete markers and settings (currency),
              // password-protected if set. Built in memory so the picker gets
              // the bytes directly, with no scratch file left behind.
              final bytes =
                  await context.read<BackupService>().encodeForExport();

              final outputFile = await FilePicker.saveFile(
                dialogTitle: dialogTitle,
                fileName: name,
                type: FileType.custom,
                allowedExtensions: ['xlsx'],
                bytes: bytes,
              );

              if (outputFile != null) {
                messenger.showSnackBar(
                  SnackBar(content: Text('$savedPrefix $outputFile')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: Text(context.l10n.restore_backUp),
            onTap: () => restoreBackupFromFile(context),
          ),
          if (context.read<BackupService>().enabled)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(context.l10n.restoreLatest),
              onTap: () => restoreLatestAutoBackup(context),
            ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: Text(context.l10n.restoreFromDrive),
            onTap: () => restoreBackupFromDrive(context),
          ),
          if (context.read<CounterRepository>().hasUpdateSnapshot ||
              context.read<CounterRepository>().hasIncomeExpenseBackup())
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(context.l10n.restorePreUpdate),
              subtitle: Text(context.l10n.restorePreUpdateSubtitle),
              onTap: () => _restorePreUpdate(context),
            ),
          _SectionTitle(context.l10n.settingsAbout),
          ListTile(
            leading: const Icon(Icons.star_outline),
            title: Text(context.l10n.rateApp),
            subtitle: Text(context.l10n.rateAppSubtitle),
            // The listing itself, not the in-app review prompt, which Play
            // may silently throttle.
            onTap: () => _open(
              context,
              _playStoreListing,
              failedMessage: context.l10n.rateAppFailed,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(context.l10n.privacyPolicy),
            onTap: () => _open(
              context,
              _privacyPolicyPage,
              failedMessage: context.l10n.openPageFailed('$_privacyPolicyPage'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The heading of a group of settings.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
