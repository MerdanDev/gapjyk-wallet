import 'dart:async';
import 'dart:developer';

import 'package:drift/drift.dart';
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';

/// SQLite persistence behind `CounterRepository`.
///
/// The app reads its lists synchronously, so the store keeps the last loaded
/// or saved rows in memory and writes only what changed: saving a list
/// computes inserts, updates and deletes against the cached rows and applies
/// them in one transaction, instead of re-encoding everything as the
/// SharedPreferences JSON store did. Writes are queued so they land in order.
class SqliteStore {
  SqliteStore._(this._db);

  final AppDatabase _db;
  Future<void> _pending = Future<void>.value();

  // Entry rows as last written, keyed by uuid (for their positions), and the
  // position the next new row gets. The entries they were written from, in
  // order, are [entries].
  Map<String, EntryRow> _entryRows = {};
  int _nextPosition = 0;
  List<CategoryRow> _categoryRows = [];
  List<BudgetRow> _budgetRows = [];
  Map<String, DeletionRow> _deletionRows = {};
  List<RecurringRow> _recurringRows = [];

  List<IncomeExpense> entries = [];
  List<CounterCategory> categories = [];
  List<CategoryBudget> budgets = [];
  List<EntryDeletion> deletions = [];
  List<RecurringEntry> recurring = [];

  /// Opens [db], copies [migrateFrom] into it first when given (replacing
  /// whatever the tables held, so a repeated migration is harmless), then
  /// loads every table.
  static Future<SqliteStore> open(
    AppDatabase db, {
    LegacyData? migrateFrom,
  }) async {
    final store = SqliteStore._(db);
    if (migrateFrom != null) await store._migrate(migrateFrom);
    await store._load();
    return store;
  }

  Future<void> close() async {
    await _pending;
    await _db.close();
  }

