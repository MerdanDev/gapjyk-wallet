import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:wallet/core/shared_preference.dart';

/// The light/dark choice from Settings. [ThemeMode.system] (the default)
/// follows the phone's setting.
class ThemeModeCubit extends Cubit<ThemeMode> {
  ThemeModeCubit() : super(_parse(SingletonSharedPreference.loadThemeMode()));

  static ThemeMode _parse(String? name) => ThemeMode.values.firstWhere(
        (m) => m.name == name,
        orElse: () => ThemeMode.system,
      );

  Future<void> change(ThemeMode value) async {
    if (value == state) return;
    await SingletonSharedPreference.setThemeMode(value.name);
    emit(value);
  }
}
