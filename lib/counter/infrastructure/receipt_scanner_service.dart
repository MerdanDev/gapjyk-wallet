import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wallet/core/money.dart';

/// Outcome of scanning a payment check.
///
/// [amountCents] is the detected grand total in cents (`null` when none could
/// be parsed — the user then types it manually). [fullText] is the entire
/// recognized text of the check, used to pre-fill the record description so
/// no data is lost.
class ReceiptScanResult {
  const ReceiptScanResult({required this.fullText, this.amountCents});

  final int? amountCents;
  final String fullText;
}

/// Captures a receipt image and reads it with on-device Tesseract OCR.
///
/// Tesseract is used (instead of ML Kit) because it recognizes **Cyrillic**
/// offline, which ML Kit cannot. Recognition runs with `rus+eng` so Russian and
/// Latin/Turkmen receipts both produce a clear description with no network.
/// Returns `null` when the user cancels the picker. The total-detection logic
/// lives in the pure [parseTotalFromLines] function so it stays unit-testable.
class ReceiptScannerService {
  ReceiptScannerService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Languages passed to Tesseract; order is a preference hint.
  static const _language = 'rus+eng';

  /// Tesseract engine args. `psm: 4` assumes a single column of text of
  /// variable sizes (a receipt); preserving interword spaces keeps columns
  /// readable in the description.
  static const _args = <String, String>{
    'psm': '4',
    'preserve_interword_spaces': '1',
  };

  /// Longest side, in pixels, an image is reduced to before OCR.
  static const _maxSide = 2000;

  /// Picks an image from [source], preprocesses it, runs OCR, and parses the
  /// total.
  ///
  /// Returns `null` if the user dismisses the picker. Throws if OCR fails; the
  /// caller is expected to surface that to the user.
  Future<ReceiptScanResult?> scan(ImageSource source) async {
    // Let the platform downscale: a 12MP+ photo decoded at full size in Dart
    // costs hundreds of MB, and OCR gains nothing past ~2000px.
    final file = await _picker.pickImage(
      source: source,
      maxWidth: _maxSide.toDouble(),
      maxHeight: _maxSide.toDouble(),
    );
    if (file == null) return null;

    final prepared = await _preprocess(file.path);
    final text = await FlutterTesseractOcr.extractText(
      prepared,
      language: _language,
      args: _args,
    );
    final total = parseTotalFromLines(text.split('\n'));
    return ReceiptScanResult(
      fullText: text.trim(),
      amountCents: total == null ? null : toCents(total),
    );
  }

  /// Grayscales and boosts contrast to lift OCR accuracy on photographed
  /// receipts, writing a PNG to a temp file.
  ///
  /// The decode/encode is CPU-heavy pure-Dart work, so it runs in a background
  /// isolate via [Isolate.run] to keep the UI thread responsive. (The Tesseract
  /// call itself already runs on a native background thread.) Falls back to the
  /// original path if the image can't be decoded.
  Future<String> _preprocess(String path) async {
    final dir = await getTemporaryDirectory();
    final outPath = '${dir.path}/receipt_ocr.png';
    final ok = await Isolate.run(() => _grayscaleContrastToPng(path, outPath));
    return ok ? outPath : path;
  }
}

/// Top-level so it can be sent to an isolate. Reads [inPath], grayscales and
/// boosts contrast, and writes a PNG to [outPath]. Returns `false` (leaving the
/// original untouched) when the image can't be decoded.
bool _grayscaleContrastToPng(String inPath, String outPath) {
  final decoded = img.decodeImage(File(inPath).readAsBytesSync());
  if (decoded == null) return false;

  final processed = img.adjustColor(
    img.grayscale(prepareForOcr(decoded)),
    contrast: 1.3,
  );
  File(outPath).writeAsBytesSync(img.encodePng(processed));
  return true;
}

/// Applies the photo's EXIF rotation and caps its longest side at
/// [maxSide]. Camera photos are often stored sideways with a rotation tag the
/// decoder doesn't apply, and OCR reads sideways text poorly. The platform
/// picker usually downscales already; this also covers images it didn't.
@visibleForTesting
img.Image prepareForOcr(img.Image image, {int maxSide = 2000}) {
  final upright = img.bakeOrientation(image);
  final longest =
      upright.width > upright.height ? upright.width : upright.height;
  if (longest <= maxSide) return upright;
  return upright.width >= upright.height
      ? img.copyResize(upright, width: maxSide)
      : img.copyResize(upright, height: maxSide);
}

/// Keywords that mark a grand-total line, across the app's languages.
const _totalKeywords = <String>[
  'grand total',
  'amount due',
  'balance due',
  'total',
  'итого',
  'всего',
  'сумма',
  'jemi',
  'jemy',
  'umumy',
];

