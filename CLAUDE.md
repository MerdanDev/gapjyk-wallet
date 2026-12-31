# Wallet (gapjyk-wallet) — agent guide

**What it is:** Flutter personal-finance app — balance tracking, budgets, a transaction
calendar, and receipt scanning (OCR). Ships on Play Store. Scaffolded with Very Good CLI.
**Stack:** Flutter · bloc + flutter_bloc (state) · Firebase (core/analytics/messaging/crashlytics) ·
flutter_onnxruntime + flutter_tesseract_ocr (receipt OCR) · syncfusion_flutter_charts · flutter_local_notifications ·
home_widget · drift/SQLite (data) · shared_preferences (settings) · flutter_secure_storage +
pointycastle (backup password/encryption) · google_sign_in + http (Drive sync) · intl/l10n.
Lint: `very_good_analysis`.

## Commands
| Task | Command |
|---|---|
| Install | `flutter pub get` |
| Run (dev) | `flutter run --flavor development --target lib/main_development.dart` |
| Test | `flutter test` (or `very_good test --coverage`) |
| Lint / analyze | `flutter analyze` |
| Benchmark | `flutter test tool/benchmark/hot_paths_test.dart` — by hand, after touching the list, search, charts or saving; baseline in its header |
| Localizations | `flutter gen-l10n` after ARB edits (`lib/l10n/arb/`) |
| DB codegen | `dart run build_runner build` after editing `lib/core/database/`; commit the `.g.dart` |
| Build | `flutter build appbundle --flavor production --target lib/main_production.dart` |
| Release APK | tag `vX.Y.Z` matching `pubspec.yaml`; `release.yaml` builds and publishes it |

## Architecture
- **Feature-first** (`lib/{counter,home,onboarding,l10n}`, shared code in `lib/core`), each
  layered application / domain / infrastructure / presentation. State is bloc/cubit.
- **No singletons:** `lib/app/app_dependencies.dart` builds every bloc/cubit/service once
  around the opened `CounterRepository` and provides them above `MaterialApp`; widgets use
  `context.read/watch`. Cubits never call each other — dependents subscribe to streams (a
  category change → `CounterBloc` re-checks entries, `BudgetCubit` prunes budgets).
- **3 flavors** (`main_*.dart`) plus a bare `main.dart`; prefer the flavored targets.

## Gotchas
- **The release workflow refuses a tag that disagrees with `pubspec.yaml`.** Because this app
  ships on Play, where the build number may only climb, pubspec stays the source of truth and
  the tag merely records it — bump the version first, then tag.
- **Don't move the release APK's `--target-platform` into Gradle.** Dropping x86_64 shrinks the
  GitHub APK, but the Play bundle must keep it or Chromebooks and x86 devices can't install.
- `lib/counter/` is the **core transactions feature** despite its scaffold name (only
  `CounterCubit` is scaffold). `CounterBloc.state.entries`: every entry, unfiltered; the main
  page's list: `TransactionFilterCubit`; `BudgetAlerts.check` wraps user edits, not restores.
- **Receipt scan has two engines**: PP-OCRv5 (development builds only, on trial) and Tesseract,
  its fallback and the only one in production. Load **Deeper notes → receipts** before touching it.
- **Dev builds back up to a separate "Gapjyk Dev" Drive folder** (`DriveClient.folderName`, by
  `appFlavor`): both flavors share a Google project, so in one folder they overwrote each other.
  A build run without `--flavor` counts as production.
- **CI and release builds pin Flutter 3.41.9** (`main.yaml`, both jobs in `release.yaml`): a
  floating `stable` broke them when 3.47 deprecated `package:flutter/material.dart` (infos are
  fatal). Upgrade the local SDK and all three pins together, migrating what it deprecates — and
  the shared `flutter_package.yml`, pinned by commit (v1.20.1): its `very_good_cli` must run on that Dart.
- CI (`.github/workflows/main.yaml`) enforces `very_good_analysis` + coverage, all files in one
  isolate in random order. Each test builds its own state: `app = await createTestApp()` in
  `setUp` (not in a `testWidgets` body: it waits on real time), then `pumpApp(w, app: app)`.
- **`bootstrap.dart` must not block the first frame** — a blocking pre-`runApp` call strands
  the app on the splash screen. Allowed list, `_guard`, how to
  measure startup, and why some phones skip Impeller: **Deeper notes → backup**.
- **Report a swallowed failure with `CrashReporter.report`, never `FirebaseCrashlytics`** — error
  messages quote amounts and descriptions, so only type, code and stack go out.
- **A transaction's date is `updatedAt` (via `IncomeExpense.occurredAt`), not `createdAt`.**
  `updatedAt` holds the user-picked time; every filter, sort, calendar/chart bucket and budget
  total keys off it. Don't bump it on non-time edits (e.g. recategorizing) — the entry would
  jump to today. "When was it last edited" is `editedAt` (stamped on add/edit), not `updatedAt`.
- **`IncomeExpense` / `CounterCategory` equality must cover every field.** `CounterState`
  compares its list element-wise and Bloc drops a state equal to the last one, so narrower
  `props` silently swallow edits. To match "the same entity" across edits, compare `uuid`.
- **An entry holds only `categoryUuid`; resolve it with `CounterCategoryCubit.byUuid`.** A
  rename changes no entry, so `CounterState` stays equal: a widget that shows a category must
  rebuild on the cubit too (`CategoryBuilder`, or a listener as in the calendar).
- **Show categories via `displayName(l10n)`, never `.name`.** Unedited defaults carry a
  `nameKey` (translated per locale); a rename clears it. Data without the field infers the
  key from the English default name (`defaultCategoryKeyFor`). New default → add key + ARB.
