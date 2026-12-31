import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:wallet/core/database/update_snapshot.dart';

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

  /// Whole cents (schema v2; v1 stored decimal units in a REAL `amount`).
  IntColumn get amountCents => integer()();
  TextColumn get description => text().nullable()();
  TextColumn get categoryUuid => text().nullable()();
  TextColumn get createdAt => text()();

  /// The user-picked transaction time (`IncomeExpense.occurredAt`).
  TextColumn get updatedAt => text()();
  TextColumn get editedAt => text().nullable()();

  /// File name of the receipt photo (schema v5).
  TextColumn get receiptImage => text().nullable()();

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

  /// The parent of a subcategory (schema v4).
  TextColumn get parentUuid => text().nullable()();

  /// Schema v4.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  /// List order, which the user sets by dragging.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get categoryUuid => text()();

  /// Whole cents (schema v2; v1 stored decimal units in `limit_amount`).
  IntColumn get limitCents => integer()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {categoryUuid};
}

/// Delete markers: entries that were deleted, and when (schema v3). See
/// `EntryDeletion`.
@DataClassName('DeletionRow')
class DeletedEntries extends Table {
  TextColumn get uuid => text()();
  TextColumn get deletedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};
}

/// The rules for repeating transactions (schema v6). See `RecurringEntry`.
@DataClassName('RecurringRow')
class RecurringEntries extends Table {
  TextColumn get uuid => text()();
  IntColumn get amountCents => integer()();
  TextColumn get description => text().nullable()();
  TextColumn get categoryUuid => text().nullable()();
  TextColumn get repeats => text()();
  TextColumn get anchorAt => text()();
  TextColumn get nextAt => text()();
  BoolColumn get paused => boolean()();
  BoolColumn get deleted => boolean()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};
}

@DriftDatabase(
  tables: [Entries, Categories, Budgets, DeletedEntries, RecurringEntries],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'wallet'));

  @override
  int get schemaVersion => 6;

  // Each schema version has its own step, run in order, so a phone on any
  // older one reaches this one. Everything happens in one transaction with
  // the version number: an upgrade that fails, or is killed halfway, leaves
  // the database as it was, and the next launch tries again. Drift alone sets
  // the version afterwards, and a repeated step would then fail for good.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => transaction(() async {
          await m.createAll();
          // Date filters, charts and budgets key off the picked time and the
          // category, so index both for when they move into SQL queries.
          await customStatement(
            'CREATE INDEX entries_updated_at ON entries (updated_at)',
          );
          await customStatement(
            'CREATE INDEX entries_category_uuid ON entries (category_uuid)',
          );
          await _setVersion(schemaVersion);
        }),
        onUpgrade: (m, from, to) async {
          // An older app over a newer one. Going on would mark the database
          // as old, and the next update would repeat steps already taken.
          if (from > to) {
            throw StateError('Database version $from is newer than $to');
          }
          await takeUpdateSnapshot(this);
          await transaction(() async {
            if (from < 2) {
              // Money moved from REAL decimal units to INTEGER cents. The
              // tables are rebuilt (indexes included), each amount converted.
              await m.alterTable(
                TableMigration(
                  entries,
                  columnTransformer: {
                    entries.amountCents: const CustomExpression<int>(
                      'CAST(ROUND(amount * 100) AS INTEGER)',
                    ),
                  },
                  newColumns: [entries.amountCents, entries.receiptImage],
                ),
              );
              await m.alterTable(
                TableMigration(
                  budgets,
                  columnTransformer: {
                    budgets.limitCents: const CustomExpression<int>(
                      'CAST(ROUND(limit_amount * 100) AS INTEGER)',
                    ),
                  },
                  newColumns: [budgets.limitCents],
                ),
              );
            }
            if (from < 3) await m.createTable(deletedEntries);
            if (from < 4) {
              await m.addColumn(categories, categories.parentUuid);
              await m.addColumn(categories, categories.archived);
            }
            // From v1 the rebuild above already created it.
            if (from >= 2 && from < 5) {
              await m.addColumn(entries, entries.receiptImage);
            }
            if (from < 6) await m.createTable(recurringEntries);
            await _setVersion(to);
          });
        },
      );

  Future<void> _setVersion(int version) =>
      customStatement('PRAGMA user_version = $version');
}
