import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/widget_service.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/sqlite_store.dart';

/// Persistence for transactions, categories and budgets.
///
/// Backed by SQLite once [init] has run: the first launch after the upgrade
/// copies the SharedPreferences JSON lists into the database (leaving the
/// JSON in place, untouched, as a recovery copy) and from then on the
/// database is the source of truth. Without [init], or if SQLite cannot open
/// before that copy was ever made, everything reads and writes the JSON
/// store as before.
class CounterRepository {
  static SqliteStore? _store;

  /// Whether SQLite is the active store.
  static bool get usesSqlite => _store != null;

  /// Opens the database (or [database], e.g. an in-memory one in tests),
  /// migrating the SharedPreferences data into it on first run, and loads
  /// it. Call once SharedPreferences is ready and before any bloc or cubit
  /// reads its initial state.
  static Future<void> init({AppDatabase? database}) async {
    await close();
    final migrated = SingletonSharedPreference.loadSqliteMigrationDone();
    AppDatabase? db;
    try {
      db = database ?? AppDatabase();
      _store = await SqliteStore.open(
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
    } on Object catch (error, stack) {
      _store = null;
      await db?.close().catchError((Object _) {});
      // Before the first copy, the JSON store is still current: keep using
      // it. After, it is stale, and silently falling back would show old
      // data and lose this session's edits on the next launch.
      if (migrated) rethrow;
      log(
        'SQLite unavailable, staying on SharedPreferences: $error',
        stackTrace: stack,
      );
    }
  }

  /// Forgets the open database without waiting for its queued writes. Tests
  /// only: a write queued inside a widget test's fake-async zone never
  /// completes once that test ends, so [close] would wait forever.
  @visibleForTesting
  static void detachForTest() => _store = null;

  /// Waits for queued writes, then closes the database.
  static Future<void> close() async {
    final store = _store;
    _store = null;
    await store?.close();
  }

  static Future<bool> setIncomeExpenseList(List<IncomeExpense> data) async {
    final store = _store;
    final result = store != null
        ? await store.saveEntries(data).then((_) => true)
        : await SingletonSharedPreference.setIncomeExpenseList(
            jsonEncode(data.map((e) => e.toMap()).toList()),
          );
    // Keep the home-screen widget in step with every add/edit/delete. Fire and
    // forget — widget refresh must never delay or fail the data write.
    unawaited(WidgetService.sync());
    return result;
  }

  static List<IncomeExpense> getIncomeExpenseList() {
    final store = _store;
    if (store != null) return [...store.entries];
    return _legacyIncomeExpenseList();
  }

  static List<IncomeExpense> _legacyIncomeExpenseList() {
    final rawData = SingletonSharedPreference.loadIncomeExpenseList();
    if (rawData == null) {
      return [];
    } else {
      final decoded = jsonDecode(rawData) as List;

      return decoded
          .map((e) => IncomeExpense.fromMap(e as Map<String, dynamic>))
          .toList();
    }
  }

  /// Whether a pre-migration snapshot of the income/expense data exists.
  static bool hasIncomeExpenseBackup() {
    final raw = SingletonSharedPreference.loadIncomeExpenseBackup();
    return raw != null && raw.isNotEmpty;
  }

  /// Decodes the one-time snapshot taken before the title→category migration,
  /// or null if none was stored.
  static List<IncomeExpense>? getIncomeExpenseBackup() {
    final raw = SingletonSharedPreference.loadIncomeExpenseBackup();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(raw) as List;
    return decoded
        .map((e) => IncomeExpense.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  /// The categories the pre-migration snapshot's entries embedded.
  static List<CounterCategory> getIncomeExpenseBackupCategories() =>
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
  static Future<bool> clearIncomeExpenseBackup() {
    return SingletonSharedPreference.clearIncomeExpenseBackup();
  }

  static Future<bool> setCounterCategoryList(List<CounterCategory> data) async {
    final store = _store;
    if (store != null) return store.saveCategories(data).then((_) => true);
    return SingletonSharedPreference.setCounterCategory(
      jsonEncode(data.map((e) => e.toMap()).toList()),
    );
  }

  static List<CounterCategory> getCounterCategoryList() {
    final store = _store;
    if (store != null) return [...store.categories];
    return _legacyCounterCategoryList();
  }

  static List<CounterCategory> _legacyCounterCategoryList() {
    final rawData = SingletonSharedPreference.loadCounterCategory();
    if (rawData == null) {
      return [];
    } else {
      final decoded = jsonDecode(rawData) as List;

      return decoded
          .map((e) => CounterCategory.fromMap(e as Map<String, dynamic>))
          .toList();
    }
  }

  static Future<bool> setCategoryBudgetList(List<CategoryBudget> data) async {
    final store = _store;
    if (store != null) return store.saveBudgets(data).then((_) => true);
    return SingletonSharedPreference.setCategoryBudgetList(
      jsonEncode(data.map((e) => e.toMap()).toList()),
    );
  }

  static List<CategoryBudget> getCategoryBudgetList() {
    final store = _store;
    if (store != null) return [...store.budgets];
    return _legacyCategoryBudgetList();
  }

  static List<CategoryBudget> _legacyCategoryBudgetList() {
    final rawData = SingletonSharedPreference.loadCategoryBudgetList();
    if (rawData == null) {
      return [];
    } else {
      final decoded = jsonDecode(rawData) as List;

      return decoded
          .map((e) => CategoryBudget.fromMap(e as Map<String, dynamic>))
          .toList();
    }
  }

  static Future<bool> setDateFilter(DateFilter dateFilter) async {
    return SingletonSharedPreference.setDateFilter(dateFilter.name);
  }

  static DateFilter getDateFilter() {
    return DateFilter.fromString(SingletonSharedPreference.loadDateFilter());
  }
}
