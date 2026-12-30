import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/counter/domain/receipt_parser.dart';
import 'package:wallet/counter/infrastructure/paddle_receipt_reader.dart';
import 'package:wallet/counter/infrastructure/receipt_image.dart';

/// Outcome of scanning a payment check.
///
/// [amountCents] is the detected grand total in cents (`null` when none could
/// be parsed — the user then types it manually).
class ReceiptScanResult {
  const ReceiptScanResult({
    required this.fullText,
    this.amountCents,
    this.photo,
  });

  final int? amountCents;

  /// Everything recognized on the check, as OCR returned it.
  final String fullText;

  /// The photo as a JPEG sized for keeping with the record.
  final Uint8List? photo;

  /// [fullText] laid out for the record's description.
  String get markdown => receiptToMarkdown(fullText);
}

/// Captures a receipt image and reads it on the device, with no network.
///
/// Builds that carry PP-OCRv5 use it ([PaddleReceiptReader]); the rest, and
/// any scan it fails on, use Tesseract with `rus+eng`. (ML Kit is out: it
/// can't read Cyrillic.) The photo clean-up (`receipt_image.dart`) and text
/// parsing (`receipt_parser.dart`) are pure functions so they stay
/// unit-testable.
class ReceiptScannerService {
  ReceiptScannerService({
    ImagePicker? picker,
    Future<String> Function(img.Image page)? paddle,
    Future<String> Function(String path)? tesseract,
  })  : _picker = picker ?? ImagePicker(),
        _paddle = paddle ??
            (PaddleReceiptReader.isAvailable
                ? PaddleReceiptReader().read
                : null),
        _tesseract = tesseract ?? _readWithTesseract;

  final ImagePicker _picker;
  final Future<String> Function(img.Image page)? _paddle;
  final Future<String> Function(String path) _tesseract;

  /// Languages passed to Tesseract; order is a preference hint.
  static const _language = 'rus+eng';

  /// Tesseract engine args. `psm: 6` reads the page as one block of text, so a
  /// label and the amount far to its right stay on one line; preserving
  /// interword spaces keeps the columns apart. The iOS plugin ignores both.
  static const _args = <String, String>{
    'psm': '6',
    'preserve_interword_spaces': '1',
  };

  /// Picks an image from [source], cleans it up, runs OCR, and parses the
  /// total.
  ///
  /// Returns `null` if the user dismisses the picker. Throws if OCR fails; the
  /// caller is expected to surface that to the user.
  Future<ReceiptScanResult?> scan(ImageSource source) async {
    // Let the platform downscale: a 50MP photo decoded at full size in Dart
    // costs hundreds of MB. The height limit is generous because the scale is
    // set by the tighter one: 2000 left a long receipt too narrow to read.
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 2400,
      maxHeight: 4000,
    );
    if (file == null) return null;

    final path = file.path;
    // Heavy pure-Dart work, kept off the UI thread. (Both engines run on
    // native background threads.)
    final prepared = await Isolate.run(() => _prepare(path));
    final text = await readText(path, prepared?.page);
    final total = parseTotalFromLines(text.split('\n'));
    return ReceiptScanResult(
      fullText: text.trim(),
      amountCents: total == null ? null : toCents(total),
      photo: prepared?.photo ?? await File(path).readAsBytes(),
    );
  }

  /// The text in the photo at [path], whose straightened [page] is null when
  /// it couldn't be decoded.
  @visibleForTesting
  Future<String> readText(String path, img.Image? page) async {
    if (page != null && _paddle != null) {
      try {
        final text = await _paddle(page);
        if (text.trim().isNotEmpty) return text;
        debugPrint('PP-OCR found no text; trying Tesseract');
      } on Object catch (e) {
        // An Error too: whatever went wrong, the other engine may still work.
        debugPrint('PP-OCR failed; trying Tesseract: $e');
      }
    }
    return _tesseract(path);
  }
}

Future<String> _readWithTesseract(String path) async {
  final pagePath = '${(await getTemporaryDirectory()).path}/receipt_ocr.png';
  final cleaned = await Isolate.run(() => _writeCleanPage(path, pagePath));
  return FlutterTesseractOcr.extractText(
    cleaned ? pagePath : path,
    language: ReceiptScannerService._language,
    args: ReceiptScannerService._args,
  );
}

/// Writes the page of the photo at [inPath] that Tesseract reads best to
/// [pagePath]. False, writing nothing, when the image can't be decoded.
bool _writeCleanPage(String inPath, String pagePath) {
  final decoded = img.decodeImage(File(inPath).readAsBytesSync());
  if (decoded == null) return false;
  final page = cleanReceiptPhoto(prepareForOcr(decoded));
  File(pagePath).writeAsBytesSync(img.encodePng(page));
  return true;
}

/// The photo at [path] straightened for PP-OCR, and as a JPEG to keep. Null
/// when the image can't be decoded.
({img.Image page, Uint8List photo})? _prepare(String path) {
  final decoded = img.decodeImage(File(path).readAsBytesSync());
  if (decoded == null) return null;
  final photo = prepareForOcr(decoded);
  return (
    page: straightenReceiptPhoto(photo),
    photo: img.encodeJpg(
      prepareForOcr(photo, maxShort: 1080, maxLong: 3000),
      quality: 80,
    ),
  );
}
