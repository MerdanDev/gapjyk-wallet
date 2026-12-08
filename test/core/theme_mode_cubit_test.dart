import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/core/theme_mode_cubit.dart';

import '../helpers/helpers.dart';

void main() {
  test('follows the system until the user picks', () async {
    await initTestPreferences();
    final cubit = ThemeModeCubit();
    addTearDown(cubit.close);
    expect(cubit.state, ThemeMode.system);

    await cubit.change(ThemeMode.dark);
    expect(cubit.state, ThemeMode.dark);
    expect(SingletonSharedPreference.loadThemeMode(), 'dark');
  });

  test('restores the saved choice; an unknown value is the system', () async {
    await initTestPreferences({KeyData.themeMode: 'light'});
    final light = ThemeModeCubit();
    addTearDown(light.close);
    expect(light.state, ThemeMode.light);

    await initTestPreferences({KeyData.themeMode: 'sepia'});
    final unknown = ThemeModeCubit();
    addTearDown(unknown.close);
    expect(unknown.state, ThemeMode.system);
  });
}
