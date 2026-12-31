/// What scanning a receipt saves with the record besides its amount.
enum ScanSave {
  /// The amount only.
  amount,

  /// The receipt's text, laid out in the description.
  text,

  /// The photo.
  photo,

  /// Text and photo.
  both;

  static ScanSave? fromName(String? name) =>
      values.where((v) => v.name == name).firstOrNull;

  bool get savesText => this == text || this == both;
  bool get savesPhoto => this == photo || this == both;
}
