# Backup subsystem

Load this when touching backup/restore, `bootstrap.dart` startup order, or the
onboarding/settings backup UI.

## Manual backup (pre-existing)
- `encodeBackup` / `decodeBackup` in
  `lib/counter/infrastructure/backup_codec.dart` — the `.xlsx` workbook (tabs:
  Transactions, Categories, Budgets, Settings) plus legacy-CSV import. `xlsx` is
  the required export format; keep it spreadsheet-openable. A Deleted tab
  (uuid, deletedAt) carries delete markers since version 3; older files have
  none, and older app versions ignore the tab. The Recurring tab came with
  version 4. Both auto and manual backups
  are built by `BackupService.encodeCurrent()`.
- Settings → "Back up" takes `BackupService.encodeForExport()` (protected if a
  password is set) and hands it to `FilePicker.saveFile`. Every restore — the
  Settings "Restore back up" and "restore latest", and onboarding's "Used
  Gapjyk before?" step — goes through `lib/home/presentation/backup_restore_flow.dart`:
  `BackupService.decode` (asking for the password when needed), then Replace
  or Merge, `BackupService.restore(backup, replace:)`, and the currency offer.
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
- **A merged category is matched by uuid, else by its twin**
  (`isSameCategory`: same type and parent, and the same `nameKey`, or for a
  renamed one the same name, ignoring case). The twin keeps its local uuid;
  `CounterCategoryCubit.restoreBackup` records a redirect, so the backup's
  entries (`CounterBloc`) and budgets (`BudgetCubit`) follow it there.
  Otherwise a fresh install's seeded defaults and the backup's would both
  stay. Duplicates of one default already saved, or in a replaced backup,
  are folded into one (`_foldDuplicateDefaults`), at launch too. Category
  deletions have no markers: a merge brings a deleted category back.
- Transactions have trailing `editedAt` and `receiptImage` columns, the latter
  only a file name: photos are not in the backup, and a restored entry whose
  photo isn't on the phone simply shows none; the Categories sheet
  trailing `nameKey`, `parentUuid` and `archived` (TRUE/FALSE) columns (see
  the category-name gotcha in CLAUDE.md). Older files without them infer the
  key from the name and read as top-level and not archived; older app
  versions ignore the extra columns.

## Google Drive sync (optional)
- Settings → "Google Drive sync". When on, `BackupService.backupNow` also
  uploads the same bytes (encrypted if a password is set) to a **"Gapjyk"
  folder in the signed-in user's own Drive** — same date-only name, so a
  same-day upload replaces the file (`PATCH` media upload); older ones beyond
  14 go to the user's Drive trash. Independent of the local auto-backup
  switch: either one makes `backupNow` run; a Drive failure is logged and
  never blocks the local copies.
- `lib/core/drive_auth.dart` — Google Sign-In 7 (`DriveAuth` interface,
  `GoogleDriveAuth`). Scope `drive.file`: the app sees only files it created,
  the user sees normal `.xlsx` files. `googleServerClientId` is the project's
  **Web** OAuth client ID (needed because `google-services.json` lists no web
  client). Android OAuth clients must exist in the wallet-gapjyk Cloud project
  for each package (`dev.merdan.wallet`, `.dev`) and signing SHA-1 —
  with Play App Signing, also the Play **app signing** key's SHA-1. Missing
  ones show up as `clientConfigurationError`, "[28444] Developer console is
  not set up correctly", or a "canceled" sign-in. Required Android clients:

  | Package | SHA-1 | Signs |
  |---|---|---|
  | `dev.merdan.wallet` | `5F:E8:9C:FE:63:1F:B5:C9:13:15:52:94:7F:B0:0C:29:75:19:89:A8` | Play installs (app signing key) |
  | `dev.merdan.wallet` | `98:83:9F:E0:0D:8A:C1:64:69:20:69:56:4D:20:1C:D3:BF:09:CC:AA` | upload key; GitHub release APKs |
  | `dev.merdan.wallet.dev` | `73:68:F5:F6:D2:7D:B0:3A:4D:7A:8B:9C:28:85:15:87:09:56:BF:A5` | local debug builds |

  The consent screen is External and In production; keep the scopes to
  `drive.file` (non-sensitive), or Google's verification review applies.
- `lib/core/drive_client.dart` — the REST calls over `http`; the development
  flavor uses a "Gapjyk Dev" folder, so it never touches the real backups; `drive_sync.dart`
  — on/off, account email and last upload time (prefs), upload + prune.
