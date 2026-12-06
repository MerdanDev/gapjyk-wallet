import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

// Dates are ISO-8601 text written with DateTime.toIso8601String and read with
// DateTime.parse — exactly what the JSON store did — so a local time with
// microseconds round-trips unchanged and data migrated from SharedPreferences
// compares equal to what was there before.

/// Transactions. A row holds only its category's uuid; the full category is
/// joined in from [Categories] on load.
@DataClassName('EntryRow')
class Entries extends Table {
  TextColumn get uuid => text()();
  RealColumn get amount => real()();
  TextColumn get description => text().nullable()();
  TextColumn get categoryUuid => text().nullable()();
  TextColumn get createdAt => text()();

  /// The user-picked transaction time (`IncomeExpense.occurredAt`).
  TextColumn get updatedAt => text()();
  TextColumn get editedAt => text().nullable()();

  /// Order in the app's list, which breaks ties between equal times.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get nameKey => text().nullable()();
  TextColumn get type => text()();
  IntColumn get colorCode => integer().nullable()();
  IntColumn get iconCode => integer().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get categoryUuid => text()();
  RealColumn get limit => real().named('limit_amount')();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {categoryUuid};
}

@DriftDatabase(tables: [Entries, Categories, Budgets])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'wallet'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          // Date filters, charts and budgets key off the picked time and the
          // category, so index both for when they move into SQL queries.
          await customStatement(
            'CREATE INDEX entries_updated_at ON entries (updated_at)',
          );
          await customStatement(
            'CREATE INDEX entries_category_uuid ON entries (category_uuid)',
          );
        },
      );
}
