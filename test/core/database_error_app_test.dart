import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/database_error_app.dart';
import 'package:wallet/core/key_data.dart';

import '../helpers/helpers.dart';

void main() {
  for (final language in ['en', 'ru', 'tk']) {
    group(language, () {
      setUp(() => initTestPreferences({KeyData.languageCode: language}));

      testWidgets('offers to try again, as often as needed', (tester) async {
        var tries = 0;
        await tester.pumpWidget(DatabaseErrorApp(onRetry: () async => tries++));
        await tester.pumpAndSettle();
        final button = find.text(
          {
            'en': 'Try again',
            'ru': 'Повторить',
            'tk': 'Gaýtadan synanyş',
          }[language]!,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tries, 2);
      });
    });
  }
}
