import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show appFlavor, rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

/// What a model takes in and gives out: numbers and the shape they fill.
typedef Tensor = ({Float32List data, List<int> shape});

/// Runs one model on one input.
typedef RunModel = Future<Tensor> Function(Tensor input);

/// Reads receipts with PP-OCRv5: one model finds the lines of text, a second
/// reads each. It copes with thermal print far better than Tesseract does.
///
/// The `eslav` reading model knows Russian and Latin letters but not ž, ň and
/// ş, which come out as their plain look-alikes.
class PaddleReceiptReader {
  /// Whether this build carries the models (see `assets` in `pubspec.yaml`).
  static bool get isAvailable => appFlavor == 'development';

  static const _assets = 'assets/ocr';

  /// Reads [page], a page from `straightenReceiptPhoto`.
  ///
  /// The models are loaded for each scan and let go after it: scans are rare,
  /// and keeping them would hold on to a lot of memory.
  Future<String> read(img.Image page) async {
    final characters =
        await rootBundle.loadString('$_assets/ppocrv5_rec_eslav.txt');
    final sessions = <OrtSession>[];
    Future<RunModel> load(String name) async {
      final session = await OnnxRuntime().createSessionFromAsset(
        '$_assets/$name.onnx',
        // Phones pair a few fast cores with slow ones, which hold more threads
        // back: on a mid-range phone two beat one, four, six and eight.
        options: OrtSessionOptions(intraOpNumThreads: 2),
      );
      sessions.add(session);
      return (Tensor input) => _run(session, input);
    }

    try {
      return await readReceiptPage(
        page,
        findText: await load('ppocrv5_det'),
        readLine: await load('ppocrv5_rec_eslav'),
        characters: characters.split('\n'),
      );
    } finally {
      for (final session in sessions) {
        await session.close();
      }
    }
  }

  static Future<Tensor> _run(OrtSession session, Tensor input) async {
    final value = await OrtValue.fromList(input.data, input.shape);
    try {
      final output =
          (await session.run({session.inputNames.first: value})).values.first;
      try {
        final data = await output.asFlattenedList();
        return (
          data: data is Float32List
              ? data
              : Float32List.fromList(data.cast<double>()),
          shape: output.shape,
        );
      } finally {
        await output.dispose();
      }
    } finally {
      await value.dispose();
    }
  }
}

/// Reads the grey [page] into text, one printed row per line with its columns
/// kept apart by spaces.
///
/// [characters] are the ones [readLine] was trained on, in its own order.
Future<String> readReceiptPage(
  img.Image page, {
  required RunModel findText,
  required RunModel readLine,
  required List<String> characters,
}) async {
  final gray = _Gray(page.getBytes(), page.width, page.height);
  final map = await findText(await Isolate.run(() => _finderInput(gray)));
  final lines = await Isolate.run(() => _cutLines(gray, map));
  final found = <TextBox>[];
  for (final (box, input) in lines) {
    final text = decodeLine(await readLine(input), characters);
    if (text.trim().isNotEmpty) found.add(box.withText(text.trim()));
  }
  return joinRows(found);
}

/// A piece of text and where it stands on the page, in pixels.
class TextBox {
  const TextBox(
    this.left,
    this.top,
    this.right,
    this.bottom, [
    this.text = '',
  ]);

  final double left;
  final double top;
  final double right;
  final double bottom;
  final String text;

  double get height => bottom - top;
  double get middle => (top + bottom) / 2;

  /// Whether the two share more than a sliver of the page's width.
  bool _isAboveOrBelow(TextBox other) =>
      math.min(right, other.right) - math.max(left, other.left) >
      0.2 * math.min(right - left, other.right - other.left);

  TextBox withText(String text) => TextBox(left, top, right, bottom, text);
}

