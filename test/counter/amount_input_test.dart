import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/counter/domain/amount_input.dart';

void main() {
  group('splitAmount', () {
    test('always yields two fractional digits', () {
      expect(splitAmount(12.5), ('12', '50'));
      expect(splitAmount(12.05), ('12', '05'));
      expect(splitAmount(12), ('12', '00'));
      expect(splitAmount(0.1), ('0', '10'));
    });

    test('drops the sign of an expense', () {
      expect(splitAmount(-12.5), ('12', '50'));
    });

    test('is not thrown off by floating-point drift', () {
      // 1.15 is stored as 1.1499999999999999…; toString-based splitting used
      // to leak those digits into the 2-digit field.
      expect(splitAmount(1 + 15 * 0.01), ('1', '15'));
      expect(splitAmount(1 + 57 * 0.01), ('1', '57'));
    });
  });

  group('parseAmount', () {
    test('reads a single fractional digit as tenths', () {
      expect(parseAmount('12', '5'), 12.5);
    });

    test('reads two fractional digits as cents', () {
      expect(parseAmount('12', '05'), 12.05);
      expect(parseAmount('12', '50'), 12.5);
    });

    test('accepts either field on its own', () {
      expect(parseAmount('12', ''), 12);
      expect(parseAmount('', '5'), 0.5);
    });

    test('returns null for empty or unparseable input', () {
      expect(parseAmount('', ''), isNull);
      expect(parseAmount('  ', ''), isNull);
      expect(parseAmount('99999999999999999999999', ''), isNull);
    });

    test('ignores fractional digits beyond the second', () {
      expect(parseAmount('1', '239'), 1.23);
    });
  });

  test('every cent value survives an edit round-trip unchanged', () {
    // Regression: opening a saved 12.50 for edit showed "5" in the cents field,
    // which then saved back as 12.05.
    for (var whole = 0; whole <= 3; whole++) {
      for (var cents = 0; cents < 100; cents++) {
        final original = (whole * 100 + cents) / 100;
        final (w, f) = splitAmount(original);
        expect(parseAmount(w, f), original, reason: 'amount $original');
      }
    }
  });
}
