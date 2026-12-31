import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Applies the photo's EXIF rotation and caps its size. Camera photos are
/// often stored sideways with a rotation tag the decoder doesn't apply, and
/// OCR reads sideways text poorly. The platform picker usually downscales
/// already; this also covers images it didn't.
///
/// The short side is capped at [maxShort] rather than the long one, so a long,
/// narrow receipt keeps the width its text needs; [maxLong] only bounds memory.
img.Image prepareForOcr(
  img.Image image, {
  int maxShort = 2000,
  int maxLong = 5000,
}) {
  final upright = img.bakeOrientation(image);
  final short = math.min(upright.width, upright.height);
  final long = math.max(upright.width, upright.height);
  final scale = math.min(1, math.min(maxShort / short, maxLong / long));
  if (scale == 1) return upright;
  return img.copyResize(
    upright,
    width: (upright.width * scale).round(),
    interpolation: img.Interpolation.average,
  );
}

/// Turns a photo of a receipt into a clean page for Tesseract: the
/// [straightenReceiptPhoto] page with shadows evened out and faint print
/// mended.
///
/// Pure Dart and CPU-heavy: call it in an isolate.
img.Image cleanReceiptPhoto(img.Image photo) {
  final page = _straighten(photo);
  final pixels = page.getBytes();
  _evenLighting(pixels, page.width, page.height);
  _thickenStrokes(pixels, page.width, page.height);
  return page;
}

/// Finds the paper in a photo of a receipt, blanks everything around it (a
/// wooden table's grain reads as text), straightens it and scales the text to
/// a size OCR reads well. The print itself is left as it was: PP-OCR reads it
/// better that way. A photo where no paper stands out is used whole.
///
/// Returns one grey byte per pixel. CPU-heavy: call it in an isolate.
img.Image straightenReceiptPhoto(img.Image photo) {
  final page = _straighten(photo);
  final pixels = page.getBytes();
  for (var i = 0; i < pixels.length; i++) {
    if (pixels[i] == 0) pixels[i] = 255;
  }
  return page;
}

/// The straightened page, with 0 for every pixel off the paper and nowhere
/// else.
img.Image _straighten(img.Image photo) {
  final w = photo.width;
  final h = photo.height;
  final gray = Uint8List(w * h);
  // White paper is bright in every channel, a coloured background is not, so
  // the darkest channel separates the two better than brightness does.
  final darkest = Uint8List(w * h);
  var i = 0;
  for (final p in photo) {
    final r = p.r.toInt();
    final g = p.g.toInt();
    final b = p.b.toInt();
    gray[i] = (r * 299 + g * 587 + b * 114) ~/ 1000;
    darkest[i] = math.min(r, math.min(g, b));
    i++;
  }

  final paper = _Paper.find(darkest, w, h);
  final angle = _skew(gray, w, h, paper);
  final cos = math.cos(angle);
  final sin = math.sin(angle);

  // The paper's bounds once turned upright.
  var minX = double.infinity;
  var minY = double.infinity;
  var maxX = double.negativeInfinity;
  var maxY = double.negativeInfinity;
  for (final (x, y) in paper.outline) {
    final u = x * cos + y * sin;
    final v = y * cos - x * sin;
    minX = math.min(minX, u);
    maxX = math.max(maxX, u);
    minY = math.min(minY, v);
    maxY = math.max(maxY, v);
  }
  final scale = math.min(
    3,
    math.min(_pageWidth / (maxX - minX), _maxPageHeight / (maxY - minY)),
  );
  final outW = math.max(1, ((maxX - minX) * scale).round());
  final outH = math.max(1, ((maxY - minY) * scale).round());

  // Crop, turn and scale in one pass, so the text is resampled only once.
  final page = Uint8List(outW * outH);
  for (var oy = 0; oy < outH; oy++) {
    final v = minY + oy / scale;
    for (var ox = 0; ox < outW; ox++) {
      final u = minX + ox / scale;
      final x = u * cos - v * sin;
      final y = u * sin + v * cos;
      page[oy * outW + ox] =
          paper.contains(x, y) ? _bilinear(gray, w, h, x, y) : 0;
    }
  }
  return img.Image.fromBytes(
    width: outW,
    height: outH,
    bytes: page.buffer,
    numChannels: 1,
  );
}

/// Tesseract drops very large text (often the total) on wider pages and small
/// text on narrower ones.
const _pageWidth = 1100;
const _maxPageHeight = 6000;

