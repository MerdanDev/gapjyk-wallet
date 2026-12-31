# Receipt scanning

Load this when touching receipt scanning, its models or their native libraries.

## Flow
`ReceiptScannerService` picks a photo → `receipt_image.dart` → an engine → `receipt_parser.dart`
(total, Markdown). The parser needs label and amount on one line, columns 2+ spaces apart.

- **PP-OCRv5** (`PaddleReceiptReader`): a finder model marks lines of text, a reading model reads
  each, `joinRows` puts level pieces on one line. Wants `straightenReceiptPhoto`: thickening the
  strokes makes it read *worse*.
- **Tesseract** (`rus+eng`, psm 6): wants `cleanReceiptPhoto` (even light, thicker strokes). Runs when
  the build has no PP-OCR models, or when PP-OCR throws or finds nothing. Its iOS plugin ignores
  `psm` and the other args, so columns come out worse there.

## Models
`assets/ocr/`, from PaddlePaddle on Hugging Face (Apache-2.0): `PP-OCRv5_mobile_det_onnx` and
`eslav_PP-OCRv5_mobile_rec_onnx`; the `.txt` is that model's `character_dict`, one per line, in order.
`eslav` lacks ž, ň, ş. The plugin caches models in the temp folder **by file name**: a new model
needs a new name, or phones keep the old one.

## Measured (two receipts, two copies of each; a guide, not proof)
| | words | numbers |
|---|---|---|
| Tesseract | 48% | 52% |
| Full-size Tesseract models (5x slower) | 52% | 57% |
| PP-OCRv5, this code | 81% | 92% |

On a mid-range phone a PP-OCR scan takes about 9 s in a profile build, a third of it image work.

## Turning it on in production
- Drop the `flavors:` limit in `pubspec.yaml` and `PaddleReceiptReader.isAvailable`'s flavor check.
- Try a **release** build first: R8 runs only there (`proguard-rules.pro` keeps `ai.onnxruntime`).
- The native library already ships in every flavor. **Don't exclude it from production**: the
  plugin loads it as the app starts, so without it the app crashes.
- The plugin needs iOS 16, hence the Podfile and Xcode minimum.
