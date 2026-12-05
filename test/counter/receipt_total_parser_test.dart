import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:wallet/counter/infrastructure/receipt_scanner_service.dart';

void main() {
  group('parseTotalFromLines', () {
    test('picks the number on a TOTAL keyword line', () {
      final lines = [
        'Coffee 3.50',
        'Cake 4.00',
        'TOTAL 45.90',
      ];
      expect(parseTotalFromLines(lines), 45.90);
    });

    test('handles Cyrillic ИТОГО with spaced thousands and comma decimal', () {
      final lines = [
        'Товар 1 200,00',
        'ИТОГО 1 234,56',
      ];
      expect(parseTotalFromLines(lines), 1234.56);
    });

    test('handles Turkmen Jemi keyword', () {
      final lines = [
        'Çorba 12.00',
        'Jemi: 89.00',
      ];
      expect(parseTotalFromLines(lines), 89.00);
    });

    test('parses US convention 1,234.56', () {
      final lines = ['Total 1,234.56'];
      expect(parseTotalFromLines(lines), 1234.56);
    });

    test('parses EU convention 1.234,56', () {
      final lines = ['Total 1.234,56'];
      expect(parseTotalFromLines(lines), 1234.56);
    });

    test('falls back to the largest number when no keyword present', () {
      final lines = [
        'Item A 5.00',
        'Item B 12.50',
        'Item C 7.25',
      ];
      expect(parseTotalFromLines(lines), 12.50);
    });

    test('prefers the keyword line even if a larger number exists elsewhere',
        () {
      final lines = [
        'Subtotal 100.00',
        'Discount 90.00',
        'Total 10.00',
      ];
      expect(parseTotalFromLines(lines), 10.00);
    });

    test('takes the rightmost number on a keyword line', () {
      final lines = ['Total items 3 sum 42.00'];
      expect(parseTotalFromLines(lines), 42.00);
    });

    test('returns null when nothing parses', () {
      final lines = ['Thank you for your visit!', 'Come again'];
      expect(parseTotalFromLines(lines), isNull);
    });

    test('treats a lone comma without 2 decimals as thousands separator', () {
      final lines = ['Total 1,234'];
      expect(parseTotalFromLines(lines), 1234);
    });

    // Regression cases: each of these used to return the wrong figure.
    test('skips a VAT line below the total ("Сумма НДС" contains "сумма")', () {
      final lines = ['ИТОГО 120,00', 'Сумма НДС 15% 15,65'];
      expect(parseTotalFromLines(lines), 120.00);
    });

    test('skips a subtotal line below the total', () {
      final lines = ['TOTAL 55.00', 'SUBTOTAL 50.00'];
      expect(parseTotalFromLines(lines), 55.00);
    });

    test('fallback ignores receipt numbers and phone numbers', () {
      final lines = [
        'Чек № 123456789',
        'Тел 993 12 345678',
        'Хлеб 3,50',
        'Молоко 12,40',
      ];
      expect(parseTotalFromLines(lines), 12.40);
    });

    test('fallback ignores dates and times', () {
      final lines = ['16.05.2026 14:06', 'Хлеб 3,50'];
      expect(parseTotalFromLines(lines), 3.50);
    });

    test('fallback does not join a quantity and a price', () {
      // "2 500" used to read as 2500.
      final lines = ['Rice 2 500.00', 'Tea 30.00'];
      expect(parseTotalFromLines(lines), 500.00);
    });

    test('fallback returns null when no amount has cents', () {
      final lines = ['Касса 3', 'Чек 1234'];
      expect(parseTotalFromLines(lines), isNull);
    });
  });

  group('prepareForOcr', () {
    test('caps the longest side, keeping the aspect ratio', () {
      final wide = prepareForOcr(img.Image(width: 4000, height: 1000));
      expect((wide.width, wide.height), (2000, 500));

      final tall = prepareForOcr(img.Image(width: 1000, height: 3000));
      expect(tall.height, 2000);
      expect(tall.width, closeTo(667, 1));
    });

    test('leaves a small image at its size', () {
      final small = prepareForOcr(img.Image(width: 800, height: 600));
      expect((small.width, small.height), (800, 600));
    });

    test('applies the EXIF rotation', () {
      // Orientation 6: stored sideways, displayed rotated 90° clockwise.
      final sideways = img.Image(width: 100, height: 50)
        ..exif.imageIfd.orientation = 6;
      final upright = prepareForOcr(sideways);
      expect((upright.width, upright.height), (50, 100));
    });
  });
}