  Future<void> _migrate(LegacyData legacy) async {
    final categories = legacy.categories;
    await _db.transaction(() async {
      await _db.delete(_db.entries).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.budgets).go();
      await _db.delete(_db.deletedEntries).go();
      await _db.batch((b) {
        b
          ..insertAllOnConflictUpdate(_db.categories, [
            for (var i = 0; i < categories.length; i++)
              _categoryRow(categories[i], i),
          ])
          ..insertAllOnConflictUpdate(_db.entries, [
            for (var i = 0; i < legacy.entries.length; i++)
              _entryRow(legacy.entries[i], i),
          ])
          ..insertAllOnConflictUpdate(_db.budgets, [
            for (var i = 0; i < legacy.budgets.length; i++)
              _budgetRow(legacy.budgets[i], i),
          ]);
      });
    });
  }

  Future<void> _load() async {
    final categoryRows = await (_db.select(_db.categories)
          ..orderBy([(t) => OrderingTerm(expression: t.position)]))
        .get();
    final entryRows = await (_db.select(_db.entries)
          ..orderBy([(t) => OrderingTerm(expression: t.position)]))
        .get();
    final budgetRows = await (_db.select(_db.budgets)
          ..orderBy([(t) => OrderingTerm(expression: t.position)]))
        .get();
    final deletionRows = await _db.select(_db.deletedEntries).get();

    _categoryRows = categoryRows;
    categories = categoryRows.map(_category).toList();

    _entryRows = {for (final r in entryRows) r.uuid: r};
    _nextPosition = entryRows.isEmpty ? 0 : entryRows.last.position + 1;
    // A row whose category is gone keeps its uuid; the bloc then assigns the
    // fallback category, as it does for any uncategorized entry.
    entries = entryRows.map(_entry).toList();

    _budgetRows = budgetRows;
    budgets = budgetRows.map(_budget).toList();

    _deletionRows = {for (final r in deletionRows) r.uuid: r};
    deletions = deletionRows.map(_deletion).toList();

    _recurringRows = await (_db.select(_db.recurringEntries)
          ..orderBy([(t) => OrderingTerm(expression: t.position)]))
        .get();
    recurring = _recurringRows.map(_recurring).nonNulls.toList();
  }

  Future<void> saveEntries(List<IncomeExpense> list) {
    final diff = _diff(entries, list);
    entries = [...list];

    // A change that moves surviving entries (e.g. a restore that replaces
    // the list) rewrites the table.
    if (diff == null) {
      final rows = [
        for (var i = 0; i < list.length; i++) _entryRow(list[i], i),
      ];
      _entryRows = {for (final r in rows) r.uuid: r};
      _nextPosition = rows.length;
      return _enqueue(() async {
        await _db.transaction(() async {
          await _db.delete(_db.entries).go();
          await _db
              .batch((b) => b.insertAllOnConflictUpdate(_db.entries, rows));
        });
      });
    }

    // The usual edits (append, edit in place, delete) write only the rows
    // that changed.
    final (:removed, :changed, :added) = diff;
    removed.forEach(_entryRows.remove);
    final upserts = [
      for (final e in changed) _entryRow(e, _entryRows[e.uuid]!.position),
      for (final e in added) _entryRow(e, _nextPosition++),
    ];
    for (final row in upserts) {
      _entryRows[row.uuid] = row;
    }
    if (removed.isEmpty && upserts.isEmpty) return _pending;
    return _enqueue(() async {
      await _db.transaction(() async {
        if (removed.isNotEmpty) {
          await (_db.delete(_db.entries)..where((t) => t.uuid.isIn(removed)))
              .go();
        }
        await _db.batch(
          (b) => b.insertAllOnConflictUpdate(_db.entries, upserts),
        );
      });
    });
  }

  /// What turns [saved] into [list] when the entries kept stay in order and
  /// new ones come last: uuids removed, entries changed in place, entries
  /// added. Null for any other change.
  ///
  /// One walk over both lists. Nearly every entry is the very object saved
  /// last time, so most steps are an identity check; the hash lookups and
  /// row building this replaced cost more than the rest of an edit.
  static ({
    List<String> removed,
    List<IncomeExpense> changed,
    List<IncomeExpense> added,
  })? _diff(List<IncomeExpense> saved, List<IncomeExpense> list) {
    final removed = <String>[];
    final changed = <IncomeExpense>[];
    final added = <IncomeExpense>[];
    Set<String>? savedUuids;
    var j = 0;
    for (final e in list) {
      if (j < saved.length && identical(saved[j], e)) {
        if (added.isNotEmpty) return null;
        j++;
        continue;
      }
      // Built only once something differs.
      savedUuids ??= {for (final s in saved) s.uuid};
      if (!savedUuids.contains(e.uuid)) {
        added.add(e);
        continue;
      }
      // A kept entry after a new one would change order on reload.
      if (added.isNotEmpty) return null;
      // Entries skipped over to reach this one were removed.
      while (j < saved.length && saved[j].uuid != e.uuid) {
        removed.add(saved[j++].uuid);
      }
      // Not ahead: it moved back.
      if (j == saved.length) return null;
      if (saved[j] != e) changed.add(e);
      j++;
    }
    for (; j < saved.length; j++) {
      removed.add(saved[j].uuid);
    }
    // The same uuid twice: let the rewrite sort it out.
    if (added.map((e) => e.uuid).toSet().length != added.length) return null;
    return (removed: removed, changed: changed, added: added);
  }

  Future<void> saveCategories(List<CounterCategory> list) {
    categories = [...list];
    final rows = [
      for (var i = 0; i < list.length; i++) _categoryRow(list[i], i),
    ];
    if (_sameRows(rows, _categoryRows)) return _pending;
    _categoryRows = rows;
    // Few rows, and order changes (the fallbacks are prepended): rewrite.
    return _enqueue(() async {
      await _db.transaction(() async {
        await _db.delete(_db.categories).go();
        await _db.batch(
          (b) => b.insertAllOnConflictUpdate(_db.categories, rows),
        );
      });
    });
  }

  Future<void> saveBudgets(List<CategoryBudget> list) {
    budgets = [...list];
    final rows = [for (var i = 0; i < list.length; i++) _budgetRow(list[i], i)];
    if (_sameRows(rows, _budgetRows)) return _pending;
    _budgetRows = rows;
    return _enqueue(() async {
      await _db.transaction(() async {
        await _db.delete(_db.budgets).go();
        await _db.batch((b) => b.insertAllOnConflictUpdate(_db.budgets, rows));
      });
    });
  }

  Future<void> saveRecurring(List<RecurringEntry> list) {
    recurring = [...list];
    final rows = [
      for (var i = 0; i < list.length; i++) _recurringRow(list[i], i),
    ];
    if (_sameRows(rows, _recurringRows)) return _pending;
    _recurringRows = rows;
    return _enqueue(() async {
      await _db.transaction(() async {
        await _db.delete(_db.recurringEntries).go();
        await _db.batch(
          (b) => b.insertAllOnConflictUpdate(_db.recurringEntries, rows),
        );
      });
    });
  }

  /// Markers only accumulate, except when a restore brings an entry back, so
  /// only the difference is written.
  Future<void> saveDeletions(List<EntryDeletion> list) {
    deletions = [...list];
    final rows = {for (final d in list) d.uuid: _deletionRow(d)};
    final removed =
        _deletionRows.keys.where((u) => !rows.containsKey(u)).toList();
    final upserts = [
      for (final row in rows.values)
        if (_deletionRows[row.uuid] != row) row,
    ];
    _deletionRows = rows;
    if (removed.isEmpty && upserts.isEmpty) return _pending;
    return _enqueue(() async {
      await _db.transaction(() async {
        if (removed.isNotEmpty) {
          await (_db.delete(_db.deletedEntries)
                ..where((t) => t.uuid.isIn(removed)))
              .go();
        }
        await _db.batch(
          (b) => b.insertAllOnConflictUpdate(_db.deletedEntries, upserts),
        );
      });
    });
  }

  Future<void> _enqueue(Future<void> Function() write) {
    // A failed write is reported rather than poisoning the queue; the in-memory
    // lists stay correct for this session either way.
    return _pending = _pending.then((_) => write()).catchError(
      (Object error, StackTrace stack) {
        log('SQLite write failed: $error', stackTrace: stack);
        CrashReporter.report(error, stack, step: 'SQLite write');
      },
    );
  }

  static bool _sameRows<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static EntryRow _entryRow(IncomeExpense e, int position) => EntryRow(
        uuid: e.uuid,
        amountCents: e.amountCents,
        description: e.description,
        categoryUuid: e.categoryUuid,
        createdAt: e.createdAt.toIso8601String(),
        updatedAt: e.updatedAt.toIso8601String(),
        editedAt: e.editedAt?.toIso8601String(),
        receiptImage: e.receiptImage,
        position: position,
      );

  static IncomeExpense _entry(EntryRow r) => IncomeExpense(
        uuid: r.uuid,
        amountCents: r.amountCents,
        description: r.description,
        categoryUuid: r.categoryUuid,
        createdAt: DateTime.parse(r.createdAt),
        updatedAt: DateTime.parse(r.updatedAt),
        editedAt: r.editedAt == null ? null : DateTime.parse(r.editedAt!),
        receiptImage: r.receiptImage,
      );

  static CategoryRow _categoryRow(CounterCategory c, int position) =>
      CategoryRow(
        uuid: c.uuid,
        name: c.name,
        nameKey: c.nameKey,
        type: c.type.name,
        colorCode: c.colorCode,
        iconCode: c.iconCode,
        parentUuid: c.parentUuid,
        archived: c.archived,
        createdAt: c.createdAt.toIso8601String(),
        updatedAt: c.updatedAt.toIso8601String(),
        position: position,
      );

  static CounterCategory _category(CategoryRow r) => CounterCategory(
        uuid: r.uuid,
        name: r.name,
        nameKey: r.nameKey,
        type: CategoryType.fromString(r.type),
        colorCode: r.colorCode,
        iconCode: r.iconCode,
        parentUuid: r.parentUuid,
        archived: r.archived,
        createdAt: DateTime.parse(r.createdAt),
        updatedAt: DateTime.parse(r.updatedAt),
      );

  static BudgetRow _budgetRow(CategoryBudget b, int position) => BudgetRow(
        categoryUuid: b.categoryUuid,
        limitCents: b.limitCents,
        createdAt: b.createdAt.toIso8601String(),
        updatedAt: b.updatedAt.toIso8601String(),
        position: position,
      );

  static DeletionRow _deletionRow(EntryDeletion d) => DeletionRow(
        uuid: d.uuid,
        deletedAt: d.deletedAt.toIso8601String(),
      );

  static EntryDeletion _deletion(DeletionRow r) => EntryDeletion(
        uuid: r.uuid,
        deletedAt: DateTime.parse(r.deletedAt),
      );

  static RecurringRow _recurringRow(RecurringEntry r, int position) =>
      RecurringRow(
        uuid: r.uuid,
        amountCents: r.amountCents,
        description: r.description,
        categoryUuid: r.categoryUuid,
        repeats: r.repeats.name,
        anchorAt: r.anchorAt.toIso8601String(),
        nextAt: r.nextAt.toIso8601String(),
        paused: r.paused,
        deleted: r.deleted,
        createdAt: r.createdAt.toIso8601String(),
        updatedAt: r.updatedAt.toIso8601String(),
        position: position,
      );

  static RecurringEntry? _recurring(RecurringRow r) {
    final repeats = Recurrence.tryParse(r.repeats);
    if (repeats == null) return null;
    return RecurringEntry(
      uuid: r.uuid,
      amountCents: r.amountCents,
      description: r.description,
      categoryUuid: r.categoryUuid,
      repeats: repeats,
      anchorAt: DateTime.parse(r.anchorAt),
      nextAt: DateTime.parse(r.nextAt),
      paused: r.paused,
      deleted: r.deleted,
      createdAt: DateTime.parse(r.createdAt),
      updatedAt: DateTime.parse(r.updatedAt),
    );
  }

  static CategoryBudget _budget(BudgetRow r) => CategoryBudget(
        categoryUuid: r.categoryUuid,
        limitCents: r.limitCents,
        createdAt: DateTime.parse(r.createdAt),
        updatedAt: DateTime.parse(r.updatedAt),
      );
}

/// The lists as the SharedPreferences JSON store held them, for the one-time
/// copy into SQLite. [categories] must already include those that entries
/// only embedded.
class LegacyData {
  const LegacyData({
    required this.entries,
    required this.categories,
    required this.budgets,
  });

  final List<IncomeExpense> entries;
  final List<CounterCategory> categories;
  final List<CategoryBudget> budgets;
}
