import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:wallet/counter/infrastructure/paddle_receipt_reader.dart';
import 'package:wallet/counter/infrastructure/receipt_scanner_service.dart';

/// A reading model's output that picks [classes] in turn, out of [count].
Tensor _picks(List<int> classes, int count) {
  final data = Float32List(classes.length * count);
  for (final (step, c) in classes.indexed) {
    data[step * count + c] = 1;
  }
  return (data: data, shape: [1, classes.length, count]);
}

void main() {
  group('decodeLine', () {
    const characters = ['a', 'b'];

    test('drops blanks and repeats, and keeps real doubles', () {
      // 0 is blank, 1 a, 2 b, 3 a space.
      expect(
        decodeLine(_picks([0, 1, 1, 0, 1, 3, 2, 2, 0], 4), characters),
        'aa b',
      );
    });

    test('refuses a model that does not match the characters', () {
      expect(
        () => decodeLine(_picks([0], 9), characters),
        throwsStateError,
      );
    });
  });

  group('findBoxes', () {
    test('finds each patch of text and ignores specks and doubt', () {
      const width = 100;
      const height = 60;
      final data = Float32List(width * height);
      void fill(int x0, int y0, int x1, int y1, double chance) {
        for (var y = y0; y < y1; y++) {
          for (var x = x0; x < x1; x++) {
            data[y * width + x] = chance;
          }
        }
      }

      fill(10, 10, 40, 16, 0.9);
      fill(60, 10, 90, 16, 0.9);
      fill(10, 40, 12, 42, 0.9); // a speck
      fill(40, 40, 80, 46, 0.4); // probably not text

      final boxes = findBoxes((data: data, shape: [1, 1, height, width]));

      expect(boxes, hasLength(2));
      expect(boxes.first.left, lessThan(10));
      expect(boxes.first.right, inExclusiveRange(40, 50));
      expect(boxes.first.top, lessThan(10));
    });
  });

  test('joinRows keeps a label and its far amount on one line', () {
    expect(
      joinRows(const [
        TextBox(400, 102, 460, 122, '35,50'),
        TextBox(10, 140, 80, 160, 'Tölegi:'),
        TextBox(10, 100, 80, 120, 'Jemi:'),
      ]),
      'Jemi:   35,50\nTölegi:',
    );
  });

  test('joinRows gives a two-line item name its price, on the first line', () {
    expect(
      joinRows(const [
        TextBox(10, 100, 200, 120, 'ALLORA SPIRAL'),
        TextBox(300, 110, 320, 130, '1'),
        TextBox(400, 110, 460, 130, '8,30'),
        TextBox(10, 120, 200, 140, '400GR 0520'),
      ]),
      'ALLORA SPIRAL   1   8,30\n400GR 0520',
    );
  });

  test('readReceiptPage reads the line the finder points at', () async {
    final inputs = <List<int>>[];
    final text = await readReceiptPage(
      img.Image(width: 800, height: 1600, numChannels: 1),
      findText: (input) async {
        inputs.add(input.shape);
        final [_, _, height, width] = input.shape;
        final data = Float32List(width * height);
        for (var y = 100; y < 120; y++) {
          data.fillRange(y * width + 100, y * width + 300, 1);
        }
        return (data: data, shape: [1, 1, height, width]);
      },
      readLine: (input) async {
        inputs.add(input.shape);
        return _picks([1, 0, 2], 4);
      },
      characters: const ['a', 'b'],
    );

    expect(text, 'ab');
    expect(inputs.first, [1, 3, 1600, 800]);
    expect(inputs, hasLength(2));
    expect(inputs.last.sublist(0, 3), [1, 3, 48]);
  });

  group('ReceiptScannerService.readText', () {
    final page = img.Image(width: 8, height: 8, numChannels: 1);
    ReceiptScannerService service(Future<String> Function() paddle) =>
        ReceiptScannerService(
          paddle: (_) => paddle(),
          tesseract: (path) async => 'tesseract $path',
        );

    test('prefers PP-OCR', () async {
      expect(
        await service(() async => 'paddle').readText('p', page),
        'paddle',
      );
    });

    test('falls back to Tesseract when PP-OCR fails or finds nothing',
        () async {
      expect(
        await service(() => throw StateError('no model')).readText('p', page),
        'tesseract p',
      );
      expect(
        await service(() async => ' \n').readText('p', page),
        'tesseract p',
      );
      expect(
        await service(() async => 'paddle').readText('p', null),
        'tesseract p',
      );
    });

    test('builds without the models go straight to Tesseract', () async {
      final service = ReceiptScannerService(tesseract: (_) async => 'text');
      expect(await service.readText('p', page), 'text');
    });
  });
}