/// Puts pieces that stand level with each other on one line, left to right, so
/// a label and the amount far to its right stay together.
///
/// Level is taken loosely, as shops print prices half a line below the first
/// line of a long item name; but pieces one above the other never share a row.
String joinRows(List<TextBox> boxes) {
  final sorted = [...boxes]..sort((a, b) => a.middle.compareTo(b.middle));
  final rows = <List<TextBox>>[];
  for (final box in sorted) {
    final last = rows.isEmpty ? null : rows.last.last;
    if (last != null &&
        box.middle - last.middle < 0.6 * math.min(box.height, last.height) &&
        rows.last.every((other) => !box._isAboveOrBelow(other))) {
      rows.last.add(box);
    } else {
      rows.add([box]);
    }
  }
  return [
    for (final row in rows)
      (row..sort((a, b) => a.left.compareTo(b.left)))
          .map((box) => box.text)
          .join('   '),
  ].join('\n');
}

/// The text in a reading model's [output]: for each step along the line, a
/// score per character. A character spans several steps, so repeats count
/// once; class 0 is "nothing here", and the one past the end is a space.
String decodeLine(Tensor output, List<String> characters) {
  final classes = output.shape.last;
  if (classes != characters.length + 2) {
    throw StateError('$classes classes for ${characters.length} characters');
  }
  final text = StringBuffer();
  var previous = 0;
  for (var at = 0; at < output.data.length; at += classes) {
    var best = 0;
    for (var c = 1; c < classes; c++) {
      if (output.data[at + c] > output.data[at + best]) best = c;
    }
    if (best != 0 && best != previous) {
      text.write(best > characters.length ? ' ' : characters[best - 1]);
    }
    previous = best;
  }
  return text.toString();
}

/// Where text stands in the finder's [map], a chance of text for each pixel.
/// Boxes are in the map's own pixels.
List<TextBox> findBoxes(Tensor map) {
  final height = map.shape[map.shape.length - 2];
  final width = map.shape.last;
  final seen = Uint8List(width * height);
  final boxes = <TextBox>[];
  for (var start = 0; start < seen.length; start++) {
    if (seen[start] != 0 || map.data[start] <= _textChance) continue;
    var left = width;
    var right = 0;
    var top = height;
    var bottom = 0;
    var sum = 0.0;
    final area = <int>[start];
    seen[start] = 1;
    for (var n = 0; n < area.length; n++) {
      final x = area[n] % width;
      final y = area[n] ~/ width;
      sum += map.data[area[n]];
      left = math.min(left, x);
      right = math.max(right, x + 1);
      top = math.min(top, y);
      bottom = math.max(bottom, y + 1);
      for (var ny = math.max(0, y - 1); ny <= y + 1 && ny < height; ny++) {
        for (var nx = math.max(0, x - 1); nx <= x + 1 && nx < width; nx++) {
          final next = ny * width + nx;
          if (seen[next] == 0 && map.data[next] > _textChance) {
            seen[next] = 1;
            area.add(next);
          }
        }
      }
    }
    if (area.length < 12 || sum / area.length < _boxChance) continue;
    // The model marks only the core of each line: grow it back.
    final w = right - left;
    final h = bottom - top;
    final grow = w * h * _grow / (2 * (w + h));
    boxes.add(
      TextBox(
        math.max(0, left - grow),
        math.max(0, top - grow),
        math.min(width.toDouble(), right + grow),
        math.min(height.toDouble(), bottom + grow),
      ),
    );
  }
  return boxes;
}

// PP-OCRv5's published settings for the finder.
const _textChance = 0.3;
const _boxChance = 0.6;
const _grow = 1.5;

/// The page at a size the finder reads well, as it expects it: sides in
/// multiples of 32, colours scaled by its training averages.
Tensor _finderInput(_Gray page) {
  final long = math.max(page.width, page.height);
  // A long receipt may go past the usual size, or its text would be too small.
  final scale = math.min(
    math.max(1600 / long, 800 / page.width),
    4000 / long,
  );
  int side(int length) => math.max(1, (length * scale / 32).round()) * 32;
  return page.resized(
    side(page.width),
    side(page.height),
    means: const [0.485, 0.456, 0.406],
    deviations: const [0.229, 0.224, 0.225],
  );
}

