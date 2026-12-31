class KeyData {
  static const String languageCode = 'languageCode';
  static const String counterCode = 'counterCode';
  static const String categoryCode = 'categoryCode';
  static const String defaultDateFilter = 'defaultDateFilter';
  static const String incomeExpenseList = 'incomeExpenseList';
  static const String counterCategoryList = 'counterCategoryList';
  static const String categoryBudgetList = 'categoryBudgetList';
  static const String notificationList = 'notificationList';

  /// The daily reminder, and its time in minutes after midnight.
  static const String dailyReminderOn = 'dailyReminderOn';
  static const String dailyReminderMinutes = 'dailyReminderMinutes';
  static const String dateFilterState = 'dateFilterState';
  static const String defaultCategoriesSeeded = 'defaultCategoriesSeeded';
  static const String currencySymbol = 'currencySymbol';
  static const String onboardingCompleted = 'onboardingCompleted';

  /// One-time snapshot of the raw income/expense JSON taken before the
  /// title→category migration first rewrites the store, as a recovery net.
  static const String incomeExpenseBackup = 'incomeExpenseBackup';

  /// Set once the title→category migration has run and persisted a clean store.
  static const String titleCategoryMigrationDone = 'titleCategoryMigrationDone';

  /// Whether automatic backups (on app open/close) are enabled.
  static const String autoBackupEnabled = 'autoBackupEnabled';

  /// ISO-8601 timestamp of the last successful automatic backup, for display.
  static const String lastAutoBackupAt = 'lastAutoBackupAt';
  static const String weekStart = 'weekStart';

  /// The on/off switch [scanSave] replaced; only read, to carry it over.
  static const String scanTextToDescription = 'scanTextToDescription';

  /// What scanning a receipt saves: a `ScanSave` name.
  static const String scanSave = 'scanSave';
  static const String themeMode = 'themeMode';

  /// Whether the app asks for the phone's screen lock.
  static const String appLock = 'appLock';

  /// Whether amounts are shown as dots.
  static const String hideAmounts = 'hideAmounts';

  /// The home-screen widget's period: a `DateFilter` name.
  static const String widgetPeriod = 'widgetPeriod';

  /// How a month's categories are drawn: a `CategoryChart` name.
  static const String categoryChart = 'categoryChart';

  /// `{start, end}` days of the custom date filter, as JSON.
  static const String customDateRange = 'customDateRange';

  /// The user's saved list filters, as a JSON list (view presets, not data).
  static const String savedFilters = 'savedFilters';

  /// Whether backups are also uploaded to the user's Google Drive.
  static const String driveSyncEnabled = 'driveSyncEnabled';

  /// The Google account those uploads go to, for display.
  static const String driveAccount = 'driveAccount';

  /// ISO-8601 time of the last successful Drive upload, for display.
  static const String lastDriveUploadAt = 'lastDriveUploadAt';

  /// Set once the JSON lists above have been copied into SQLite; from then on
  /// the database is the source of truth and those keys are a frozen copy.
  static const String sqliteMigrationDone = 'sqliteMigrationDone';
}
