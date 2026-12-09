import 'package:equatable/equatable.dart';
import 'package:wallet/counter/domain/csv_codec.dart';
import 'package:wallet/counter/domain/default_categories.dart';

enum CategoryType {
  income,
  expense;

  static CategoryType fromString(String value) {
    if (value == 'income') {
      return income;
    } else {
      return expense;
    }
  }
}

class CounterCategory extends Equatable {
  //<editor-fold desc="Data Methods">
  const CounterCategory({
    required this.uuid,
    required this.name,
    required this.type,
    required this.createdAt,
    required this.updatedAt,
    this.colorCode,
    this.iconCode,
    this.nameKey,
    this.parentUuid,
    this.archived = false,
  });
  factory CounterCategory.fromMap(Map<String, dynamic> map) {
    final name = map['name'] as String;
    return CounterCategory(
      uuid: map['uuid'] as String,
      name: name,
      // Data saved before keys existed has none: recognise an untouched
      // default by its English name.
      nameKey: map.containsKey('nameKey')
          ? map['nameKey'] as String?
          : defaultCategoryKeyFor(name),
      type: CategoryType.fromString(map['type'] as String),
      colorCode: map['colorCode'] as int?,
      iconCode: map['iconCode'] as int?,
      parentUuid: map['parentUuid'] as String?,
      archived: map['archived'] as bool? ?? false,
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
    );
  }

  factory CounterCategory.fromList(List<String> data) {
    final name = csvDecodeField(data[1]);
    return CounterCategory(
      uuid: data[0],
      name: name,
      nameKey: defaultCategoryKeyFor(name),
      type: CategoryType.fromString(data[2]),
      iconCode: int.tryParse(data[3]),
      colorCode: int.tryParse(data[4]),
      updatedAt: DateTime.parse(data[5]),
      createdAt: DateTime.parse(data[6]),
    );
  }
  //</editor-fold>

  final String uuid;

  /// The stored name: the user's text, or the English default.
  final String name;

  /// Identifies an unedited default category (see [kDefaultCategoryKeys]) so
  /// it is shown in the user's language; null once the user renames it. Show
  /// a category through `displayName`, not [name].
  final String? nameKey;
  final CategoryType type;
  final int? colorCode;
  final int? iconCode;

  /// The category this one is a subcategory of, or null for a top-level
  /// one. One level deep: a parent is always top-level and of the same type.
  final String? parentUuid;

  /// Hidden from the pickers but kept, so its entries keep their label. A
  /// subcategory of an archived parent counts as archived too (see
  /// `CounterCategoryCubit.isArchived`).
  final bool archived;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isSubcategory => parentUuid != null;

  /// Every field takes part in equality, so a renamed or recoloured category
  /// makes the transactions embedding it compare unequal and the UI rebuilds.
  /// To match "the same category" across edits, compare [uuid] instead.
  @override
  List<Object?> get props => [
        uuid,
        name,
        nameKey,
        type,
        colorCode,
        iconCode,
        parentUuid,
        archived,
        createdAt,
        updatedAt,
      ];

  //<editor-fold desc="Data Methods">
  @override
  String toString() {
    return 'CounterCategory( '
        "uuid: '$uuid', "
        "name: '$name', "
        'nameKey: $nameKey, '
        'type: $type, '
        'colorCode: $colorCode, '
        'iconCode: $iconCode, '
        'parentUuid: $parentUuid, '
        'archived: $archived, '
        "createdAt: DateTime.parse('$createdAt'), "
        "updatedAt: DateTime.parse('$updatedAt'), "
        ')';
  }

  CounterCategory copyWith({
    String? uuid,
    String? name,
    CategoryType? type,
    int? colorCode,
    int? iconCode,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? nameKey,
    bool clearNameKey = false,
    String? parentUuid,
    bool clearParent = false,
    bool? archived,
  }) {
    return CounterCategory(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      nameKey: clearNameKey ? null : nameKey ?? this.nameKey,
      type: type ?? this.type,
      colorCode: colorCode ?? this.colorCode,
      iconCode: iconCode ?? this.iconCode,
      parentUuid: clearParent ? null : parentUuid ?? this.parentUuid,
      archived: archived ?? this.archived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  List<String> toListString() {
    return [
      uuid,
      csvEncodeField(name),
      type.name,
      iconCode?.toString() ?? '',
      colorCode?.toString() ?? '',
      updatedAt.toString(),
      createdAt.toString(),
    ];
  }

  Map<String, dynamic> toMap() {
    return {
      'uuid': uuid,
      'name': name,
      'nameKey': nameKey,
      'type': type.name,
      'colorCode': colorCode,
      'iconCode': iconCode,
      'parentUuid': parentUuid,
      'archived': archived,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
  //</editor-fold>
}
