# Crash reporting (Firebase Crashlytics)

Load this when touching `crash_reporter.dart`, error handling, or the Firebase Gradle plugins.

## What is sent
`CrashReporter` (`lib/core/crash_reporter.dart`) sends an error's **type and code**
(`describeError`), its stack trace and a fixed step name. **Never its message**: a failed
SQLite write quotes the row's amount and description, a Drive error the server's reply, a file
error the path. So never call `FirebaseCrashlytics` directly, and never build `step` from data.
`crash_reporter_test.dart` makes a real save fail and checks nothing of the entry is in the report.

Crashlytics adds, itself: device model, OS and app version, an installation id, and (as Analytics
is on) recent `screen_view` events. A crash in native Java/Swift code is caught by its SDK, so that
exception's own message is sent as it is. The privacy policy (`index.html` at the repo root, which
the Play listing links to as merdandev.github.io/gapjyk-wallet) describes all this, with Analytics,
messaging and Drive: change it, and the Play data-safety form, whenever what is sent changes.

## What is reported
- Fatal: Flutter framework errors and everything uncaught (`bootstrap.dart`), including a
  migrated database that won't open. Bloc event errors arrive here too: don't also report them
  from `AppBlocObserver`.
- Not fatal: failed startup steps (`_guard`, except timeouts), SQLite writes, the move to SQLite,
  backups, Drive, restores, reading the backup password.
- Not reported: Drive offline or signed out, FCM `getToken` failing offline.
- Debug builds report nothing. Development builds report to their own Firebase Android app
  (`dev.merdan.wallet.dev`), apart from production.

## Building
- The Crashlytics Gradle plugin 3.x needs google-services 4.4.1 or later. Without the plugin the
  Android app crashes at start.
- An Android release build uploads R8's mapping file to Firebase, so it needs the network; add
  `-x uploadCrashlyticsMappingFileProductionRelease` to a direct Gradle build to skip it.
- iOS: no dSYM upload step yet, so native iOS crashes show without symbols. Dart ones are readable.