/// Cuts out each line the finder's [map] shows on [page], ready for reading.
List<(TextBox, Tensor)> _cutLines(_Gray page, Tensor map) {
  final scaleX = page.width / map.shape.last;
  final scaleY = page.height / map.shape[map.shape.length - 2];
  final lines = <(TextBox, Tensor)>[];
  for (final found in findBoxes(map)) {
    final box = TextBox(
      found.left * scaleX,
      found.top * scaleY,
      found.right * scaleX,
      found.bottom * scaleY,
    );
    final line = page.cut(box);
    if (line.width < 4 || line.height < 4) continue;
    final width = (_lineHeight * line.width / line.height).ceil();
    final input = line.resized(
      math.max(_lineHeight, width),
      _lineHeight,
      minWidth: 320,
      means: const [0.5, 0.5, 0.5],
      deviations: const [0.5, 0.5, 0.5],
    );
    lines.add((box, input));
  }
  return lines;
}

/// The height the reading model was trained on.
const _lineHeight = 48;

/// A grey picture, one byte per pixel.
class _Gray {
  _Gray(this.pixels, this.width, this.height);

  final Uint8List pixels;
  final int width;
  final int height;

  _Gray cut(TextBox box) {
    final left = box.left.floor();
    final top = box.top.floor();
    final w = math.min(box.right.floor() + 1, width) - left;
    final h = math.min(box.bottom.floor() + 1, height) - top;
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      out.setRange(y * w, (y + 1) * w, pixels, (top + y) * width + left);
    }
    return _Gray(out, w, h);
  }

  /// Averages blocks of [k] pixels, so shrinking a lot keeps thin strokes.
  _Gray _shrunk(int k) {
    final w = width ~/ k;
    final h = height ~/ k;
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0;
        for (var dy = 0; dy < k; dy++) {
          for (var dx = 0; dx < k; dx++) {
            sum += pixels[(y * k + dy) * width + x * k + dx];
          }
        }
        out[y * w + x] = (sum / (k * k)).round();
      }
    }
    return _Gray(out, w, h);
  }

  /// This picture at [toWidth] × [toHeight] as model input: red, green and
  /// blue (all the same grey) one after another, padded on the right with 0 to
  /// [minWidth].
  Tensor resized(
    int toWidth,
    int toHeight, {
    required List<double> means,
    required List<double> deviations,
    int minWidth = 0,
  }) {
    final k = math.min(width ~/ toWidth, height ~/ toHeight);
    if (k > 1) {
      return _shrunk(k).resized(
        toWidth,
        toHeight,
        means: means,
        deviations: deviations,
        minWidth: minWidth,
      );
    }
    final outWidth = math.max(toWidth, minWidth);
    final plane = outWidth * toHeight;
    final data = Float32List(3 * plane);
    for (var oy = 0; oy < toHeight; oy++) {
      final y = ((oy + 0.5) * height / toHeight - 0.5).clamp(0.0, height - 1.0);
      final y0 = y.floor() * width;
      final y1 = math.min(y.floor() + 1, height - 1) * width;
      final fy = y - y.floor();
      for (var ox = 0; ox < toWidth; ox++) {
        final x = ((ox + 0.5) * width / toWidth - 0.5).clamp(0.0, width - 1.0);
        final x0 = x.floor();
        final x1 = math.min(x0 + 1, width - 1);
        final fx = x - x0;
        final top = pixels[y0 + x0] * (1 - fx) + pixels[y0 + x1] * fx;
        final bottom = pixels[y1 + x0] * (1 - fx) + pixels[y1 + x1] * fx;
        final value = (top * (1 - fy) + bottom * fy) / 255;
        for (var c = 0; c < 3; c++) {
          data[c * plane + oy * outWidth + ox] =
              (value - means[c]) / deviations[c];
        }
      }
    }
    return (data: data, shape: [1, 3, toHeight, outWidth]);
  }
}
