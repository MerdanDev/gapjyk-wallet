import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/counter/domain/scan_save.dart';

class SingletonSharedPreference {
  factory SingletonSharedPreference() {
    return instance;
  }
  SingletonSharedPreference._internal(this._pref);

  static void init(SharedPreferences pref) {
    instance = SingletonSharedPreference._internal(pref);
  }

  static late SingletonSharedPreference instance;

  final SharedPreferences _pref;

  static String? loadLangCode() {
    return instance._pref.getString(KeyData.languageCode);
  }

  static Future<bool> setLangCode(String code) {
    return instance._pref.setString(KeyData.languageCode, code);
  }

  static String? loadIncomeExpenseList() {
    return instance._pref.getString(KeyData.incomeExpenseList);
  }

  static Future<bool> setIncomeExpenseList(String data) {
    return instance._pref.setString(KeyData.incomeExpenseList, data);
  }

  static String? loadCounterCategory() {
    return instance._pref.getString(KeyData.counterCategoryList);
  }

  static Future<bool> setCounterCategory(String data) {
    return instance._pref.setString(KeyData.counterCategoryList, data);
  }

  static String? loadCategoryBudgetList() {
    return instance._pref.getString(KeyData.categoryBudgetList);
  }

  static Future<bool> setCategoryBudgetList(String data) {
    return instance._pref.setString(KeyData.categoryBudgetList, data);
  }

  static String? loadNotificationList() {
    return instance._pref.getString(KeyData.notificationList);
  }

  static Future<bool> setNotificationList(String data) {
    return instance._pref.setString(KeyData.notificationList, data);
  }

  static bool loadDailyReminderOn() =>
      instance._pref.getBool(KeyData.dailyReminderOn) ?? false;

  static int? loadDailyReminderMinutes() =>
      instance._pref.getInt(KeyData.dailyReminderMinutes);

  static Future<void> setDailyReminder({
    required bool on,
    required int minutes,
  }) async {
    await instance._pref.setBool(KeyData.dailyReminderOn, on);
    await instance._pref.setInt(KeyData.dailyReminderMinutes, minutes);
  }

  static String? loadDateFilter() {
    return instance._pref.getString(KeyData.dateFilterState);
  }

  static Future<bool> setDateFilter(String data) {
    return instance._pref.setString(KeyData.dateFilterState, data);
  }

  static bool loadDefaultCategoriesSeeded() {
    return instance._pref.getBool(KeyData.defaultCategoriesSeeded) ?? false;
  }

  static Future<bool> setDefaultCategoriesSeeded({required bool value}) {
    return instance._pref.setBool(KeyData.defaultCategoriesSeeded, value);
  }

  static String? loadCurrencySymbol() {
    return instance._pref.getString(KeyData.currencySymbol);
  }

  static Future<bool> setCurrencySymbol(String symbol) {
    return instance._pref.setString(KeyData.currencySymbol, symbol);
  }

  static bool loadOnboardingCompleted() {
    return instance._pref.getBool(KeyData.onboardingCompleted) ?? false;
  }

  static Future<bool> setOnboardingCompleted({required bool value}) {
    return instance._pref.setBool(KeyData.onboardingCompleted, value);
  }

  static bool loadAutoBackupEnabled() {
    return instance._pref.getBool(KeyData.autoBackupEnabled) ?? false;
  }

  static Future<bool> setAutoBackupEnabled({required bool value}) {
    return instance._pref.setBool(KeyData.autoBackupEnabled, value);
  }

  static bool loadAppLock() => instance._pref.getBool(KeyData.appLock) ?? false;

  static Future<bool> setAppLock({required bool value}) =>
      instance._pref.setBool(KeyData.appLock, value);

  static bool loadHideAmounts() =>
      instance._pref.getBool(KeyData.hideAmounts) ?? false;

  static Future<bool> setHideAmounts({required bool value}) =>
      instance._pref.setBool(KeyData.hideAmounts, value);

