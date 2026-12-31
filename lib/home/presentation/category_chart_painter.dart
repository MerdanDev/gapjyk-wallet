import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wallet/home/domain/category_breakdown.dart';

/// One category as the charts draw it.
@immutable
class ChartSlice {
  const ChartSlice({
    required this.label,
    required this.color,
    required this.cents,
    this.limitCents,
    this.note,
  });

  final String label;
  final Color color;

  /// Positive.
  final int cents;

  /// The category's budget, if any: drawn as how much of it is used.
  final int? limitCents;

  /// Text beside the label in a list of budgets.
  final String? note;

  bool get over => limitCents != null && cents > limitCents!;

  /// The used part of the budget, at most 1; null without a budget.
  double? get used => limitCents == null || limitCents! <= 0
      ? null
      : (cents / limitCents!).clamp(0.0, 1.0);

  @override
  bool operator ==(Object other) =>
      other is ChartSlice &&
      other.label == label &&
      other.color == color &&
      other.cents == cents &&
      other.limitCents == limitCents &&
      other.note == note;

  @override
  int get hashCode => Object.hash(label, color, cents, limitCents, note);
}

/// Draws [slices] (largest first) as a [chart]. Used on the Charts page and,
/// through [renderCategoryChart], on the home-screen widget.
class CategoryChartPainter extends CustomPainter {
  const CategoryChartPainter({
    required this.chart,
    required this.slices,
    required this.textColor,
    required this.overColor,
    this.legend = false,
  });

  final CategoryChart chart;
  final List<ChartSlice> slices;

  /// For text beside the shapes; on a tile, black or white is picked.
  final Color textColor;

  /// Marks a category over its budget.
  final Color overColor;