- Restore: "Restore from Google Drive" in Settings and onboarding lists the
  folder's backups (signing in if needed, without turning sync on) and feeds
  the picked file to `restoreBackupBytes`.
- On close the upload runs while the app is backgrounded; if Android kills it
  first, the next open uploads the same day's file again.
- Tests: `test/core/drive_sync_test.dart` runs the client against an
  in-memory fake of the Drive API (`MockClient`) and a fake `DriveAuth`.

## Password protection (optional)
- Settings → "Password-protect backups". When on, **every** backup file (manual
  and automatic) is an `.xlsx` encrypted the way Excel's "Encrypt with
  Password" does it — ECMA-376 agile encryption, AES-256 / SHA-512 / 100 000
  rounds, in an OLE2 compound file (`lib/core/office_encryption.dart`,
  `lib/core/compound_file.dart`, pointycastle). Excel, LibreOffice and Numbers
  open it after asking for the password, so the spreadsheet promise holds; the
  file name stays `.xlsx`, so prune and pickers are unaffected.
- Verified against msoffcrypto-tool both ways (it decrypts ours with its HMAC
  integrity check; we read `test/fixtures/encrypted_by_msoffcrypto.xlsx`), and
  the `\x06DataSpaces` streams match Office's bytes. Not yet opened in Excel
  itself — do that by hand after changing the format code.
- The password lives in `flutter_secure_storage` (`BackupPasswordStore`), never
  SharedPreferences: `allowBackup` is on, so Android's device backup uploads
  prefs. Secure storage doesn't move to a new phone; there the switch reads off
  and a restore asks for the password. It is read once at startup
  (`BackupService` waits for it before encoding).
- Encrypting/decrypting runs in `Isolate.run` (the key derivation is slow on
  purpose). `decode` throws `BackupPasswordNeeded(wrongPassword:)`: false when
  no password was tried (or only the stored one, which may simply belong to a
  different file), true when a typed one was wrong. Office 2007 "standard"
  encryption throws `UnsupportedEncryptionException`.
- Lost password = unrestorable protected backups; the set-password dialog says so.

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
  No debounce/dirty-flag — safe because every data change is saved to the
  database at once, so the next open captures a crashed session.
- Onboarding has a "Used Gapjyk before?" page (second, after language) that
  restores from a picked file — after a reinstall the private copies are gone,
  but the durable ones in `Download/Gapjyk/` can be picked. A restored currency
  is copied into the onboarding currency field, which `_finish` saves.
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
`CrashReporter.attach()` + `AnalyticsService.attach()`, `SharedPreferences`, and `CounterRepository.open()`
(local SQLite; see [storage](storage.md)). Everything else
(analytics network calls, notifications, FCM, home widget, the on-open backup)
runs **after** `runApp` via `_guard` (try/catch + timeout). Keep new startup
work off the pre-`runApp` path unless the first frame genuinely needs it — a
blocking call there is what stranded the app on the splash screen (FCM
`getToken`, fixed in 2.1.0).

**Reminders** (daily and one-off) use exact alarms only where no permission is needed, before
Android 12: there Android may hold an inexact one set a day ahead for up to 18 hours (measured
on Android 10). `DailyReminderCubit.start` schedules the daily one again at every open.

**Measure startup on a release build only.** On a Huawei MAR-LX1M (Android 10) release starts
in about 0.8 s, of which our Dart code is about 0.25 s; profile and debug builds are debuggable
and take 3-8 s, mostly Android opening unshrunk dex files. Wait 8 s before killing the app, or
the driver's shader cache isn't saved and every launch looks like the first one.

**First launch after an install or update** also compiles shaders. Impeller on OpenGL does all of
them before the first frame (3.3 s to start; 1.5 s with Skia), so `MainActivity` turns Impeller off
on phones where Flutter picks OpenGL: Huawei, and MediaTek below Android 12. The
`ImpellerLazyShaderInitialization` manifest flag does not help: OpenGL ignores it in 3.41.9.
Flutter has deprecated the opt-out, so check it still works, or is still needed, on each upgrade.

## Tests
`test/core/office_encryption_test.dart` covers the format (with a low
`spinCount` for speed); `test/home/backup_restore_flow_test.dart` the unlock
dialog. `initTestPreferences` resets the secure-storage mock (no password).
`test/core/backup_service_test.dart` mocks `plugins.flutter.io/path_provider`
(no new dependency) and relies on `Platform.isAndroid/isIOS` both being false on
the test host, so only the private copy is exercised. Uses `createTestApp`.
