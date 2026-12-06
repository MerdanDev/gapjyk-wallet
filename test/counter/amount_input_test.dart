import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/domain/amount_input.dart';

void main() {
  group('splitAmount', () {
    test('always yields two fractional digits', () {
      expect(splitAmount(1250), ('12', '50'));
      expect(splitAmount(1205), ('12', '05'));
      expect(splitAmount(1200), ('12', '00'));
      expect(splitAmount(10), ('0', '10'));
    });

    test('drops the sign of an expense', () {
      expect(splitAmount(-1250), ('12', '50'));
    });
  });

  group('parseAmount', () {
    test('reads a single fractional digit as tenths', () {
      expect(parseAmount('12', '5'), 1250);
    });

    test('reads two fractional digits as cents', () {
      expect(parseAmount('12', '05'), 1205);
      expect(parseAmount('12', '50'), 1250);
    });

    test('accepts either field on its own', () {
      expect(parseAmount('12', ''), 1200);
      expect(parseAmount('', '5'), 50);
    });

    test('returns null for empty or unparseable input', () {
      expect(parseAmount('', ''), isNull);
      expect(parseAmount('  ', ''), isNull);
      expect(parseAmount('99999999999999999999999', ''), isNull);
    });

    test('ignores fractional digits beyond the second', () {
      expect(parseAmount('1', '239'), 123);
    });
  });

  test('every cent value survives an edit round-trip unchanged', () {
    // Regression: opening a saved 12.50 for edit showed "5" in the cents field,
    // which then saved back as 12.05.
    for (var whole = 0; whole <= 3; whole++) {
      for (var cents = 0; cents < 100; cents++) {
        final original = whole * 100 + cents;
        final (w, f) = splitAmount(original);
        expect(parseAmount(w, f), original, reason: 'amount $original');
      }
    }
  });
}