  /// Whether the donut names its slices itself.
  final bool legend;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold(0, (sum, s) => sum + s.cents);
    if (total <= 0 || size.isEmpty) return;
    switch (chart) {
      case CategoryChart.treemap:
        _paintTreemap(canvas, size, total);
      case CategoryChart.donut:
        _paintDonut(canvas, size, total);
      case CategoryChart.bars:
        _paintBars(canvas, size, total);
    }
  }

  void _paintTreemap(Canvas canvas, Size size, int total) {
    final rects = treemapRects(size, [for (final s in slices) s.cents]);
    for (var i = 0; i < slices.length; i++) {
      final slice = slices[i];
      final tile = rects[i].deflate(1);
      if (tile.width <= 0 || tile.height <= 0) continue;
      final shape = RRect.fromRectAndRadius(
        tile,
        Radius.circular(math.min(6, tile.shortestSide / 2)),
      );
      canvas.drawRRect(shape, Paint()..color = slice.color);

      final ink =
          ThemeData.estimateBrightnessForColor(slice.color) == Brightness.dark
              ? Colors.white
              : Colors.black87;
      final box = tile.deflate(6);
      // Below this no word is readable; the list beside it has the name.
      if (box.width >= 26 && box.height >= 12) {
        final name = _text(slice.label, ink, box.width, bold: true)
          ..paint(canvas, box.topLeft);
        final share = _text(_percent(slice.cents, total), ink, box.width);
        if (box.height >= name.height + share.height + 6) {
          share.paint(canvas, box.topLeft + Offset(0, name.height));
        }
      }
      final used = slice.used;
      if (used != null && box.width > 0 && box.height >= 20) {
        final bar = Rect.fromLTWH(box.left, box.bottom - 4, box.width, 4);
        _bar(canvas, bar, 1, ink.withValues(alpha: 0.3));
        _bar(canvas, bar, used, ink);
      }
      if (slice.over) {
        canvas.drawRRect(
          shape.deflate(1.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = overColor,
        );
      }
    }
  }

  void _paintDonut(Canvas canvas, Size size, int total) {
    final diameter =
        math.min(size.height, legend ? size.width * 0.5 : size.width);
    final stroke = diameter * 0.2;
    final center = Offset(
      legend ? diameter / 2 : size.width / 2,
      size.height / 2,
    );
    final ring =
        Rect.fromCircle(center: center, radius: (diameter - stroke) / 2);
    // A hairline between slices, unless there is only one.
    final gap = slices.length > 1 ? 0.02 : 0.0;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = 2 * math.pi * slice.cents / total;
      canvas.drawArc(
        ring,
        start,
        math.max(sweep - gap, 0.005),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = slice.color,
      );
      start += sweep;
    }
    if (!legend) return;

    const row = 20.0;
    final left = diameter + 14;
    final shown = math.min(slices.length, size.height ~/ row);
    var y = (size.height - shown * row) / 2;
    for (final slice in slices.take(shown)) {
      canvas.drawCircle(
        Offset(left + 5, y + row / 2),
        5,
        Paint()..color = slice.color,
      );
      final share = _text(
        _percent(slice.cents, total),
        slice.over ? overColor : textColor,
        60,
        bold: true,
      );
      final name = _text(
        slice.label,
        textColor,
        size.width - left - 16 - share.width - 6,
      );
      name.paint(canvas, Offset(left + 16, y + (row - name.height) / 2));
      share.paint(
        canvas,
        Offset(size.width - share.width, y + (row - share.height) / 2),
      );
      y += row;
    }
  }

  /// The height one bar and its label need.
  static const double barRow = 34;

  void _paintBars(Canvas canvas, Size size, int total) {
    final shown = math.min(slices.length, math.max(1, size.height ~/ barRow));
    final row = math.min(size.height / shown, barRow * 1.3);
    // Longest bar: the largest amount, or a budget beyond it.
    final longest = slices.take(shown).fold(
          0,
          (most, s) => math.max(most, math.max(s.cents, s.limitCents ?? 0)),
        );
    var y = 0.0;
    for (final slice in slices.take(shown)) {
      final share = _text(
        _percent(slice.cents, total),
        slice.over ? overColor : textColor,
        60,
        bold: true,
      );
      _text(slice.label, textColor, size.width - share.width - 8)
          .paint(canvas, Offset(0, y));
      share.paint(canvas, Offset(size.width - share.width, y));

      final bar = Rect.fromLTWH(0, y + share.height + 2, size.width, 10);
      final limit = slice.limitCents;
      if (limit != null) {
        // The budget, behind what was spent of it.
        _bar(canvas, bar, limit / longest, slice.color.withValues(alpha: 0.3));
      }
      _bar(
        canvas,
        bar,
        slice.cents / longest,
        slice.over ? overColor : slice.color,
      );
      y += row;
    }
  }

  static void _bar(Canvas canvas, Rect track, double part, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(track.left, track.top, track.width * part, track.height),
        Radius.circular(track.height / 2),
      ),
      Paint()..color = color,
    );
  }

  static TextPainter _text(
    String text,
    Color color,
    double maxWidth, {
    bool bold = false,
  }) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: math.max(0, maxWidth));

  static String _percent(int part, int total) {
    final percent = part * 100 / total;
    return percent > 0 && percent < 1 ? '<1%' : '${percent.round()}%';
  }

  @override
  bool shouldRepaint(CategoryChartPainter old) =>
      old.chart != chart ||
      old.textColor != textColor ||
      old.overColor != overColor ||
      old.legend != legend ||
      !listEquals(old.slices, slices);
}

