import 'dart:ui';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/database/app_database.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/application/budget_alerts.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// Initializes [SingletonSharedPreference] with an in-memory
/// [SharedPreferences] instance, seeded with [values].
///
/// The blocs, cubits and the repository read settings from it when they are
/// built, so this runs first. [createTestApp] calls it; call it directly only
/// for code that needs the preferences and nothing else.
Future<void> initTestPreferences([
  Map<String, Object> values = const <String, Object>{},
]) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(values);
  // The backup password lives in secure storage: none, unless a test sets it.
  FlutterSecureStorage.setMockInitialValues({});
  // getInstance() caches the instance it built the first time, along with its
  // in-memory copy of the store. Without this, a second call in the same
  // isolate hands back the previous test's data and setMockInitialValues above
  // is silently ignored.
  SharedPreferences.resetStatic();
  final pref = await SharedPreferences.getInstance();
  SingletonSharedPreference.init(pref);
}

/// A fresh set of the app's state for one test: preferences seeded with
/// [values], a repository on a new in-memory database (migrated from those
/// preferences exactly as an upgrading install would be), and new blocs and
/// cubits around it.
///
/// Nothing is shared between tests, so ordering doesn't matter (CI runs every
/// file in one isolate, in random order). Build it in `setUp`, not inside a
/// `testWidgets` body: it waits for [CounterBloc] to load, which a widget
/// test's fake clock would never let happen.
Future<AppDependencies> createTestApp([
  Map<String, Object> values = const <String, Object>{},
  BudgetNotifier? budgetNotifier,
  Locale Function()? deviceLocale,
]) async {
  await initTestPreferences(values);
  final repository = await CounterRepository.open(database: testDatabase());
  final app = AppDependencies(
    repository,
    budgetNotifier: budgetNotifier,
    deviceLocale: deviceLocale,
  );
  // Let InitEvent load the entries.
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return app;
}

/// An in-memory SQLite database for tests.
AppDatabase testDatabase() {
  // Each test opens its own; drift otherwise warns about multiple instances.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}
