import 'dart:async';
import 'dart:ui';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/widget_service.dart';
import 'package:wallet/l10n/arb/app_localizations.dart';

class LocalizationCubit extends Cubit<Locale> {
  factory LocalizationCubit() => instance;
  LocalizationCubit._internal()
      : super(
          Locale(
            resolveLanguageCode(
              saved: SingletonSharedPreference.loadLangCode(),
              device: PlatformDispatcher.instance.locale.languageCode,
            ),
          ),
        );
  static final LocalizationCubit instance = LocalizationCubit._internal();

  /// Used when neither the saved choice nor the device language is one the
  /// app ships.
  static const String fallbackLanguageCode = 'en';

  /// Picks the app language: the user's saved choice, else the device
  /// language, else [fallbackLanguageCode] — but only ever a language in
  /// [AppLocalizations.supportedLocales].
  ///
  /// The app overrides the locale below MaterialApp, which bypasses its usual
  /// locale resolution, so an unsupported code (a phone set to German, or
  /// onboarding skipped on such a phone) would reach `AppLocalizations.of`
  /// and `lookupAppLocalizations` unresolved and throw.
  @visibleForTesting
  static String resolveLanguageCode({
    required String? saved,
    required String device,
  }) {
    final supported =
        AppLocalizations.supportedLocales.map((l) => l.languageCode).toSet();
    if (saved != null && supported.contains(saved)) return saved;
    if (supported.contains(device)) return device;
    return fallbackLanguageCode;
  }

  Future<void> changeLocale(String selectedLanguage) async {
    if (selectedLanguage != state.languageCode) {
      await SingletonSharedPreference.setLangCode(selectedLanguage);
      emit(Locale(selectedLanguage));
      // Refresh the home-screen widget so its button labels follow the newly
      // selected language.
      unawaited(WidgetService.sync());
    }
  }
}
