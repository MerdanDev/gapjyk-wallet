import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/l10n/application/localization_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

void main() {
  String resolve({required String device, String? saved}) =>
      LocalizationCubit.resolveLanguageCode(saved: saved, device: device);

  group('LocalizationCubit.resolveLanguageCode', () {
    test('prefers the saved choice', () {
      expect(resolve(saved: 'tk', device: 'ru'), equals('tk'));
    });

    test('uses a supported device language when nothing is saved', () {
      expect(resolve(device: 'ru'), equals('ru'));
    });

    test('falls back for an unsupported device language', () {
      // Regression: a phone set to e.g. German produced Locale('de'), which
      // AppLocalizations can't load, so the UI and budget alerts threw.
      expect(resolve(device: 'de'), equals('en'));
    });

    test('ignores an unsupported saved value', () {
      expect(resolve(saved: 'xx', device: 'de'), equals('en'));
      expect(resolve(saved: 'xx', device: 'tk'), equals('tk'));
    });

    test('handles a non-language device code such as the POSIX "C"', () {
      expect(resolve(device: 'C'), equals('en'));
      expect(resolve(device: ''), equals('en'));
    });

    test('always yields a language AppLocalizations can load', () {
      for (final device in ['de', 'tr', 'uz', 'C', 'en', 'ru', 'tk']) {
        final code = resolve(device: device);
        expect(
          () => lookupAppLocalizations(Locale(code)),
          returnsNormally,
          reason: 'device "$device" -> "$code"',
        );
      }
    });
  });
}