- **List categories via `CounterCategoryCubit.tree` / `activeOf(type)`, not `.state`.** They
  give display order (subcategories under their parent) and hide archived ones. A parent's
  budget, filter and entry list cover its children: `withChildren(uuid)`. A merged category is
  gone: its entries and budget follow `resolve(uuid)`. Defaults seed under fixed uuids
  (`default-<key>`); restores match the rest by twin — **Deeper notes → backup**.
- **Money is whole cents (`int`: `amountCents`, `limitCents`).** Decimals only at the edges
  (`lib/core/money.dart`, charts, JSON/xlsx — which keep decimals for old versions and Excel).
- **Show amounts with `context.watchAmountText()`, not `formatAmount`** — or "Hide amounts" misses them.
- **Data lives in SQLite (drift) behind `CounterRepository`.** The SharedPreferences JSON keys
  (`incomeExpenseList`, …) are a frozen pre-migration copy: never read or write data there.
  **Every schema change gets its own `schemaVersion` and upgrade step** (released phones are on 3 and
  4), plus `test/fixtures/schemas/v<N>.sql`; never edit an old step. **Deeper notes → storage**.

## Decisions
- **Auto-backup writes on app open and close only** (no on-every-change / debounce) — the user
  chose session-granularity; every change is saved to the database at once, so the next open
  covers a crash. To two places: a private copy and a durable one that survives uninstall.
- **Google Drive sync uploads to the user's own Drive only, on open and close** — visible
  `.xlsx` files in a "Gapjyk" folder (`drive.file` scope), not a hidden app folder and never a
  project-owned Drive: backups stay spreadsheets the user owns; no two-way merge.
- **Restore asks Replace or Merge every time** — Replace = exactly the backup; Merge keeps deletions.
- **First day of week follows the device region**, overridable in Settings (`WeekStartCubit`) —
  drives the week filter and calendar columns.
- **What a scan saves is a setting (`ScanSave`: amount, + text, + photo, both)** — amount only by
  default, as the OCR text is long and noisy. Text is stored as Markdown, laid out on tap.
- **The user picks the chart** (treemap by default, donut, bars; budgets shown): in the app on the
  Charts page, on the home screen by which widget they add — one per chart, plus budget status.
- **Home tabs switch only from the bottom bar** (no swipe) — swiping fought swipe-to-delete
  and the calendar's month paging.
- **Categories are archived, not deleted** — a swipe archives (with Undo); deleting for good
  is offered only from the Archived section. Entries keep an archived category's label.
- **Recurring transactions are added by themselves**, when the app opens or returns (nothing runs
  while it's closed), one per missed date. Rules: **Deeper notes → storage**.
- **The app lock is the phone's own screen lock**, no PIN of our own — the user's choice; nothing to
  store or forget. **Deeper notes → app lock**.
- **Deleting a transaction asks nothing and offers Undo** (`deleteEntryWithUndo`). Deletions without
  an undo (categories for good, rules, reminders) still ask.
- **A running month is compared up to the same day of the last one** (Trends, `compareMonths`) —
  against a whole month, spending would look low until the last day.
- **Hot paths stay synchronous Dart, not SQL queries** — measured first: the cost was avoidable
  work, search needs translated names SQL can't match, and async reads meant rewriting every screen.

## Deeper notes
- [roadmap](docs/ROADMAP.md) — agreed architecture changes and feature ideas; load when planning.
- [home-screen widgets](docs/home_widget_setup.md) — the five widgets, how data reaches them, what
  happens when a period ends. Load when touching `WidgetService` or the native widgets.
- [storage](.claude/docs/storage.md) — SQLite schema, the one-time migration from
  SharedPreferences, incremental writes, test databases. Load when touching persistence.
- [receipts](.claude/docs/receipts.md) — the two OCR engines, image clean-up, what was measured,
  and what enabling PP-OCRv5 in production takes. Load when touching receipt scanning.
- [app lock](.claude/docs/app-lock.md) — when it locks, hidden amounts, and what `MainActivity` must
  stay. Load when touching either, or the Android activity or themes.
- [crash reporting](.claude/docs/crash-reporting.md) — what is sent and never sent, what counts as
  a failure, the Gradle plugin. Load when touching error handling.
- [backup](.claude/docs/backup.md) — backup/restore, the dual (private + MediaStore/Files)
  auto-backup (date-only names, prune to 14), Google Drive sync, Excel-compatible password
  protection, and the
  hardened `bootstrap.dart` startup order. Load when touching startup, backup, or the
  onboarding/settings backup UI.

---

## Working rules for agents

This file is the map for this repo. Trust it as the starting point — don't re-survey what it
already answers. But verify a specific before relying on it; if a path, command, or version has
drifted, fix it here as part of your change. A doc that lies costs more than no doc.

**Keep it current in the same change that makes it stale** — new command, moved module, changed
convention, discovered gotcha. Never leave it for later.

- Corrections and durable facts → the section above where they belong.
- Over ~30 lines, or specific to one subsystem → `.claude/docs/<topic>.md`, linked from a
  **Deeper notes** section with a one-line hook. Load those only when touching that area.
- Prune as readily as you add. Delete what's no longer true.
- This is an index, not an encyclopedia. Past ~100 lines, the excess belongs in `.claude/docs/`.
  Every line here competes with the actual work for context.

**Don't write:** what the code, `README`, or `git log` already states plainly; narration of what
you did this session; speculation; generated file trees.

**Accepted preferences** — when the user states a preference, corrects your approach, or approves
an option, and it still applies next week, add it under **Decisions** as `- <rule> — <why>`.
Durable choices only, not one-off task instructions. If a new preference contradicts one already
written, replace it rather than stacking a contradiction.
