# Storage (SQLite)

Load when touching persistence: `CounterRepository`, `SqliteStore`, the drift
schema, or anything that reads/writes transactions, categories or budgets.

## Shape
- Schema: `lib/core/database/app_database.dart` (drift). Tables `entries`,
  `categories`, `budgets`, `deleted_entries`, `recurring_entries`. Dates are ISO-8601 **text** (`toIso8601String` /
  `DateTime.parse`), the same as the old JSON, so local times and microseconds
  round-trip and migrated data compares equal. Each table has a `position`
  column holding list order (entry order breaks ties between equal times).
- Money is INTEGER cents (`entries.amount_cents`, `budgets.limit_cents`).
  Schema v1 had REAL decimal units; the v2 `onUpgrade` rebuilds both tables
  with `drift`'s `alterTable` (indexes are re-created) converting with
  `ROUND(x * 100)` — without ROUND, `-0.29` would truncate to `-28`.
- An entry stores only `category_uuid`, in the table and in memory
  (`IncomeExpense.categoryUuid`). A row whose category is gone keeps the
  dangling uuid until `CounterBloc._withDefaultCategories` points it at the
  fallback "Other".
- Indexes on `entries.updated_at` and `entries.category_uuid`.
- `categories.parent_uuid` / `categories.archived` (schema v4, added
  columns): subcategories, one level deep, and archiving.
  `categories.position` is the order the user drags.
- `entries.receipt_image` (schema v5): file name of the receipt photo. The JPEG
  is a file in `<app support>/receipts/` (`ReceiptImageStore`), written when the
  entry is saved and deleted by `CounterBloc` with the entry or on removal.
  Excluded from Android's cloud backup (`res/xml/backup_rules.xml`,
  `data_extraction_rules.xml`): past 25 MB Android backs up nothing at all.
- `deleted_entries` (schema v3): a delete marker (uuid, `deleted_at`) per
  deleted entry, never pruned (see `EntryDeletion`). Written by diff. The
  SharedPreferences fallback keeps markers for the session only.

- `recurring_entries` (schema v6): the rules for repeating transactions
  (`RecurringEntry`), tiny and always rewritten. A deleted rule stays as a row
  with `deleted` set, its marker in a merge. The SharedPreferences fallback
  keeps rules for the session only.

## Upgrades
- Released versions: v2.4.0 and v2.5.0 have schema 3, v2.6.0 has 4; before
  that, the JSON store.
- **One step per version, in one transaction with `user_version`.** Drift sets
  the version only after `onUpgrade`; without ours inside the transaction, an
  app killed in between would repeat a step and never open again.
- To change the schema: bump `schemaVersion`, add an `if (from < N)` step, and
  run `test/counter/schema_upgrade_test.dart`. It fails with the text to save as
  `test/fixtures/schemas/v<N>.sql`, then upgrades from every recorded version and
  compares the result with a fresh install. (`drift_dev schema` does not build
  with our drift version, hence the plain SQL.)
- `alterTable` and `createTable` use today's table, not the one of their step:
  a new column in a table an old step rebuilds must be skipped there, as
  `receipt_image` is for v1.
- A newer database under an older app is refused, not opened.
- **A copy is made first, on every upgrade** (`takeUpdateSnapshot`, `VACUUM INTO`
  `before-update/` beside the database), so users need no manual backup. Only the
  latest is kept. Settings → "Restore data from before update" puts it back
  (`loadUpdateSnapshot`, which upgrades a temporary copy of it). When the copy
  fails, the upgrade goes on without it: better than locking the user out.
- When it can't open, `bootstrap` shows `DatabaseErrorApp` (try again) and runs
  nothing else, so no backup of an empty app replaces a good one.

## The overall budget
A `CategoryBudget` whose `categoryUuid` is `overallBudgetId` (`'overall'`), read
with `BudgetCubit.overall`. An ordinary row, so the schema and the backup sheet
needed no change; older versions prune it as an orphan. Code that goes through
`BudgetCubit.state` must expect a budget without a category.

## Deleting an entry
- A swipe sends `RemoveEvent(undoable: true)`; Undo sends `UndoRemoveEvent`, which
  stamps `editedAt` so a backup made in between can't delete it again on a merge.
- The receipt photo goes when the offer ends (`RemoveFinalEvent`). An app killed
  in those seconds leaves the file behind, which is harmless.

## Recurring transactions
- `RecurringCubit.postDue()` turns due occurrences into ordinary entries
  (`PostRecurringEvent`). Called first after `runApp`, on resume, and after an
  edit or restore. It saves the entries before moving `next_at`, so a crash in
  between repeats the work instead of losing an entry.
- **An occurrence's entry uuid is derived from the rule and the date**
  (`entryUuid`), and the bloc skips uuids it has or has a delete marker for.
  Don't make it random: that is what stops duplicates after a restore.
- Occurrences are counted from `anchor_at`, never from the last one, or a rule
  for the 31st would drift to the 28th after February.
- Posting never bumps `updated_at` (it decides merges). Resuming a paused rule
  skips what was missed. A new rule's first entry, if not in the future, is
  saved by the add dialog like any other (it may carry a receipt photo).
- Backups: the Recurring sheet, since version 4. A file without the sheet
  leaves the local rules alone, even with Replace.

## The repository is still synchronous
`CounterRepository` keeps a synchronous API: `SqliteStore` holds the loaded
lists in memory, and `set…List` diffs against the rows last written and queues
one transaction with only the inserts/updates/deletes (writes are serialized
through `_pending`). Append / edit-in-place / delete take the incremental path:
`_diff` walks the saved and new entry lists once, mostly by identity (the
bloc reuses unchanged entry objects), so an edit costs ~0.5 ms at 10k entries.
Any reorder, or a new entry before kept ones (e.g. restore), rewrites the
table. `sqlite_storage_test` replays random change sequences across restarts. Categories and budgets are tiny
and always rewritten when changed. A category rename touches no entry.

## Migration and fallback (backward compatibility)
- `CounterRepository.open()` runs in `bootstrap.dart` after SharedPreferences,
  before runApp; the instance goes into `AppDependencies`.
- First run (`KeyData.sqliteMigrationDone` unset): the JSON lists are decoded
  with the existing readers (all legacy formats) and copied in one
  transaction, replacing table contents, so a repeated copy is harmless.
  Legacy entries embed a full category copy; `withEmbeddedCategories` adds
  any missing from the list so no entry loses its label. (`fromMap` reads
  both `categoryUuid` and the old embedded `category`.) Then the flag is set. **The JSON keys are left as a
  frozen recovery copy and never written again.**
- SQLite fails before the copy → stays on SharedPreferences (old behaviour).
  Fails after → `init` rethrows: the JSON is stale, and falling back would
  show old data and lose the session's edits.
- No downgrade path: an older build would read the frozen JSON.

## Schema changes
See **Upgrades** above.

## Tests
`createTestApp` opens `CounterRepository.open(database: testDatabase())`, a
fresh in-memory DB per test migrated from the seeded preferences. It is never
closed: a write queued inside a widget test's fake-async zone never completes
after that test, so awaiting `close()` would hang the run. Storage
behaviour (migration, reopen, order, fallback) is in
`test/counter/sqlite_storage_test.dart`, using a temp-file database. sqlite3
3.x bundles SQLite via build hooks, so no system library is needed.