/// Splits [size] into one rectangle per value, its area in proportion, kept
/// as close to square as possible (the "squarified" treemap). [values] are
/// positive, largest first; the rectangles come in the same order.
List<Rect> treemapRects(Size size, List<int> values) {
  final total = values.fold(0, (sum, v) => sum + v);
  if (total <= 0 || size.isEmpty) {
    return List.filled(values.length, Rect.zero);
  }
  final scale = size.width * size.height / total;
  final areas = [for (final v in values) v * scale];
  final rects = <Rect>[];
  var free = Offset.zero & size;

  /// How far from square the worst tile gets when [sum] of area, from
  /// [largest] to [smallest], shares one strip along [side].
  double worst(double sum, double largest, double smallest, double side) =>
      math.max(
        side * side * largest / (sum * sum),
        sum * sum / (side * side * smallest),
      );

  var i = 0;
  while (i < areas.length) {
    final side = free.shortestSide;
    var end = i + 1;
    var sum = areas[i];
    // Fill a strip along the short side for as long as its tiles get squarer.
    while (end < areas.length &&
        worst(sum + areas[end], areas[i], areas[end], side) <=
            worst(sum, areas[i], areas[end - 1], side)) {
      sum += areas[end++];
    }
    final wide = free.width >= free.height;
    final depth = side <= 0 ? 0.0 : sum / side;
    var at = wide ? free.top : free.left;
    for (; i < end; i++) {
      final length = depth <= 0 ? 0.0 : areas[i] / depth;
      rects.add(
        wide
            ? Rect.fromLTWH(free.left, at, depth, length)
            : Rect.fromLTWH(at, free.top, length, depth),
      );
      at += length;
    }
    // Rounding may leave a hair less than nothing.
    free = wide
        ? Rect.fromLTRB(
            math.min(free.left + depth, free.right),
            free.top,
            free.right,
            free.bottom,
          )
        : Rect.fromLTRB(
            free.left,
            math.min(free.top + depth, free.bottom),
            free.right,
            free.bottom,
          );
  }
  return rects;
}

/// Budgets as rows of a name, [ChartSlice.note] and how much is used.
class BudgetStatusPainter extends CustomPainter {
  const BudgetStatusPainter({
    required this.slices,
    required this.textColor,
    required this.overColor,
  });

  final List<ChartSlice> slices;
  final Color textColor;
  final Color overColor;

  static const double rowHeight = 32;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, slice) in slices.indexed) {
      final y = i * rowHeight;
      if (y + rowHeight > size.height + 0.5) return;
      final note = CategoryChartPainter._text(
        slice.note ?? '',
        slice.over ? overColor : textColor,
        size.width * 0.6,
        bold: slice.over,
      );
      CategoryChartPainter._text(
        slice.label,
        textColor,
        size.width - note.width - 8,
        bold: true,
      ).paint(canvas, Offset(0, y));
      note.paint(canvas, Offset(size.width - note.width, y));

      final color = slice.over ? overColor : slice.color;
      final bar = Rect.fromLTWH(0, y + note.height + 3, size.width, 8);
      CategoryChartPainter._bar(canvas, bar, 1, color.withValues(alpha: 0.25));
      final used = slice.used ?? 0;
      if (used > 0) CategoryChartPainter._bar(canvas, bar, used, color);
    }
  }

  @override
  bool shouldRepaint(BudgetStatusPainter old) =>
      old.textColor != textColor ||
      old.overColor != overColor ||
      !listEquals(old.slices, slices);
}

/// Readable on both the light and the dark widget background.
const _widgetTextColor = Color(0xFF7A7A7A);
const _widgetOverColor = Color(0xFFE53935);

/// The chart as a PNG with a clear background, for the home-screen widget.
Future<Uint8List> renderCategoryChart(
  CategoryChart chart,
  List<ChartSlice> slices, {
  required Size size,
  double pixelRatio = 3,
}) =>
    _render(
      CategoryChartPainter(
        chart: chart,
        slices: slices,
        textColor: _widgetTextColor,
        overColor: _widgetOverColor,
        legend: true,
      ),
      size,
      pixelRatio,
    );

/// The budgets as a PNG with a clear background, as high as they need.
Future<Uint8List> renderBudgetStatus(
  List<ChartSlice> slices, {
  required double width,
  double pixelRatio = 3,
}) =>
    _render(
      BudgetStatusPainter(
        slices: slices,
        textColor: _widgetTextColor,
        overColor: _widgetOverColor,
      ),
      Size(width, slices.length * BudgetStatusPainter.rowHeight),
      pixelRatio,
    );

Future<Uint8List> _render(
  CustomPainter painter,
  Size size,
  double pixelRatio,
) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder)..scale(pixelRatio), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (size.width * pixelRatio).round(),
    (size.height * pixelRatio).round(),
  );
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