int _bilinear(Uint8List src, int w, int h, double x, double y) {
  final x0 = x.floor().clamp(0, w - 1);
  final y0 = y.floor().clamp(0, h - 1);
  final x1 = math.min(x0 + 1, w - 1);
  final y1 = math.min(y0 + 1, h - 1);
  final fx = (x - x0).clamp(0.0, 1.0);
  final fy = (y - y0).clamp(0.0, 1.0);
  final top = src[y0 * w + x0] * (1 - fx) + src[y0 * w + x1] * fx;
  final bottom = src[y1 * w + x0] * (1 - fx) + src[y1 * w + x1] * fx;
  return math.max(1, (top * (1 - fy) + bottom * fy).round());
}

/// Divides each pixel by the average of its surroundings, which removes
/// shadows. Contrast is left alone: stretching it eats thin strokes. Pixels
/// off the paper are 0 going in: they are left out of the averages and come
/// out white.
void _evenLighting(Uint8List page, int w, int h) {
  final radius = math.max(8, w ~/ 40);
  // Running sums over the rows in the window, one per column.
  final sums = Int32List(w);
  final counts = Int32List(w);
  final source = Uint8List.fromList(page);
  void addRow(int y, int sign) {
    if (y < 0 || y >= h) return;
    for (var x = 0, i = y * w; x < w; x++, i++) {
      if (source[i] == 0) continue;
      sums[x] += sign * source[i];
      counts[x] += sign;
    }
  }

  for (var y = 0; y < radius; y++) {
    addRow(y, 1);
  }
  for (var y = 0; y < h; y++) {
    addRow(y + radius, 1);
    addRow(y - radius - 1, -1);
    var sum = 0;
    var count = 0;
    for (var x = 0; x < math.min(radius, w); x++) {
      sum += sums[x];
      count += counts[x];
    }
    for (var x = 0; x < w; x++) {
      if (x + radius < w) {
        sum += sums[x + radius];
        count += counts[x + radius];
      }
      if (x - radius - 1 >= 0) {
        sum -= sums[x - radius - 1];
        count -= counts[x - radius - 1];
      }
      final i = y * w + x;
      if (source[i] == 0 || count == 0) {
        page[i] = 255;
        continue;
      }
      page[i] = (source[i] * count * 255 / sum).round().clamp(0, 255);
    }
  }
}

/// Mends thermal print, whose strokes come out thin and broken into dots, by
/// spreading ink a pixel each way: along the rows, then along the columns.
///
/// Over two real receipts at several sizes, Tesseract read 48% of the words
/// right instead of 41%. Smoothing the result as well didn't help.
void _thickenStrokes(Uint8List page, int w, int h) {
  for (final (step, length, lines, lineStep) in [
    (1, w, h, w),
    (w, h, w, 1),
  ]) {
    for (var line = 0; line < lines; line++) {
      var i = line * lineStep;
      var before = page[i];
      for (var n = 0; n < length; n++, i += step) {
        final at = page[i];
        final after = n + 1 < length ? page[i + step] : at;
        page[i] = math.min(at, math.min(before, after));
        before = at;
      }
    }
  }
}

/// The angle, in radians, the text is turned by: the one at which dark pixels
/// line up best into rows. 0 when there is too little text to tell.
double _skew(Uint8List gray, int w, int h, _Paper paper) {
  final step = math.max(1, w ~/ 700);
  final xs = <double>[];
  final ys = <double>[];
  for (var y = step * 8; y < h - step * 8; y += step) {
    for (var x = step * 8; x < w - step * 8; x += step) {
      if (!paper.contains(x.toDouble(), y.toDouble())) continue;
      final i = y * w + x;
      // Darker than the pixels around it: ink, not shadow.
      final around = (gray[i - step * 8] +
              gray[i + step * 8] +
              gray[i - step * 8 * w] +
              gray[i + step * 8 * w]) /
          4;
      if (gray[i] < around * 0.75) {
        xs.add(x / step);
        ys.add(y / step);
      }
    }
  }
  if (xs.length < 200) return 0;

  final offset = (w / step).ceil();
  final bins = Int32List((h / step).ceil() + 2 * offset);
  double score(double degrees) {
    final a = degrees * math.pi / 180;
    final cos = math.cos(a);
    final sin = math.sin(a);
    bins.fillRange(0, bins.length, 0);
    for (var i = 0; i < xs.length; i++) {
      bins[(ys[i] * cos - xs[i] * sin).round() + offset]++;
    }
    var sum = 0.0;
    for (final b in bins) {
      sum += b * b;
    }
    return sum;
  }

  double best(double from, double to, double by) {
    var bestAngle = 0.0;
    var bestScore = -1.0;
    for (var d = from; d <= to; d += by) {
      final s = score(d);
      if (s > bestScore) {
        bestScore = s;
        bestAngle = d;
      }
    }
    return bestAngle;
  }

  final coarse = best(-15, 15, 1);
  return best(coarse - 1, coarse + 1, 0.2) * math.pi / 180;
}