  static DateTime? loadLastAutoBackupAt() {
    final raw = instance._pref.getString(KeyData.lastAutoBackupAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<bool> setLastAutoBackupAt(DateTime value) {
    return instance._pref
        .setString(KeyData.lastAutoBackupAt, value.toIso8601String());
  }

  static String? loadIncomeExpenseBackup() {
    return instance._pref.getString(KeyData.incomeExpenseBackup);
  }

  static Future<bool> setIncomeExpenseBackup(String data) {
    return instance._pref.setString(KeyData.incomeExpenseBackup, data);
  }

  static Future<bool> clearIncomeExpenseBackup() {
    return instance._pref.remove(KeyData.incomeExpenseBackup);
  }

  static bool loadTitleCategoryMigrationDone() {
    return instance._pref.getBool(KeyData.titleCategoryMigrationDone) ?? false;
  }

  static Future<bool> setTitleCategoryMigrationDone({required bool value}) {
    return instance._pref.setBool(KeyData.titleCategoryMigrationDone, value);
  }

  static String? loadWeekStart() {
    return instance._pref.getString(KeyData.weekStart);
  }

  static Future<bool> setWeekStart(String value) {
    return instance._pref.setString(KeyData.weekStart, value);
  }

  /// What a scan saves. Before there was a choice, a switch put the text into
  /// the description; whoever had it on keeps that.
  static ScanSave loadScanSave() {
    final stored = ScanSave.fromName(
      instance._pref.getString(KeyData.scanSave),
    );
    if (stored != null) return stored;
    return instance._pref.getBool(KeyData.scanTextToDescription) ?? false
        ? ScanSave.text
        : ScanSave.amount;
  }

  static Future<bool> setScanSave(ScanSave value) {
    return instance._pref.setString(KeyData.scanSave, value.name);
  }

  static bool loadSqliteMigrationDone() {
    return instance._pref.getBool(KeyData.sqliteMigrationDone) ?? false;
  }

  static Future<bool> setSqliteMigrationDone({required bool value}) {
    return instance._pref.setBool(KeyData.sqliteMigrationDone, value);
  }

  static String? loadThemeMode() {
    return instance._pref.getString(KeyData.themeMode);
  }

  static Future<bool> setThemeMode(String value) {
    return instance._pref.setString(KeyData.themeMode, value);
  }

  static String? loadWidgetPeriod() {
    return instance._pref.getString(KeyData.widgetPeriod);
  }

  static Future<bool> setWidgetPeriod(String value) {
    return instance._pref.setString(KeyData.widgetPeriod, value);
  }

  static String? loadCategoryChart() {
    return instance._pref.getString(KeyData.categoryChart);
  }

  static Future<bool> setCategoryChart(String value) {
    return instance._pref.setString(KeyData.categoryChart, value);
  }

  static String? loadCustomDateRange() {
    return instance._pref.getString(KeyData.customDateRange);
  }

  static Future<bool> setCustomDateRange(String data) {
    return instance._pref.setString(KeyData.customDateRange, data);
  }

  static String? loadSavedFilters() {
    return instance._pref.getString(KeyData.savedFilters);
  }

  static Future<bool> setSavedFilters(String data) {
    return instance._pref.setString(KeyData.savedFilters, data);
  }

  static bool loadDriveSyncEnabled() {
    return instance._pref.getBool(KeyData.driveSyncEnabled) ?? false;
  }

  static Future<bool> setDriveSyncEnabled({required bool value}) {
    return instance._pref.setBool(KeyData.driveSyncEnabled, value);
  }

  static String? loadDriveAccount() {
    return instance._pref.getString(KeyData.driveAccount);
  }

  static Future<bool> setDriveAccount(String email) {
    return instance._pref.setString(KeyData.driveAccount, email);
  }

  static Future<bool> clearDriveAccount() {
    return instance._pref.remove(KeyData.driveAccount);
  }

  static DateTime? loadLastDriveUploadAt() {
    final raw = instance._pref.getString(KeyData.lastDriveUploadAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<bool> setLastDriveUploadAt(DateTime value) {
    return instance._pref
        .setString(KeyData.lastDriveUploadAt, value.toIso8601String());
  }
}
