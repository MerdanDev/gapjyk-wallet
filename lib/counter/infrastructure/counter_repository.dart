import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:wallet/core/crash_reporter.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/database/update_snapshot.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/counter/domain/transaction_criteria.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/counter/infrastructure/sqlite_store.dart';

/// Persistence for transactions, categories and budgets.
///
/// Backed by SQLite once [open] succeeds: the first launch after the upgrade
/// copies the SharedPreferences JSON lists into the database (leaving the
/// JSON in place, untouched, as a recovery copy) and from then on the
/// database is the source of truth. If SQLite cannot open before that copy
/// was ever made, everything reads and writes the JSON store as before.
///
/// One instance is opened at startup and handed to the blocs and cubits that
/// need it (see `AppDependencies`); tests open their own on an in-memory
/// database.
class CounterRepository {
  CounterRepository._(this._store, this._updateSnapshot);

  /// A repository on the SharedPreferences JSON store only, as before the
  /// SQLite migration.
  @visibleForTesting
  CounterRepository.legacy()
      : _store = null,
        _updateSnapshot = null;

  SqliteStore? _store;

  /// See [takeUpdateSnapshot]. Null when no update has made one.
  final File? _updateSnapshot;

  /// Delete markers in the SharedPreferences fallback, which has no place
  /// for them: they last only for the session there.
  List<EntryDeletion> _legacyDeletions = [];

  /// Likewise the rules for repeating transactions.
  List<RecurringEntry> _legacyRecurring = [];

  /// Whether SQLite is the active store.
  bool get usesSqlite => _store != null;

  /// Opens the database (or [database], e.g. an in-memory one in tests),
  /// migrating the SharedPreferences data into it on first run, and loads
  /// it. Call once SharedPreferences is ready and before any bloc or cubit
  /// reads its initial state.
  static Future<CounterRepository> open({AppDatabase? database}) async {
    final migrated = SingletonSharedPreference.loadSqliteMigrationDone();
    AppDatabase? db;
    try {
      db = database ?? AppDatabase();
      final store = await SqliteStore.open(
        db,
        migrateFrom: migrated
            ? null
            : LegacyData(
                entries: _legacyIncomeExpenseList(),
                // Entries used to embed a full copy of their category. Keep
                // any missing from the list, so no entry loses its label.
                categories: withEmbeddedCategories(
                  _legacyCounterCategoryList(),
                  SingletonSharedPreference.loadIncomeExpenseList(),
                ),
                budgets: _legacyCategoryBudgetList(),
              ),
      );
      if (!migrated) {
        await SingletonSharedPreference.setSqliteMigrationDone(value: true);
      }
      return CounterRepository._(store, await _findSnapshot(db));
    } on Object catch (error, stack) {
      await db?.close().catchError((Object _) {});
      // Before the first copy, the JSON store is still current: keep using
      // it. After, it is stale, and silently falling back would show old
      // data and lose this session's edits on the next launch.
      if (migrated) rethrow;
      log(
        'SQLite unavailable, staying on SharedPreferences: $error',
        stackTrace: stack,
      );
      CrashReporter.report(error, stack, step: 'moving data to SQLite');
      return CounterRepository.legacy();
    }
  }

  static Future<File?> _findSnapshot(AppDatabase db) async {
    try {
      final file = await updateSnapshotFile(db);
      return file != null && file.existsSync() ? file : null;
    } on Object catch (error, stack) {
      CrashReporter.report(error, stack, step: 'finding the update copy');
      return null;
    }
  }

  /// Whether the data as it was before the last database upgrade is kept.
  bool get hasUpdateSnapshot => _updateSnapshot != null;

  /// The data as it was before the last database upgrade.
  ///
  /// Read from a copy, which goes through the upgrade itself: the kept file
  /// stays as the old version left it, and can be restored again.
  Future<BackupData> loadUpdateSnapshot() async {
    final dir = await Directory.systemTemp.createTemp('update-snapshot');
    try {
      final copy = await _updateSnapshot!.copy('${dir.path}/wallet.sqlite');
      final db = AppDatabase(NativeDatabase(copy));
      try {
        final store = await SqliteStore.open(db);
        return BackupData(
          categories: store.categories,
          budgets: store.budgets,
          entries: store.entries,
          deletions: store.deletions,
          // None may only mean that version had no such thing: keep ours.
          recurring: store.recurring.isEmpty ? null : store.recurring,
        );
      } finally {
        await db.close();
      }
    } finally {
      await dir.delete(recursive: true);
    }
  }

  /// Waits for queued writes, then closes the database.
  Future<void> close() async {
    final store = _store;
    _store = null;
    await store?.close();
  }

  Future<bool> setIncomeExpenseList(List<IncomeExpense> data) async {
    final store = _store;
    if (store != null) return store.saveEntries(data).then((_) => true);
    return SingletonSharedPreference.setIncomeExpenseList(
      jsonEncode(data.map((e) => e.toMap()).toList()),
    );
  }

  List<IncomeExpense> getIncomeExpenseList() {
    final store = _store;
    if (store != null) return [...store.entries];
    return _legacyIncomeExpenseList();
  }

