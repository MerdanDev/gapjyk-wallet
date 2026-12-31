import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/counter/domain/receipt_parser.dart';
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
/// Uses Tesseract with `rus+eng`. (ML Kit is out: it can't read Cyrillic.) The
/// photo clean-up (`receipt_image.dart`) and text parsing
/// (`receipt_parser.dart`) are pure functions so they stay unit-testable.
class ReceiptScannerService {
  ReceiptScannerService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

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
    final pagePath = '${(await getTemporaryDirectory()).path}/receipt_ocr.png';
    // Heavy pure-Dart work, kept off the UI thread. (Tesseract runs on its own
    // native background thread.)
    final photo = await Isolate.run(() => _prepare(path, pagePath));
    final text = await FlutterTesseractOcr.extractText(
      photo == null ? path : pagePath,
      language: _language,
      args: _args,
    );
    final total = parseTotalFromLines(text.split('\n'));
    return ReceiptScanResult(
      fullText: text.trim(),
      amountCents: total == null ? null : toCents(total),
      photo: photo ?? await File(path).readAsBytes(),
    );
  }
}

/// Writes the page of the photo at [path] that Tesseract reads best to
/// [pagePath], and returns the photo as a JPEG to keep. Null, writing nothing,
/// when the image can't be decoded.
Uint8List? _prepare(String path, String pagePath) {
  final decoded = img.decodeImage(File(path).readAsBytesSync());
  if (decoded == null) return null;
  final photo = prepareForOcr(decoded);
  File(pagePath).writeAsBytesSync(img.encodePng(cleanReceiptPhoto(photo)));
  return img.encodeJpg(
    prepareForOcr(photo, maxShort: 1080, maxLong: 3000),
    quality: 80,
  );
}
