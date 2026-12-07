# Backup subsystem

Load this when touching backup/restore, `bootstrap.dart` startup order, or the
onboarding/settings backup UI.

## Manual backup (pre-existing)
- `encodeBackup` / `decodeBackup` in
  `lib/counter/infrastructure/backup_codec.dart` — the `.xlsx` workbook (tabs:
  Transactions, Categories, Budgets, Settings) plus legacy-CSV import. `xlsx` is
  the required export format; keep it spreadsheet-openable. A Deleted tab
  (uuid, deletedAt) carries delete markers since version 3; older files have
  none, and older app versions ignore the tab. Both auto and manual backups
  are built by `BackupService.encodeCurrent()`.
- Settings → "Back up" builds bytes from the live bloc and cubits and hands them to
  `FilePicker.saveFile`; "Restore back up" reads a file and applies via
  `_applyBackup` (shared with auto-restore), which asks Replace or Merge and
  calls `BackupService.restore(backup, replace:)`.
- **Decoding is lenient per row**: a row with no amount or no date at all is
  skipped and counted in `BackupData.skippedRows` (the restore snackbar reports
  it); one missing date is filled from the other; real date cells (a workbook
  re-saved in Excel/Sheets) are read as local time. A file with nothing
  readable still throws.
- **Replace** makes entries, categories and budgets exactly the backup's (plus
  the fallback "Other" categories, and categories a legacy CSV only embeds in
  its entries; our delete markers are kept, minus those for entries the
  backup holds); **Merge** keeps, per uuid, the most recent change by
  `lastEditAt` (`editedAt`, else `createdAt`; never `updatedAt`, which is the
  picked date) — a deletion counts as a change at `deletedAt`, winning ties.
  So a merge never brings back an entry deleted after the backup was taken,
  and a backup's markers delete local entries not edited since. Categories are restored before entries, which refer to
  them by uuid; an unknown uuid gets the fallback. A legacy CSV line carries
  its category inline: `decodeBackup` lifts those into `categories`.
- Transactions have a trailing `editedAt` column; the Categories sheet a
  trailing `nameKey` column (see the category-name
  gotcha in CLAUDE.md); older files without it infer the key from the name.

## Automatic backup
- `lib/core/backup_service.dart` — one `BackupService` in `AppDependencies`
  (`context.read<BackupService>()`). `backupNow()` reuses `encodeBackup` from
  the live state and writes two copies, then
  prunes each to the newest 14. **No-op when disabled or when there are zero
  transactions** — the empty-store guard stops a wiped session from overwriting
  a good same-day backup.
- **Filenames are date-only** (`gapjyk-backup-YYYY-MM-DD.xlsx`): same-day writes
  overwrite, so at most one file per day. Prune/sort logic depends on that
  lexical order — don't switch to date+time without also fixing prune.
- **Two locations:**
  - Private: `getApplicationSupportDirectory()/backups/` — feeds "restore
    latest automatic backup". Wiped on clear-data/uninstall.
  - Durable (survives uninstall): Android → MediaStore `Download/Gapjyk/` via
    the `dev.merdan.wallet/backup` MethodChannel in
    `android/.../MainActivity.kt`; iOS → `getApplicationDocumentsDirectory()`,
    exposed in Files via the `UIFileSharingEnabled` /
    `LSSupportsOpeningDocumentsInPlace` keys in `ios/Runner/Info.plist`.
- **Triggers: on open and on close only.** The on-close trigger is a
  `WidgetsBindingObserver` (`paused`) registered in `bootstrap.dart`; the
  on-open one is a single `backupNow()` in the post-`runApp` background init.
  No debounce/dirty-flag — safe because every data change persists to
  SharedPreferences synchronously, so the next open captures a crashed session.
- Enable flow: onboarding `_BackupPage` and the Settings `SwitchListTile` both
  call `BackupService.setEnabled(value: true)`, which flips the pref
  and takes an immediate backup. On Android 10+ MediaStore needs no runtime
  permission; on API 23–28 the durable write needs `WRITE_EXTERNAL_STORAGE`
  (manifest maxSdk 28), requested at runtime by `setEnabled(true)` through the
  channel's `ensureStoragePermission`. If denied, the durable write fails
  (logged) and only the private copy is kept. Prune only touches
  `gapjyk-backup-*.xlsx` files in `Download/Gapjyk/`.
- `lastAutoBackupAt` is set once the private copy is written; the durable copy
  is attempted afterwards and its failure doesn't affect the timestamp.

## Startup order (hardened)
`bootstrap.dart` runs only the first-frame essentials before `runApp` —
`WidgetsFlutterBinding`, a guarded+timed `Firebase.initializeApp` +
`AnalyticsService.attach()`, `SharedPreferences`, and `CounterRepository.open()`
(local SQLite; see [storage](storage.md)). Everything else
(analytics network calls, notifications, FCM, home widget, the on-open backup)
runs **after** `runApp` via `_guard` (try/catch + timeout). Keep new startup
work off the pre-`runApp` path unless the first frame genuinely needs it — a
blocking call there is what stranded the app on the splash screen (FCM
`getToken`, fixed in 2.1.0).

## Tests
`test/core/backup_service_test.dart` mocks `plugins.flutter.io/path_provider`
(no new dependency) and relies on `Platform.isAndroid/isIOS` both being false on
the test host, so only the private copy is exercised. Uses `createTestApp`.
