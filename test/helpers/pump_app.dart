import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

extension PumpApp on WidgetTester {
  /// Pumps [widget] as the home of a [MaterialApp] configured with the app's
  /// localization delegates.
  ///
  /// With [app] (from `createTestApp`), its blocs and cubits are provided
  /// above the [MaterialApp], as in the real app, so pushed routes and
  /// dialogs see them too. Without it, only a [CurrencyCubit] is provided:
  /// any widget showing an amount reads it.
  Future<void> pumpApp(Widget widget, {AppDependencies? app}) {
    final materialApp = MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: widget,
    );
    return pumpWidget(
      app != null
          ? app.provide(child: materialApp)
          : BlocProvider(create: (_) => CurrencyCubit(), child: materialApp),
    );
  }
}