/// Where the receipt lies in the photo: per row of a coarse grid, the leftmost
/// and rightmost paper cell.
class _Paper {
  _Paper(this._cell, this._left, this._right);

  /// The largest bright area, or the whole photo when none stands out.
  factory _Paper.find(Uint8List darkest, int w, int h) {
    final cell = math.max(1, math.max(w, h) ~/ 320);
    final gw = w ~/ cell;
    final gh = h ~/ cell;
    final grid = Uint8List(gw * gh);
    final histogram = Int32List(256);
    for (var y = 0; y < gh; y++) {
      for (var x = 0; x < gw; x++) {
        var sum = 0;
        for (var dy = 0; dy < cell; dy++) {
          for (var dx = 0; dx < cell; dx++) {
            sum += darkest[(y * cell + dy) * w + x * cell + dx];
          }
        }
        final v = sum ~/ (cell * cell);
        grid[y * gw + x] = v;
        histogram[v]++;
      }
    }
    final whole = _Paper(
      cell,
      Int32List(gh),
      Int32List(gh)..fillRange(0, gh, gw - 1),
    );

    final threshold = _otsu(histogram, gw * gh);
    final seen = Uint8List(gw * gh);
    var largest = const <int>[];
    for (var start = 0; start < grid.length; start++) {
      if (seen[start] != 0 || grid[start] <= threshold) continue;
      final area = <int>[start];
      seen[start] = 1;
      for (var n = 0; n < area.length; n++) {
        final at = area[n];
        final x = at % gw;
        for (final next in [
          if (x > 0) at - 1,
          if (x < gw - 1) at + 1,
          if (at >= gw) at - gw,
          if (at < grid.length - gw) at + gw,
        ]) {
          if (seen[next] == 0 && grid[next] > threshold) {
            seen[next] = 1;
            area.add(next);
          }
        }
      }
      if (area.length > largest.length) largest = area;
    }

    final left = Int32List(gh)..fillRange(0, gh, gw);
    final right = Int32List(gh)..fillRange(0, gh, -1);
    for (final at in largest) {
      final x = at % gw;
      final y = at ~/ gw;
      left[y] = math.min(left[y], x);
      right[y] = math.max(right[y], x);
    }
    var covered = 0;
    for (var y = 0; y < gh; y++) {
      covered += math.max(0, right[y] - left[y] + 1);
      // Step in from the edge, whose shadow would read as strokes.
      left[y] += 1;
      right[y] -= 1;
    }
    // A sliver isn't a receipt, and an area full of gaps isn't one sheet.
    if (covered < gw * gh * 0.08 || largest.length < covered * 0.5) {
      return whole;
    }
    return _Paper(cell, left, right);
  }

  final int _cell;
  final Int32List _left;
  final Int32List _right;

  bool contains(double x, double y) {
    if (x < 0 || y < 0) return false;
    final row = y ~/ _cell;
    if (row >= _left.length) return false;
    final column = x ~/ _cell;
    return column >= _left[row] && column <= _right[row];
  }

  /// The edge points, in photo pixels.
  Iterable<(double, double)> get outline sync* {
    for (var row = 0; row < _left.length; row++) {
      if (_left[row] > _right[row]) continue;
      for (final y in [row, row + 1]) {
        yield ((_left[row] * _cell).toDouble(), (y * _cell).toDouble());
        yield (((_right[row] + 1) * _cell).toDouble(), (y * _cell).toDouble());
      }
    }
  }
}

/// Otsu's threshold: the grey level that best splits [histogram] in two.
int _otsu(Int32List histogram, int total) {
  var sum = 0;
  for (var v = 0; v < 256; v++) {
    sum += v * histogram[v];
  }
  var count = 0;
  var below = 0;
  var best = 0;
  var bestVariance = -1.0;
  for (var v = 0; v < 256; v++) {
    count += histogram[v];
    if (count == 0) continue;
    if (count == total) break;
    below += v * histogram[v];
    final gap = below / count - (sum - below) / (total - count);
    final variance = gap * gap * count * (total - count);
    if (variance > bestVariance) {
      bestVariance = variance;
      best = v;
    }
  }
  return best;
}