  static List<IncomeExpense> _legacyIncomeExpenseList() {
    final rawData = SingletonSharedPreference.loadIncomeExpenseList();
    if (rawData == null) return [];
    final decoded = jsonDecode(rawData) as List;
    return decoded
        .map((e) => IncomeExpense.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  /// Whether a pre-migration snapshot of the income/expense data exists.
  bool hasIncomeExpenseBackup() {
    final raw = SingletonSharedPreference.loadIncomeExpenseBackup();
    return raw != null && raw.isNotEmpty;
  }

  /// Decodes the one-time snapshot taken before the title→category migration,
  /// or null if none was stored.
  List<IncomeExpense>? getIncomeExpenseBackup() {
    final raw = SingletonSharedPreference.loadIncomeExpenseBackup();
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw) as List;
    return decoded
        .map((e) => IncomeExpense.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  /// The categories the pre-migration snapshot's entries embedded.
  List<CounterCategory> getIncomeExpenseBackupCategories() =>
      withEmbeddedCategories(
        const [],
        SingletonSharedPreference.loadIncomeExpenseBackup(),
      );

  /// [categories] plus every category embedded in the legacy JSON entry
  /// list [rawEntries] whose uuid is not among them, in first-seen order.
  @visibleForTesting
  static List<CounterCategory> withEmbeddedCategories(
    List<CounterCategory> categories,
    String? rawEntries,
  ) {
    final result = [...categories];
    if (rawEntries == null || rawEntries.isEmpty) return result;
    final known = {for (final c in categories) c.uuid};
    for (final e in jsonDecode(rawEntries) as List) {
      final c = IncomeExpense.embeddedCategoryOf(e as Map<String, dynamic>);
      if (c != null && known.add(c.uuid)) result.add(c);
    }
    return result;
  }

  /// Drops the pre-migration snapshot once it is no longer needed (e.g. after
  /// a restore), so it cannot later overwrite newer data.
  Future<bool> clearIncomeExpenseBackup() {
    return SingletonSharedPreference.clearIncomeExpenseBackup();
  }

  Future<bool> setCounterCategoryList(List<CounterCategory> data) async {
    final store = _store;
    if (store != null) return store.saveCategories(data).then((_) => true);
    return SingletonSharedPreference.setCounterCategory(
      jsonEncode(data.map((e) => e.toMap()).toList()),
    );
  }

  List<CounterCategory> getCounterCategoryList() {
    final store = _store;
    if (store != null) return [...store.categories];
    return _legacyCounterCategoryList();
  }

  static List<CounterCategory> _legacyCounterCategoryList() {
    final rawData = SingletonSharedPreference.loadCounterCategory();
    if (rawData == null) return [];
    final decoded = jsonDecode(rawData) as List;
    return decoded
        .map((e) => CounterCategory.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  Future<bool> setCategoryBudgetList(List<CategoryBudget> data) async {
    final store = _store;
    if (store != null) return store.saveBudgets(data).then((_) => true);
    return SingletonSharedPreference.setCategoryBudgetList(
      jsonEncode(data.map((e) => e.toMap()).toList()),
    );
  }

  List<CategoryBudget> getCategoryBudgetList() {
    final store = _store;
    if (store != null) return [...store.budgets];
    return _legacyCategoryBudgetList();
  }

  static List<CategoryBudget> _legacyCategoryBudgetList() {
    final rawData = SingletonSharedPreference.loadCategoryBudgetList();
    if (rawData == null) return [];
    final decoded = jsonDecode(rawData) as List;
    return decoded
        .map((e) => CategoryBudget.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> setEntryDeletions(List<EntryDeletion> data) async {
    final store = _store;
    if (store != null) return store.saveDeletions(data);
    _legacyDeletions = [...data];
  }

  List<EntryDeletion> getEntryDeletions() {
    final store = _store;
    if (store != null) return [...store.deletions];
    return [..._legacyDeletions];
  }

  Future<void> setRecurringEntries(List<RecurringEntry> data) async {
    final store = _store;
    if (store != null) return store.saveRecurring(data);
    _legacyRecurring = [...data];
  }

  List<RecurringEntry> getRecurringEntries() =>
      [...?_store?.recurring, if (_store == null) ..._legacyRecurring];

  Future<bool> setDateFilter(DateFilter dateFilter) async {
    return SingletonSharedPreference.setDateFilter(dateFilter.name);
  }

  DateFilter getDateFilter() {
    return DateFilter.fromString(SingletonSharedPreference.loadDateFilter());
  }

  /// The days [DateFilter.custom] last covered, remembered with the filter.
  Future<bool> setCustomDateRange(DateTimeRange range) {
    return SingletonSharedPreference.setCustomDateRange(
      jsonEncode(dateRangeToJson(range)),
    );
  }

  DateTimeRange? getCustomDateRange() {
    final raw = SingletonSharedPreference.loadCustomDateRange();
    if (raw == null) return null;
    try {
      return dateRangeFromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  Future<bool> setSavedFilters(List<SavedFilter> filters) {
    return SingletonSharedPreference.setSavedFilters(
      jsonEncode([for (final f in filters) f.toJson()]),
    );
  }

  /// The user's saved filters; an unreadable entry is dropped, not fatal.
  List<SavedFilter> getSavedFilters() {
    final raw = SingletonSharedPreference.loadSavedFilters();
    if (raw == null) return const [];
    try {
      return [
        for (final item in jsonDecode(raw) as List<dynamic>)
          if (_tryParseSavedFilter(item) case final SavedFilter filter) filter,
      ];
    } on Object catch (error) {
      log('Unreadable saved filters: $error');
      return const [];
    }
  }

  static SavedFilter? _tryParseSavedFilter(Object? json) {
    try {
      return SavedFilter.fromJson(json! as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }
}
