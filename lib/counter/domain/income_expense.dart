import 'package:equatable/equatable.dart';
import 'package:wallet/core/money.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/csv_codec.dart';

class IncomeExpense extends Equatable {
  //<editor-fold desc="Data Methods">
  const IncomeExpense({
    required this.uuid,
    required this.amountCents,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.categoryUuid,
    this.editedAt,
    this.receiptImage,
  });

  /// Reads both the current shape (`categoryUuid`) and the legacy one, where
  /// each entry embedded a full copy of its category under `category` (see
  /// [embeddedCategoryOf] for recovering that copy).
  factory IncomeExpense.fromMap(Map<String, dynamic> map) {
    final category = embeddedCategoryOf(map);
    return IncomeExpense(
      uuid: map['uuid'] as String,
      // Stored as decimal units. num, not double: a whole amount written by
      // hand (or by any encoder that drops ".0") decodes as an int.
      amountCents: toCents(map['amount'] as num),
      // `title` was removed; fold any legacy value into the description so no
      // user-entered text is lost when older data is read.
      description: _foldTitle(
        map['title'] as String?,
        map['description'] as String?,
        category?.name,
      ),
      categoryUuid: map['categoryUuid'] as String? ?? category?.uuid,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
      editedAt: map['editedAt'] == null
          ? null
          : DateTime.parse(map['editedAt'] as String),
      receiptImage: map['receiptImage'] as String?,
    );
  }

  /// Reads a line of the legacy CSV backup. A 13-column line carries the
  /// entry's category inline (see [embeddedCategoryOfRow]).
  factory IncomeExpense.fromList(List<String> data) {
    final category = embeddedCategoryOfRow(data);
    return IncomeExpense(
      uuid: data[0],
      amountCents: toCents(double.parse(data[1])),
      // index 2 is the legacy `title` column, kept for positional
      // compatibility; fold it into the description on import.
      description: _foldTitle(
        data[2].isNotEmpty ? csvDecodeField(data[2]) : null,
        data[3].isNotEmpty ? csvDecodeField(data[3]) : null,
        category?.name,
      ),
      updatedAt: DateTime.parse(data[4]),
      createdAt: DateTime.parse(data[5]),
      categoryUuid: category?.uuid,
    );
  }

  /// The category copy a legacy JSON entry embedded, or null. Entries now
  /// store only [categoryUuid]; older data is read through this so its
  /// categories can be kept as real category records.
  static CounterCategory? embeddedCategoryOf(Map<String, dynamic> map) {
    final raw = map['category'];
    return raw is Map<String, dynamic> ? CounterCategory.fromMap(raw) : null;
  }

  /// The category columns of a legacy CSV backup line, or null.
  static CounterCategory? embeddedCategoryOfRow(List<String> data) =>
      data.length == 13 ? CounterCategory.fromList(data.sublist(6)) : null;

  /// Merges a legacy [title] into [description]. Drops the title when it is
  /// empty or merely echoes the category name; otherwise prepends it so its
  /// content survives. Idempotent: re-reading already-migrated data is a no-op
  /// because the title source is always null by then.
  ///
  /// A space (not a newline) joins the two so the result stays on one line —
  /// important because CSV backups are parsed line by line.
  static String? _foldTitle(
    String? title,
    String? description,
    String? categoryName,
  ) {
    final t = title?.trim();
    if (t == null || t.isEmpty || t == categoryName) {
      return description;
    }
    if (description == null || description.isEmpty) {
      return t;
    }
    return '$t $description';
  }
  //</editor-fold>

  final String uuid;

  /// Whole cents: negative for an expense, positive for an income.
  final int amountCents;
  final String? description;

  /// The entry's category, by uuid. The category itself lives only in the
  /// category list (`CounterCategoryCubit.byUuid`), so a rename or recolour
  /// never has to touch the entries.
  final String? categoryUuid;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When the transaction happened: the user-picked time shown in the list,
  /// stored as [updatedAt]. Every date filter, grouping and sort keys off this,
  /// never [createdAt] (the moment the row was entered).
  DateTime get occurredAt => updatedAt;

  /// When the row was last added or edited (wall-clock, never user-picked).
  /// Null for data saved before it was recorded.
  final DateTime? editedAt;

  /// File name of the attached receipt photo (see `ReceiptImageStore`).
  final String? receiptImage;

  /// The best known time of the last edit, which decides a backup merge. Not
  /// [updatedAt]: that is the transaction's picked date, so merging by it let
  /// a later-dated stale copy beat a fresh edit. Older rows fall back to
  /// [createdAt], also a real clock time.
  DateTime get lastEditAt => editedAt ?? createdAt;

  /// Every field takes part in equality. CounterState compares its list by
  /// element equality and Bloc drops a state equal to the current one, so a
  /// narrower set (it used to be uuid + updatedAt) silently swallowed edits to
  /// amount, description or category whenever the time was unchanged.
  @override
  List<Object?> get props => [
        uuid,
        amountCents,
        description,
        categoryUuid,
        createdAt,
        updatedAt,
        editedAt,
        receiptImage,
      ];

  //<editor-fold desc="Data Methods">
  @override
  String toString() {
    return 'IncomeExpense( '
        "uuid: '$uuid', "
        'amountCents: $amountCents, '
        "description: '$description', "
        "categoryUuid: '$categoryUuid', "
        "createdAt: DateTime.parse('$createdAt'), "
        "updatedAt: DateTime.parse('$updatedAt'), "
        'editedAt: $editedAt, '
        'receiptImage: $receiptImage, '
        ')';
  }

  IncomeExpense copyWith({
    String? uuid,
    int? amountCents,
    String? description,
    String? categoryUuid,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? editedAt,
    String? receiptImage,
  }) {
    return IncomeExpense(
      uuid: uuid ?? this.uuid,
      amountCents: amountCents ?? this.amountCents,
      description: description ?? this.description,
      categoryUuid: categoryUuid ?? this.categoryUuid,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      editedAt: editedAt ?? this.editedAt,
      receiptImage: receiptImage ?? this.receiptImage,
    );
  }

  /// The six base columns of a legacy CSV line. The app no longer writes
  /// CSV; a full legacy line also appends `CounterCategory.toListString`.
  List<String> toListString() {
    return [
      uuid,
      centsToUnits(amountCents).toString(),
      // legacy `title` column kept empty for positional CSV compatibility
      '',
      if (description != null) csvEncodeField(description!) else '',
      updatedAt.toString(),
      createdAt.toString(),
    ];
  }

  Map<String, dynamic> toMap() {
    return {
      'uuid': uuid,
      // Decimal units, as every version has written it.
      'amount': centsToUnits(amountCents),
      'description': description,
      'categoryUuid': categoryUuid,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'editedAt': editedAt?.toIso8601String(),
      'receiptImage': receiptImage,
    };
  }
  //</editor-fold>
}