/// Lines that mention a total keyword but hold some other figure: a
/// subtotal, the tax/VAT share ("Сумма НДС" contains "сумма"), a discount, or
/// change given back. Skipped when looking for the grand total.
const _excludeKeywords = <String>[
  'subtotal',
  'sub total',
  'sub-total',
  'tax',
  'vat',
  'ндс',
  'налог',
  'скидка',
  'discount',
  'сдача',
  'change',
];

/// Matches a monetary number: optional thousands groups and an optional decimal
/// part, using either `.` or `,` as separators, optionally spaced. Used on
/// total lines, where `1 234,56` is one amount.
final _moneyRegExp = RegExp(r'\d{1,3}(?:[.,\s]\d{3})*(?:[.,]\d{1,2})?|\d+');

/// Like [_moneyRegExp] but without space-separated groups. Used when scanning
/// the whole receipt, where `2 500` is usually a quantity next to a price.
final _moneyNoSpaceRegExp =
    RegExp(r'\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{1,2})?|\d+');

/// Dates and times, removed before reading numbers so `16.05.2026` isn't read
/// as an amount of 16.05.
final _dateTimeRegExp = RegExp(
  r'\b\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b|\b\d{1,2}:\d{2}(?::\d{2})?\b',
);

/// A token written with a 2-digit decimal part, the way receipt amounts are.
final _hasCents = RegExp(r'[.,]\d{2}$');

/// Detects the grand total among receipt text [lines]. Pure and unit-tested.
///
/// Most-confident-first: a line containing a total keyword (and none of
/// [_excludeKeywords]) wins, taking its rightmost number. Otherwise the
/// largest amount written with cents is taken, since the grand total is
/// almost always the biggest one. Bare integers are ignored in that fallback:
/// they are mostly receipt numbers, tax IDs, phone numbers and quantities.
/// Returns `null` when nothing qualifies, leaving the user to type it.
double? parseTotalFromLines(List<String> lines) {
  final cleaned = [for (final l in lines) l.replaceAll(_dateTimeRegExp, ' ')];

  // 1. Prefer a keyword line, scanning bottom-to-top (totals sit near the end).
  for (final line in cleaned.reversed) {
    final lower = line.toLowerCase();
    if (_totalKeywords.any(lower.contains) &&
        !_excludeKeywords.any(lower.contains)) {
      final value = _lastNumberIn(line);
      if (value != null) return value;
    }
  }

  // 2. Fallback: the largest amount with cents anywhere on the check.
  double? largest;
  for (final line in cleaned) {
    for (final match in _moneyNoSpaceRegExp.allMatches(line)) {
      final raw = match.group(0)!;
      if (!_hasCents.hasMatch(raw)) continue;
      final value = _parseMoney(raw);
      if (value != null && (largest == null || value > largest)) {
        largest = value;
      }
    }
  }
  return largest;
}

/// Returns the last parseable monetary number in [line], or `null`.
double? _lastNumberIn(String line) {
  double? last;
  for (final match in _moneyRegExp.allMatches(line)) {
    final value = _parseMoney(match.group(0)!);
    if (value != null) last = value;
  }
  return last;
}

/// Normalizes a raw monetary token into a [double].
///
/// Handles `1,234.56`, `1.234,56`, `1 234,56`, `1234.56` and plain integers.
/// When both `.` and `,` appear the last one is the decimal separator; a lone
/// `,`/`.` with exactly two trailing digits is decimal, otherwise it is a
/// thousands separator.
double? _parseMoney(String raw) {
  var s = raw.replaceAll(' ', '');
  if (s.isEmpty) return null;

  final hasDot = s.contains('.');
  final hasComma = s.contains(',');

  if (hasDot && hasComma) {
    // The separator that appears last is the decimal point.
    final decimalIsComma = s.lastIndexOf(',') > s.lastIndexOf('.');
    if (decimalIsComma) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (hasComma) {
    s = _normalizeSingleSeparator(s, ',');
  } else if (hasDot) {
    s = _normalizeSingleSeparator(s, '.');
  }

  return double.tryParse(s);
}

/// Resolves a single repeated [sep]: decimal only when it appears once with
/// exactly two trailing digits, otherwise treated as a thousands separator.
String _normalizeSingleSeparator(String s, String sep) {
  final parts = s.split(sep);
  final isDecimal = parts.length == 2 && parts.last.length == 2;
  if (isDecimal) {
    return '${parts.first}.${parts.last}';
  }
  return s.replaceAll(sep, '');
}
