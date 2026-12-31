# Receipt scanning

Load this when touching receipt scanning.

## Flow
`ReceiptScannerService` picks a photo → `cleanReceiptPhoto` (`receipt_image.dart`: straighten, even
the light, thicken strokes) → Tesseract (`rus+eng`, psm 6) → `receipt_parser.dart` (total, Markdown).
The parser needs label and amount on one line, columns 2+ spaces apart. The iOS Tesseract plugin
ignores `psm` and the other args, so columns come out worse there.

## Measured (two receipts, two copies of each; a guide, not proof)
| | words | numbers |
|---|---|---|
| Tesseract | 48% | 52% |
| Full-size Tesseract models (5x slower) | 52% | 57% |
| PP-OCRv5 (removed) | 81% | 92% |

## PP-OCRv5, removed before 2.7.0
It ran in development builds only, yet its ONNX Runtime added about 29 MB per ABI to every flavor,
and its 13 MB of models made the repo too big to push over a slow connection. The code is on the
local branch `backup/pp-ocr-reader` (never pushed). To bring it back:
- Restore `paddle_receipt_reader.dart`, its test and `straightenReceiptPhoto`: thickening the strokes
  makes it read *worse*. A scan took about 9 s on a mid-range phone.
- Models (PaddlePaddle on Hugging Face, Apache-2.0): `PP-OCRv5_mobile_det_onnx` and
  `eslav_PP-OCRv5_mobile_rec_onnx`, with its `character_dict` in order. `eslav` lacks ž, ň, ş.
- Keep `ai.onnxruntime` in R8 (`proguard-rules.pro`), and don't strip the library from one flavor: the
  plugin loads it as the app starts. It needs iOS 16, which is still the minimum set in Xcode.
