import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:wallet/counter/domain/receipt_parser.dart';
import 'package:wallet/counter/infrastructure/receipt_image.dart';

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

    // Regression: four digits without a thousands separator were split, so
    // 1234,56 read as 4.56 and 12500.00 as 0.
    for (final (line, total) in [
      ('ИТОГО 1234,56', 1234.56),
      ('TOTAL 12500.00', 12500.0),
      ('ИТОГО 120. 00', 120.0),
      ('ИТОГО 1 234 567,89', 1234567.89),
      ('ИТОГО =30.00', 30.0),
    ]) {
      test('reads "$line"', () => expect(parseTotalFromLines([line]), total));
    }

    for (final label in [
      'ИТОГ',
      'К ОПЛАТЕ',
      'ИТ0ГО',
      'UTOTO',
      'фепи:',
      'фени:',
    ]) {
      test('"$label" names the total, above a larger cash amount', () {
        final lines = ['$label 120.00', 'Наличные 500.00', 'Сдача 380.00'];
        expect(parseTotalFromLines(lines), 120.00);
      });
    }

    test('takes an amount on the line below the keyword', () {
      final lines = ['ИТОГО', '120.00', 'Наличные 500.00'];
      expect(parseTotalFromLines(lines), 120.00);
    });

    test('fallback ignores what was paid', () {
      final lines = ['Хлеб 30,00', 'Tölegi: 41,00'];
      expect(parseTotalFromLines(lines), 30.00);
    });

    test('fallback tells the total from the cash paid by the change', () {
      // The labels were unreadable: total, paid, change.
      final lines = ['17,70', '35,50', '41,00', '0,00', '5,50'];
      expect(parseTotalFromLines(lines), 35.50);
    });

    test('fallback finds a total without its comma by the change', () {
      // A real receipt: "Jemi: 68,70", 80 paid, 11,30 back.
      const lines = [
        '3.2% LLP 0067 у   17,70   Е. 0   17,70',
        'YUMURTGA 1 30',
        '6872 40   1,70 0   51,00',
        'Jenks: 68 70',
        'Télept: 80,00',
        'NAGT DAL ев: 0,00',
        'OR télepi: 0,00',
        'Gaylargy: 11,30',
      ];
      expect(parseTotalFromLines(lines), 68.70);
      // Without the change to prove it, `68 70` could be anything.
      expect(parseTotalFromLines(lines.sublist(0, 5)), 80);
    });

    test('a lone row of three columns is not a table', () {
      expect(
        receiptToMarkdown('10-10-90   10-11-11   16-00-16'),
        '10-10-90 10-11-11 16-00-16',
      );
    });

    test('an ISO date is not an amount', () {
      expect(parseTotalFromLines(['Total 2026-12-28']), isNull);
    });
  });

  // What Tesseract returned for two real receipts, trimmed.
  group('real receipts', () {
    const market = '''
4 v                          |
№ чека: 0 001     Senesi:     29.12.2126 11:41:45
Haryt          M-ry     Bah.    Arzan.     Jemi
ALLORA SPIRAL        1       8,30     0      8,30
400GR 0520
MACCHOCOLATE         1        3,50      0       3,50
200K 2001
Jemi:                                      35,50
| dlepi:                                                              41,00
NAGL DAL tilegi:                       0,00
Size vene de parayyarys!''';
    const cafe = '''
10    "MELHEM KOZ DONER"
ОФИЦИАНТ     ~      Kassir 2
СЧЕТ №559 ОТ 2026-12-28 15:09
Наименование   Количество    Сумма
TOWUK СОВЕК 30       1 пор       30.00
4------=----- # (ЕЕ ММ} -------------
UTOTO                  =30.00
___-----==---=== ДОСТАВКА -------=-------''';

    test('totals', () {
      expect(parseTotalFromLines(market.split('\n')), 35.50);
      expect(parseTotalFromLines(cafe.split('\n')), 30.00);
    });

    test('items become a table, with wrapped names joined', () {
      final markdown = receiptToMarkdown(market);
      expect(
        markdown,
        contains('| Haryt | M-ry | Bah. | Arzan. | Jemi |\n'
            '| --- | --- | --- | --- | --- |\n'
            '| ALLORA SPIRAL 400GR 0520 | 1 | 8,30 | 0 | 8,30 |\n'
            '| MACCHOCOLATE 200K 2001 | 1 | 3,50 | 0 | 3,50 |\n'),
      );
      expect(markdown, contains('- **Jemi: 35,50**'));
      expect(markdown, isNot(contains('4 v')));
      expect(markdown, contains('- № чека: 0 001 Senesi: 29.12.2126'));
    });

    test('the cafe receipt', () {
      final markdown = receiptToMarkdown(cafe);
      expect(markdown, contains('- ОФИЦИАНТ: Kassir 2'));
      expect(markdown, contains('| TOWUK СОВЕК 30 | 1 пор | 30.00 |'));
      expect(markdown, contains('- **UTOTO: 30.00**'));
      expect(markdown, isNot(contains('---=')));
    });

    test('a preview shows no Markdown syntax', () {
      expect(
        markdownPreview('- **Jemi: 35,50**\n\n| a | b |\n| --- | --- |\n'
            '| c | 1 |'),
        'Jemi: 35,50\na · b\nc · 1',
      );
      expect(markdownPreview('lunch - 2 * 3'), 'lunch - 2 * 3');
    });
  });

  group('cleanReceiptPhoto', () {
    test('crops to the paper, blanks the table and straightens the text', () {
      // A white sheet with rows of dashes, turned 5 degrees, on brown wood.
      final sheet = img.Image(width: 500, height: 800, numChannels: 4)
        ..clear(img.ColorRgba8(235, 235, 240, 255));
      for (var y = 100; y < 700; y += 40) {
        for (var x = 60; x < 430; x += 20) {
          img.fillRect(
            sheet,
            x1: x,
            y1: y,
            x2: x + 12,
            y2: y + 8,
            color: img.ColorRgba8(20, 20, 20, 255),
          );
        }
      }
      final photo = img.Image(width: 1000, height: 1400)
        ..clear(img.ColorRgb8(170, 100, 50));
      img.compositeImage(
        photo,
        img.copyRotate(sheet, angle: 5),
        dstX: 200,
        dstY: 250,
      );

      final page = cleanReceiptPhoto(photo);

      expect(page.width, closeTo(1100, 1));
      expect(page.height / page.width, closeTo(800 / 500, 0.1));
      // Straightened: rows of ink alternate with rows holding none.
      final inked = [
        for (var y = 0; y < page.height; y++)
          [
            for (var x = 200; x < 800; x++)
              if (page.getPixel(x, y).r < 100) x,
          ].length,
      ];
      expect(inked.where((n) => n > 200).length, greaterThan(100));
      expect(inked.where((n) => n == 0).length, greaterThan(500));
      expect(page.getPixel(1, 1).r, 255);
    });

    test('mends strokes that thermal print broke into dots', () {
      final photo = img.Image(width: 1000, height: 1500)
        ..clear(img.ColorRgb8(240, 240, 240));
      // A dotted line, with gaps of two pixels.
      for (var x = 300; x < 700; x += 4) {
        for (final (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)]) {
          photo.setPixelRgb(x + dx, 700 + dy, 20, 20, 20);
        }
      }

      final page = cleanReceiptPhoto(photo);

      final row = [
        for (var y = 740; y < 800; y++)
          [
            for (var x = 360; x < 720; x++)
              if (page.getPixel(x, y).r < 128) x,
          ].length,
      ];
      // Resampling leaves a few grey pixels; unmended, half would be white.
      expect(row.reduce(max), greaterThan(300));
    });

    test('uses the whole photo when no paper stands out', () {
      final page = cleanReceiptPhoto(
        img.Image(width: 400, height: 600)..clear(img.ColorRgb8(90, 90, 90)),
      );
      expect(page.width, 1100);
      expect(page.height, closeTo(1650, 12));
    });
  });

  group('prepareForOcr', () {
    test('caps a large photo, keeping the aspect ratio', () {
      final large = prepareForOcr(img.Image(width: 3000, height: 4000));
      expect(large.width, 2000);
      expect(large.height, closeTo(2667, 1));
    });

    test('keeps the width of a long, narrow receipt', () {
      // Regression: capping the long side at 2000 left it 444px wide.
      final long = prepareForOcr(img.Image(width: 1000, height: 4500));
      expect((long.width, long.height), (1000, 4500));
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
