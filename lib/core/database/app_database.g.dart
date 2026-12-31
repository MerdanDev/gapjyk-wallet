// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $EntriesTable extends Entries with TableInfo<$EntriesTable, EntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _amountCentsMeta =
      const VerificationMeta('amountCents');
  @override
  late final GeneratedColumn<int> amountCents = GeneratedColumn<int>(
      'amount_cents', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _categoryUuidMeta =
      const VerificationMeta('categoryUuid');
  @override
  late final GeneratedColumn<String> categoryUuid = GeneratedColumn<String>(
      'category_uuid', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
      'created_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _editedAtMeta =
      const VerificationMeta('editedAt');
  @override
  late final GeneratedColumn<String> editedAt = GeneratedColumn<String>(
      'edited_at', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _receiptImageMeta =
      const VerificationMeta('receiptImage');
  @override
  late final GeneratedColumn<String> receiptImage = GeneratedColumn<String>(
      'receipt_image', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _positionMeta =
      const VerificationMeta('position');
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
      'position', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        uuid,
        amountCents,
        description,
        categoryUuid,
        createdAt,
        updatedAt,
        editedAt,
        receiptImage,
        position
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entries';
  @override
  VerificationContext validateIntegrity(Insertable<EntryRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('amount_cents')) {
      context.handle(
          _amountCentsMeta,
          amountCents.isAcceptableOrUnknown(
              data['amount_cents']!, _amountCentsMeta));
    } else if (isInserting) {
      context.missing(_amountCentsMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('category_uuid')) {
      context.handle(
          _categoryUuidMeta,
          categoryUuid.isAcceptableOrUnknown(
              data['category_uuid']!, _categoryUuidMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('edited_at')) {
      context.handle(_editedAtMeta,
          editedAt.isAcceptableOrUnknown(data['edited_at']!, _editedAtMeta));
    }
    if (data.containsKey('receipt_image')) {
      context.handle(
          _receiptImageMeta,
          receiptImage.isAcceptableOrUnknown(
              data['receipt_image']!, _receiptImageMeta));
    }
    if (data.containsKey('position')) {
      context.handle(_positionMeta,
          position.isAcceptableOrUnknown(data['position']!, _positionMeta));
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  EntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntryRow(
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid'])!,
      amountCents: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}amount_cents'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description']),
      categoryUuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}category_uuid']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}updated_at'])!,
      editedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}edited_at']),
      receiptImage: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}receipt_image']),
      position: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}position'])!,
    );
  }

  @override
  $EntriesTable createAlias(String alias) {
    return $EntriesTable(attachedDatabase, alias);
  }
}

class EntryRow extends DataClass implements Insertable<EntryRow> {
  final String uuid;

  /// Whole cents (schema v2; v1 stored decimal units in a REAL `amount`).
  final int amountCents;
  final String? description;
  final String? categoryUuid;
  final String createdAt;

  /// The user-picked transaction time (`IncomeExpense.occurredAt`).
  final String updatedAt;
  final String? editedAt;

  /// File name of the receipt photo (schema v5).
  final String? receiptImage;

  /// Order in the app's list, which breaks ties between equal times.
  final int position;
  const EntryRow(
      {required this.uuid,
      required this.amountCents,
      this.description,
      this.categoryUuid,
      required this.createdAt,
      required this.updatedAt,
      this.editedAt,
      this.receiptImage,
      required this.position});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['amount_cents'] = Variable<int>(amountCents);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || categoryUuid != null) {
      map['category_uuid'] = Variable<String>(categoryUuid);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || editedAt != null) {
      map['edited_at'] = Variable<String>(editedAt);
    }
    if (!nullToAbsent || receiptImage != null) {
      map['receipt_image'] = Variable<String>(receiptImage);
    }
    map['position'] = Variable<int>(position);
    return map;
  }

  EntriesCompanion toCompanion(bool nullToAbsent) {
    return EntriesCompanion(
      uuid: Value(uuid),
      amountCents: Value(amountCents),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      categoryUuid: categoryUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryUuid),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      editedAt: editedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(editedAt),
      receiptImage: receiptImage == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptImage),
      position: Value(position),
    );
  }

  factory EntryRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntryRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      amountCents: serializer.fromJson<int>(json['amountCents']),
      description: serializer.fromJson<String?>(json['description']),
      categoryUuid: serializer.fromJson<String?>(json['categoryUuid']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      editedAt: serializer.fromJson<String?>(json['editedAt']),
      receiptImage: serializer.fromJson<String?>(json['receiptImage']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'amountCents': serializer.toJson<int>(amountCents),
      'description': serializer.toJson<String?>(description),
      'categoryUuid': serializer.toJson<String?>(categoryUuid),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'editedAt': serializer.toJson<String?>(editedAt),
      'receiptImage': serializer.toJson<String?>(receiptImage),
      'position': serializer.toJson<int>(position),
    };
  }

  EntryRow copyWith(
          {String? uuid,
          int? amountCents,
          Value<String?> description = const Value.absent(),
          Value<String?> categoryUuid = const Value.absent(),
          String? createdAt,
          String? updatedAt,
          Value<String?> editedAt = const Value.absent(),
          Value<String?> receiptImage = const Value.absent(),
          int? position}) =>
      EntryRow(
        uuid: uuid ?? this.uuid,
        amountCents: amountCents ?? this.amountCents,
        description: description.present ? description.value : this.description,
        categoryUuid:
            categoryUuid.present ? categoryUuid.value : this.categoryUuid,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        editedAt: editedAt.present ? editedAt.value : this.editedAt,
        receiptImage:
            receiptImage.present ? receiptImage.value : this.receiptImage,
        position: position ?? this.position,
      );
  EntryRow copyWithCompanion(EntriesCompanion data) {
    return EntryRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      amountCents:
          data.amountCents.present ? data.amountCents.value : this.amountCents,
      description:
          data.description.present ? data.description.value : this.description,
      categoryUuid: data.categoryUuid.present
          ? data.categoryUuid.value
          : this.categoryUuid,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      editedAt: data.editedAt.present ? data.editedAt.value : this.editedAt,
      receiptImage: data.receiptImage.present
          ? data.receiptImage.value
          : this.receiptImage,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntryRow(')
          ..write('uuid: $uuid, ')
          ..write('amountCents: $amountCents, ')
          ..write('description: $description, ')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('editedAt: $editedAt, ')
          ..write('receiptImage: $receiptImage, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uuid, amountCents, description, categoryUuid,
      createdAt, updatedAt, editedAt, receiptImage, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntryRow &&
          other.uuid == this.uuid &&
          other.amountCents == this.amountCents &&
          other.description == this.description &&
          other.categoryUuid == this.categoryUuid &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.editedAt == this.editedAt &&
          other.receiptImage == this.receiptImage &&
          other.position == this.position);
}

class EntriesCompanion extends UpdateCompanion<EntryRow> {
  final Value<String> uuid;
  final Value<int> amountCents;
  final Value<String?> description;
  final Value<String?> categoryUuid;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> editedAt;
  final Value<String?> receiptImage;
  final Value<int> position;
  final Value<int> rowid;
  const EntriesCompanion({
    this.uuid = const Value.absent(),
    this.amountCents = const Value.absent(),
    this.description = const Value.absent(),
    this.categoryUuid = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.editedAt = const Value.absent(),
    this.receiptImage = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntriesCompanion.insert({
    required String uuid,
    required int amountCents,
    this.description = const Value.absent(),
    this.categoryUuid = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.editedAt = const Value.absent(),
    this.receiptImage = const Value.absent(),
    required int position,
    this.rowid = const Value.absent(),
  })  : uuid = Value(uuid),
        amountCents = Value(amountCents),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt),
        position = Value(position);
  static Insertable<EntryRow> custom({
    Expression<String>? uuid,
    Expression<int>? amountCents,
    Expression<String>? description,
    Expression<String>? categoryUuid,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? editedAt,
    Expression<String>? receiptImage,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (amountCents != null) 'amount_cents': amountCents,
      if (description != null) 'description': description,
      if (categoryUuid != null) 'category_uuid': categoryUuid,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (editedAt != null) 'edited_at': editedAt,
      if (receiptImage != null) 'receipt_image': receiptImage,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntriesCompanion copyWith(
      {Value<String>? uuid,
      Value<int>? amountCents,
      Value<String?>? description,
      Value<String?>? categoryUuid,
      Value<String>? createdAt,
      Value<String>? updatedAt,
      Value<String?>? editedAt,
      Value<String?>? receiptImage,
      Value<int>? position,
      Value<int>? rowid}) {
    return EntriesCompanion(
      uuid: uuid ?? this.uuid,
      amountCents: amountCents ?? this.amountCents,
      description: description ?? this.description,
      categoryUuid: categoryUuid ?? this.categoryUuid,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      editedAt: editedAt ?? this.editedAt,
      receiptImage: receiptImage ?? this.receiptImage,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (amountCents.present) {
      map['amount_cents'] = Variable<int>(amountCents.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (categoryUuid.present) {
      map['category_uuid'] = Variable<String>(categoryUuid.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (editedAt.present) {
      map['edited_at'] = Variable<String>(editedAt.value);
    }
    if (receiptImage.present) {
      map['receipt_image'] = Variable<String>(receiptImage.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('amountCents: $amountCents, ')
          ..write('description: $description, ')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('editedAt: $editedAt, ')
          ..write('receiptImage: $receiptImage, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, CategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameKeyMeta =
      const VerificationMeta('nameKey');
  @override
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
      'name_key', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
      'type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _colorCodeMeta =
      const VerificationMeta('colorCode');
  @override
  late final GeneratedColumn<int> colorCode = GeneratedColumn<int>(
      'color_code', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _iconCodeMeta =
      const VerificationMeta('iconCode');
  @override
  late final GeneratedColumn<int> iconCode = GeneratedColumn<int>(
      'icon_code', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _parentUuidMeta =
      const VerificationMeta('parentUuid');
  @override
  late final GeneratedColumn<String> parentUuid = GeneratedColumn<String>(
      'parent_uuid', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _archivedMeta =
      const VerificationMeta('archived');
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
      'archived', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("archived" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
      'created_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _positionMeta =
      const VerificationMeta('position');
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
      'position', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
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
        position
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(Insertable<CategoryRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(_nameKeyMeta,
          nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta));
    }
    if (data.containsKey('type')) {
      context.handle(
          _typeMeta, type.isAcceptableOrUnknown(data['type']!, _typeMeta));
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('color_code')) {
      context.handle(_colorCodeMeta,
          colorCode.isAcceptableOrUnknown(data['color_code']!, _colorCodeMeta));
    }
    if (data.containsKey('icon_code')) {
      context.handle(_iconCodeMeta,
          iconCode.isAcceptableOrUnknown(data['icon_code']!, _iconCodeMeta));
    }
    if (data.containsKey('parent_uuid')) {
      context.handle(
          _parentUuidMeta,
          parentUuid.isAcceptableOrUnknown(
              data['parent_uuid']!, _parentUuidMeta));
    }
    if (data.containsKey('archived')) {
      context.handle(_archivedMeta,
          archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('position')) {
      context.handle(_positionMeta,
          position.isAcceptableOrUnknown(data['position']!, _positionMeta));
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  CategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CategoryRow(
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      nameKey: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name_key']),
      type: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}type'])!,
      colorCode: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color_code']),
      iconCode: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}icon_code']),
      parentUuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}parent_uuid']),
      archived: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}archived'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}updated_at'])!,
      position: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}position'])!,
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class CategoryRow extends DataClass implements Insertable<CategoryRow> {
  final String uuid;
  final String name;
  final String? nameKey;
  final String type;
  final int? colorCode;
  final int? iconCode;

  /// The parent of a subcategory (schema v4).
  final String? parentUuid;

  /// Schema v4.
  final bool archived;
  final String createdAt;
  final String updatedAt;

  /// List order, which the user sets by dragging.
  final int position;
  const CategoryRow(
      {required this.uuid,
      required this.name,
      this.nameKey,
      required this.type,
      this.colorCode,
      this.iconCode,
      this.parentUuid,
      required this.archived,
      required this.createdAt,
      required this.updatedAt,
      required this.position});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || nameKey != null) {
      map['name_key'] = Variable<String>(nameKey);
    }
    map['type'] = Variable<String>(type);
    if (!nullToAbsent || colorCode != null) {
      map['color_code'] = Variable<int>(colorCode);
    }
    if (!nullToAbsent || iconCode != null) {
      map['icon_code'] = Variable<int>(iconCode);
    }
    if (!nullToAbsent || parentUuid != null) {
      map['parent_uuid'] = Variable<String>(parentUuid);
    }
    map['archived'] = Variable<bool>(archived);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    map['position'] = Variable<int>(position);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      uuid: Value(uuid),
      name: Value(name),
      nameKey: nameKey == null && nullToAbsent
          ? const Value.absent()
          : Value(nameKey),
      type: Value(type),
      colorCode: colorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(colorCode),
      iconCode: iconCode == null && nullToAbsent
          ? const Value.absent()
          : Value(iconCode),
      parentUuid: parentUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(parentUuid),
      archived: Value(archived),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      position: Value(position),
    );
  }

  factory CategoryRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CategoryRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String?>(json['nameKey']),
      type: serializer.fromJson<String>(json['type']),
      colorCode: serializer.fromJson<int?>(json['colorCode']),
      iconCode: serializer.fromJson<int?>(json['iconCode']),
      parentUuid: serializer.fromJson<String?>(json['parentUuid']),
      archived: serializer.fromJson<bool>(json['archived']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'name': serializer.toJson<String>(name),
      'nameKey': serializer.toJson<String?>(nameKey),
      'type': serializer.toJson<String>(type),
      'colorCode': serializer.toJson<int?>(colorCode),
      'iconCode': serializer.toJson<int?>(iconCode),
      'parentUuid': serializer.toJson<String?>(parentUuid),
      'archived': serializer.toJson<bool>(archived),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'position': serializer.toJson<int>(position),
    };
  }

  CategoryRow copyWith(
          {String? uuid,
          String? name,
          Value<String?> nameKey = const Value.absent(),
          String? type,
          Value<int?> colorCode = const Value.absent(),
          Value<int?> iconCode = const Value.absent(),
          Value<String?> parentUuid = const Value.absent(),
          bool? archived,
          String? createdAt,
          String? updatedAt,
          int? position}) =>
      CategoryRow(
        uuid: uuid ?? this.uuid,
        name: name ?? this.name,
        nameKey: nameKey.present ? nameKey.value : this.nameKey,
        type: type ?? this.type,
        colorCode: colorCode.present ? colorCode.value : this.colorCode,
        iconCode: iconCode.present ? iconCode.value : this.iconCode,
        parentUuid: parentUuid.present ? parentUuid.value : this.parentUuid,
        archived: archived ?? this.archived,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        position: position ?? this.position,
      );
  CategoryRow copyWithCompanion(CategoriesCompanion data) {
    return CategoryRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      type: data.type.present ? data.type.value : this.type,
      colorCode: data.colorCode.present ? data.colorCode.value : this.colorCode,
      iconCode: data.iconCode.present ? data.iconCode.value : this.iconCode,
      parentUuid:
          data.parentUuid.present ? data.parentUuid.value : this.parentUuid,
      archived: data.archived.present ? data.archived.value : this.archived,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CategoryRow(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('type: $type, ')
          ..write('colorCode: $colorCode, ')
          ..write('iconCode: $iconCode, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('archived: $archived, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uuid, name, nameKey, type, colorCode,
      iconCode, parentUuid, archived, createdAt, updatedAt, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CategoryRow &&
          other.uuid == this.uuid &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.type == this.type &&
          other.colorCode == this.colorCode &&
          other.iconCode == this.iconCode &&
          other.parentUuid == this.parentUuid &&
          other.archived == this.archived &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.position == this.position);
}

class CategoriesCompanion extends UpdateCompanion<CategoryRow> {
  final Value<String> uuid;
  final Value<String> name;
  final Value<String?> nameKey;
  final Value<String> type;
  final Value<int?> colorCode;
  final Value<int?> iconCode;
  final Value<String?> parentUuid;
  final Value<bool> archived;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> position;
  final Value<int> rowid;
  const CategoriesCompanion({
    this.uuid = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.type = const Value.absent(),
    this.colorCode = const Value.absent(),
    this.iconCode = const Value.absent(),
    this.parentUuid = const Value.absent(),
    this.archived = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoriesCompanion.insert({
    required String uuid,
    required String name,
    this.nameKey = const Value.absent(),
    required String type,
    this.colorCode = const Value.absent(),
    this.iconCode = const Value.absent(),
    this.parentUuid = const Value.absent(),
    this.archived = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    required int position,
    this.rowid = const Value.absent(),
  })  : uuid = Value(uuid),
        name = Value(name),
        type = Value(type),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt),
        position = Value(position);
  static Insertable<CategoryRow> custom({
    Expression<String>? uuid,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<String>? type,
    Expression<int>? colorCode,
    Expression<int>? iconCode,
    Expression<String>? parentUuid,
    Expression<bool>? archived,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (type != null) 'type': type,
      if (colorCode != null) 'color_code': colorCode,
      if (iconCode != null) 'icon_code': iconCode,
      if (parentUuid != null) 'parent_uuid': parentUuid,
      if (archived != null) 'archived': archived,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoriesCompanion copyWith(
      {Value<String>? uuid,
      Value<String>? name,
      Value<String?>? nameKey,
      Value<String>? type,
      Value<int?>? colorCode,
      Value<int?>? iconCode,
      Value<String?>? parentUuid,
      Value<bool>? archived,
      Value<String>? createdAt,
      Value<String>? updatedAt,
      Value<int>? position,
      Value<int>? rowid}) {
    return CategoriesCompanion(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      type: type ?? this.type,
      colorCode: colorCode ?? this.colorCode,
      iconCode: iconCode ?? this.iconCode,
      parentUuid: parentUuid ?? this.parentUuid,
      archived: archived ?? this.archived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (colorCode.present) {
      map['color_code'] = Variable<int>(colorCode.value);
    }
    if (iconCode.present) {
      map['icon_code'] = Variable<int>(iconCode.value);
    }
    if (parentUuid.present) {
      map['parent_uuid'] = Variable<String>(parentUuid.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('type: $type, ')
          ..write('colorCode: $colorCode, ')
          ..write('iconCode: $iconCode, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('archived: $archived, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BudgetsTable extends Budgets with TableInfo<$BudgetsTable, BudgetRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BudgetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _categoryUuidMeta =
      const VerificationMeta('categoryUuid');
  @override
  late final GeneratedColumn<String> categoryUuid = GeneratedColumn<String>(
      'category_uuid', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _limitCentsMeta =
      const VerificationMeta('limitCents');
  @override
  late final GeneratedColumn<int> limitCents = GeneratedColumn<int>(
      'limit_cents', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
      'created_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _positionMeta =
      const VerificationMeta('position');
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
      'position', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [categoryUuid, limitCents, createdAt, updatedAt, position];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'budgets';
  @override
  VerificationContext validateIntegrity(Insertable<BudgetRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('category_uuid')) {
      context.handle(
          _categoryUuidMeta,
          categoryUuid.isAcceptableOrUnknown(
              data['category_uuid']!, _categoryUuidMeta));
    } else if (isInserting) {
      context.missing(_categoryUuidMeta);
    }
    if (data.containsKey('limit_cents')) {
      context.handle(
          _limitCentsMeta,
          limitCents.isAcceptableOrUnknown(
              data['limit_cents']!, _limitCentsMeta));
    } else if (isInserting) {
      context.missing(_limitCentsMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('position')) {
      context.handle(_positionMeta,
          position.isAcceptableOrUnknown(data['position']!, _positionMeta));
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {categoryUuid};
  @override
  BudgetRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BudgetRow(
      categoryUuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}category_uuid'])!,
      limitCents: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}limit_cents'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}updated_at'])!,
      position: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}position'])!,
    );
  }

  @override
  $BudgetsTable createAlias(String alias) {
    return $BudgetsTable(attachedDatabase, alias);
  }
}

class BudgetRow extends DataClass implements Insertable<BudgetRow> {
  final String categoryUuid;

  /// Whole cents (schema v2; v1 stored decimal units in `limit_amount`).
  final int limitCents;
  final String createdAt;
  final String updatedAt;
  final int position;
  const BudgetRow(
      {required this.categoryUuid,
      required this.limitCents,
      required this.createdAt,
      required this.updatedAt,
      required this.position});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['category_uuid'] = Variable<String>(categoryUuid);
    map['limit_cents'] = Variable<int>(limitCents);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    map['position'] = Variable<int>(position);
    return map;
  }

  BudgetsCompanion toCompanion(bool nullToAbsent) {
    return BudgetsCompanion(
      categoryUuid: Value(categoryUuid),
      limitCents: Value(limitCents),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      position: Value(position),
    );
  }

  factory BudgetRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BudgetRow(
      categoryUuid: serializer.fromJson<String>(json['categoryUuid']),
      limitCents: serializer.fromJson<int>(json['limitCents']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'categoryUuid': serializer.toJson<String>(categoryUuid),
      'limitCents': serializer.toJson<int>(limitCents),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'position': serializer.toJson<int>(position),
    };
  }

  BudgetRow copyWith(
          {String? categoryUuid,
          int? limitCents,
          String? createdAt,
          String? updatedAt,
          int? position}) =>
      BudgetRow(
        categoryUuid: categoryUuid ?? this.categoryUuid,
        limitCents: limitCents ?? this.limitCents,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        position: position ?? this.position,
      );
  BudgetRow copyWithCompanion(BudgetsCompanion data) {
    return BudgetRow(
      categoryUuid: data.categoryUuid.present
          ? data.categoryUuid.value
          : this.categoryUuid,
      limitCents:
          data.limitCents.present ? data.limitCents.value : this.limitCents,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BudgetRow(')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('limitCents: $limitCents, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(categoryUuid, limitCents, createdAt, updatedAt, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BudgetRow &&
          other.categoryUuid == this.categoryUuid &&
          other.limitCents == this.limitCents &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.position == this.position);
}

class BudgetsCompanion extends UpdateCompanion<BudgetRow> {
  final Value<String> categoryUuid;
  final Value<int> limitCents;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> position;
  final Value<int> rowid;
  const BudgetsCompanion({
    this.categoryUuid = const Value.absent(),
    this.limitCents = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BudgetsCompanion.insert({
    required String categoryUuid,
    required int limitCents,
    required String createdAt,
    required String updatedAt,
    required int position,
    this.rowid = const Value.absent(),
  })  : categoryUuid = Value(categoryUuid),
        limitCents = Value(limitCents),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt),
        position = Value(position);
  static Insertable<BudgetRow> custom({
    Expression<String>? categoryUuid,
    Expression<int>? limitCents,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (categoryUuid != null) 'category_uuid': categoryUuid,
      if (limitCents != null) 'limit_cents': limitCents,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BudgetsCompanion copyWith(
      {Value<String>? categoryUuid,
      Value<int>? limitCents,
      Value<String>? createdAt,
      Value<String>? updatedAt,
      Value<int>? position,
      Value<int>? rowid}) {
    return BudgetsCompanion(
      categoryUuid: categoryUuid ?? this.categoryUuid,
      limitCents: limitCents ?? this.limitCents,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (categoryUuid.present) {
      map['category_uuid'] = Variable<String>(categoryUuid.value);
    }
    if (limitCents.present) {
      map['limit_cents'] = Variable<int>(limitCents.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BudgetsCompanion(')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('limitCents: $limitCents, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DeletedEntriesTable extends DeletedEntries
    with TableInfo<$DeletedEntriesTable, DeletionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeletedEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _deletedAtMeta =
      const VerificationMeta('deletedAt');
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
      'deleted_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [uuid, deletedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'deleted_entries';
  @override
  VerificationContext validateIntegrity(Insertable<DeletionRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(_deletedAtMeta,
          deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta));
    } else if (isInserting) {
      context.missing(_deletedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  DeletionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeletionRow(
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid'])!,
      deletedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}deleted_at'])!,
    );
  }

  @override
  $DeletedEntriesTable createAlias(String alias) {
    return $DeletedEntriesTable(attachedDatabase, alias);
  }
}

class DeletionRow extends DataClass implements Insertable<DeletionRow> {
  final String uuid;
  final String deletedAt;
  const DeletionRow({required this.uuid, required this.deletedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['deleted_at'] = Variable<String>(deletedAt);
    return map;
  }

  DeletedEntriesCompanion toCompanion(bool nullToAbsent) {
    return DeletedEntriesCompanion(
      uuid: Value(uuid),
      deletedAt: Value(deletedAt),
    );
  }

  factory DeletionRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeletionRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      deletedAt: serializer.fromJson<String>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'deletedAt': serializer.toJson<String>(deletedAt),
    };
  }

  DeletionRow copyWith({String? uuid, String? deletedAt}) => DeletionRow(
        uuid: uuid ?? this.uuid,
        deletedAt: deletedAt ?? this.deletedAt,
      );
  DeletionRow copyWithCompanion(DeletedEntriesCompanion data) {
    return DeletionRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeletionRow(')
          ..write('uuid: $uuid, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uuid, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeletionRow &&
          other.uuid == this.uuid &&
          other.deletedAt == this.deletedAt);
}

class DeletedEntriesCompanion extends UpdateCompanion<DeletionRow> {
  final Value<String> uuid;
  final Value<String> deletedAt;
  final Value<int> rowid;
  const DeletedEntriesCompanion({
    this.uuid = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DeletedEntriesCompanion.insert({
    required String uuid,
    required String deletedAt,
    this.rowid = const Value.absent(),
  })  : uuid = Value(uuid),
        deletedAt = Value(deletedAt);
  static Insertable<DeletionRow> custom({
    Expression<String>? uuid,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DeletedEntriesCompanion copyWith(
      {Value<String>? uuid, Value<String>? deletedAt, Value<int>? rowid}) {
    return DeletedEntriesCompanion(
      uuid: uuid ?? this.uuid,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeletedEntriesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RecurringEntriesTable extends RecurringEntries
    with TableInfo<$RecurringEntriesTable, RecurringRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RecurringEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _amountCentsMeta =
      const VerificationMeta('amountCents');
  @override
  late final GeneratedColumn<int> amountCents = GeneratedColumn<int>(
      'amount_cents', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _categoryUuidMeta =
      const VerificationMeta('categoryUuid');
  @override
  late final GeneratedColumn<String> categoryUuid = GeneratedColumn<String>(
      'category_uuid', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _repeatsMeta =
      const VerificationMeta('repeats');
  @override
  late final GeneratedColumn<String> repeats = GeneratedColumn<String>(
      'repeats', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _anchorAtMeta =
      const VerificationMeta('anchorAt');
  @override
  late final GeneratedColumn<String> anchorAt = GeneratedColumn<String>(
      'anchor_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nextAtMeta = const VerificationMeta('nextAt');
  @override
  late final GeneratedColumn<String> nextAt = GeneratedColumn<String>(
      'next_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _pausedMeta = const VerificationMeta('paused');
  @override
  late final GeneratedColumn<bool> paused = GeneratedColumn<bool>(
      'paused', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("paused" IN (0, 1))'));
  static const VerificationMeta _deletedMeta =
      const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
      'deleted', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
      'created_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _positionMeta =
      const VerificationMeta('position');
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
      'position', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        uuid,
        amountCents,
        description,
        categoryUuid,
        repeats,
        anchorAt,
        nextAt,
        paused,
        deleted,
        createdAt,
        updatedAt,
        position
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'recurring_entries';
  @override
  VerificationContext validateIntegrity(Insertable<RecurringRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('amount_cents')) {
      context.handle(
          _amountCentsMeta,
          amountCents.isAcceptableOrUnknown(
              data['amount_cents']!, _amountCentsMeta));
    } else if (isInserting) {
      context.missing(_amountCentsMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('category_uuid')) {
      context.handle(
          _categoryUuidMeta,
          categoryUuid.isAcceptableOrUnknown(
              data['category_uuid']!, _categoryUuidMeta));
    }
    if (data.containsKey('repeats')) {
      context.handle(_repeatsMeta,
          repeats.isAcceptableOrUnknown(data['repeats']!, _repeatsMeta));
    } else if (isInserting) {
      context.missing(_repeatsMeta);
    }
    if (data.containsKey('anchor_at')) {
      context.handle(_anchorAtMeta,
          anchorAt.isAcceptableOrUnknown(data['anchor_at']!, _anchorAtMeta));
    } else if (isInserting) {
      context.missing(_anchorAtMeta);
    }
    if (data.containsKey('next_at')) {
      context.handle(_nextAtMeta,
          nextAt.isAcceptableOrUnknown(data['next_at']!, _nextAtMeta));
    } else if (isInserting) {
      context.missing(_nextAtMeta);
    }
    if (data.containsKey('paused')) {
      context.handle(_pausedMeta,
          paused.isAcceptableOrUnknown(data['paused']!, _pausedMeta));
    } else if (isInserting) {
      context.missing(_pausedMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta,
          deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    } else if (isInserting) {
      context.missing(_deletedMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('position')) {
      context.handle(_positionMeta,
          position.isAcceptableOrUnknown(data['position']!, _positionMeta));
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  RecurringRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RecurringRow(
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid'])!,
      amountCents: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}amount_cents'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description']),
      categoryUuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}category_uuid']),
      repeats: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}repeats'])!,
      anchorAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}anchor_at'])!,
      nextAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}next_at'])!,
      paused: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}paused'])!,
      deleted: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}updated_at'])!,
      position: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}position'])!,
    );
  }

  @override
  $RecurringEntriesTable createAlias(String alias) {
    return $RecurringEntriesTable(attachedDatabase, alias);
  }
}

class RecurringRow extends DataClass implements Insertable<RecurringRow> {
  final String uuid;
  final int amountCents;
  final String? description;
  final String? categoryUuid;
  final String repeats;
  final String anchorAt;
  final String nextAt;
  final bool paused;
  final bool deleted;
  final String createdAt;
  final String updatedAt;
  final int position;
  const RecurringRow(
      {required this.uuid,
      required this.amountCents,
      this.description,
      this.categoryUuid,
      required this.repeats,
      required this.anchorAt,
      required this.nextAt,
      required this.paused,
      required this.deleted,
      required this.createdAt,
      required this.updatedAt,
      required this.position});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['amount_cents'] = Variable<int>(amountCents);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || categoryUuid != null) {
      map['category_uuid'] = Variable<String>(categoryUuid);
    }
    map['repeats'] = Variable<String>(repeats);
    map['anchor_at'] = Variable<String>(anchorAt);
    map['next_at'] = Variable<String>(nextAt);
    map['paused'] = Variable<bool>(paused);
    map['deleted'] = Variable<bool>(deleted);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    map['position'] = Variable<int>(position);
    return map;
  }

  RecurringEntriesCompanion toCompanion(bool nullToAbsent) {
    return RecurringEntriesCompanion(
      uuid: Value(uuid),
      amountCents: Value(amountCents),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      categoryUuid: categoryUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryUuid),
      repeats: Value(repeats),
      anchorAt: Value(anchorAt),
      nextAt: Value(nextAt),
      paused: Value(paused),
      deleted: Value(deleted),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      position: Value(position),
    );
  }

  factory RecurringRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RecurringRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      amountCents: serializer.fromJson<int>(json['amountCents']),
      description: serializer.fromJson<String?>(json['description']),
      categoryUuid: serializer.fromJson<String?>(json['categoryUuid']),
      repeats: serializer.fromJson<String>(json['repeats']),
      anchorAt: serializer.fromJson<String>(json['anchorAt']),
      nextAt: serializer.fromJson<String>(json['nextAt']),
      paused: serializer.fromJson<bool>(json['paused']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'amountCents': serializer.toJson<int>(amountCents),
      'description': serializer.toJson<String?>(description),
      'categoryUuid': serializer.toJson<String?>(categoryUuid),
      'repeats': serializer.toJson<String>(repeats),
      'anchorAt': serializer.toJson<String>(anchorAt),
      'nextAt': serializer.toJson<String>(nextAt),
      'paused': serializer.toJson<bool>(paused),
      'deleted': serializer.toJson<bool>(deleted),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'position': serializer.toJson<int>(position),
    };
  }

  RecurringRow copyWith(
          {String? uuid,
          int? amountCents,
          Value<String?> description = const Value.absent(),
          Value<String?> categoryUuid = const Value.absent(),
          String? repeats,
          String? anchorAt,
          String? nextAt,
          bool? paused,
          bool? deleted,
          String? createdAt,
          String? updatedAt,
          int? position}) =>
      RecurringRow(
        uuid: uuid ?? this.uuid,
        amountCents: amountCents ?? this.amountCents,
        description: description.present ? description.value : this.description,
        categoryUuid:
            categoryUuid.present ? categoryUuid.value : this.categoryUuid,
        repeats: repeats ?? this.repeats,
        anchorAt: anchorAt ?? this.anchorAt,
        nextAt: nextAt ?? this.nextAt,
        paused: paused ?? this.paused,
        deleted: deleted ?? this.deleted,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        position: position ?? this.position,
      );
  RecurringRow copyWithCompanion(RecurringEntriesCompanion data) {
    return RecurringRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      amountCents:
          data.amountCents.present ? data.amountCents.value : this.amountCents,
      description:
          data.description.present ? data.description.value : this.description,
      categoryUuid: data.categoryUuid.present
          ? data.categoryUuid.value
          : this.categoryUuid,
      repeats: data.repeats.present ? data.repeats.value : this.repeats,
      anchorAt: data.anchorAt.present ? data.anchorAt.value : this.anchorAt,
      nextAt: data.nextAt.present ? data.nextAt.value : this.nextAt,
      paused: data.paused.present ? data.paused.value : this.paused,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RecurringRow(')
          ..write('uuid: $uuid, ')
          ..write('amountCents: $amountCents, ')
          ..write('description: $description, ')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('repeats: $repeats, ')
          ..write('anchorAt: $anchorAt, ')
          ..write('nextAt: $nextAt, ')
          ..write('paused: $paused, ')
          ..write('deleted: $deleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      uuid,
      amountCents,
      description,
      categoryUuid,
      repeats,
      anchorAt,
      nextAt,
      paused,
      deleted,
      createdAt,
      updatedAt,
      position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RecurringRow &&
          other.uuid == this.uuid &&
          other.amountCents == this.amountCents &&
          other.description == this.description &&
          other.categoryUuid == this.categoryUuid &&
          other.repeats == this.repeats &&
          other.anchorAt == this.anchorAt &&
          other.nextAt == this.nextAt &&
          other.paused == this.paused &&
          other.deleted == this.deleted &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.position == this.position);
}

class RecurringEntriesCompanion extends UpdateCompanion<RecurringRow> {
  final Value<String> uuid;
  final Value<int> amountCents;
  final Value<String?> description;
  final Value<String?> categoryUuid;
  final Value<String> repeats;
  final Value<String> anchorAt;
  final Value<String> nextAt;
  final Value<bool> paused;
  final Value<bool> deleted;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> position;
  final Value<int> rowid;
  const RecurringEntriesCompanion({
    this.uuid = const Value.absent(),
    this.amountCents = const Value.absent(),
    this.description = const Value.absent(),
    this.categoryUuid = const Value.absent(),
    this.repeats = const Value.absent(),
    this.anchorAt = const Value.absent(),
    this.nextAt = const Value.absent(),
    this.paused = const Value.absent(),
    this.deleted = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RecurringEntriesCompanion.insert({
    required String uuid,
    required int amountCents,
    this.description = const Value.absent(),
    this.categoryUuid = const Value.absent(),
    required String repeats,
    required String anchorAt,
    required String nextAt,
    required bool paused,
    required bool deleted,
    required String createdAt,
    required String updatedAt,
    required int position,
    this.rowid = const Value.absent(),
  })  : uuid = Value(uuid),
        amountCents = Value(amountCents),
        repeats = Value(repeats),
        anchorAt = Value(anchorAt),
        nextAt = Value(nextAt),
        paused = Value(paused),
        deleted = Value(deleted),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt),
        position = Value(position);
  static Insertable<RecurringRow> custom({
    Expression<String>? uuid,
    Expression<int>? amountCents,
    Expression<String>? description,
    Expression<String>? categoryUuid,
    Expression<String>? repeats,
    Expression<String>? anchorAt,
    Expression<String>? nextAt,
    Expression<bool>? paused,
    Expression<bool>? deleted,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (amountCents != null) 'amount_cents': amountCents,
      if (description != null) 'description': description,
      if (categoryUuid != null) 'category_uuid': categoryUuid,
      if (repeats != null) 'repeats': repeats,
      if (anchorAt != null) 'anchor_at': anchorAt,
      if (nextAt != null) 'next_at': nextAt,
      if (paused != null) 'paused': paused,
      if (deleted != null) 'deleted': deleted,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RecurringEntriesCompanion copyWith(
      {Value<String>? uuid,
      Value<int>? amountCents,
      Value<String?>? description,
      Value<String?>? categoryUuid,
      Value<String>? repeats,
      Value<String>? anchorAt,
      Value<String>? nextAt,
      Value<bool>? paused,
      Value<bool>? deleted,
      Value<String>? createdAt,
      Value<String>? updatedAt,
      Value<int>? position,
      Value<int>? rowid}) {
    return RecurringEntriesCompanion(
      uuid: uuid ?? this.uuid,
      amountCents: amountCents ?? this.amountCents,
      description: description ?? this.description,
      categoryUuid: categoryUuid ?? this.categoryUuid,
      repeats: repeats ?? this.repeats,
      anchorAt: anchorAt ?? this.anchorAt,
      nextAt: nextAt ?? this.nextAt,
      paused: paused ?? this.paused,
      deleted: deleted ?? this.deleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (amountCents.present) {
      map['amount_cents'] = Variable<int>(amountCents.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (categoryUuid.present) {
      map['category_uuid'] = Variable<String>(categoryUuid.value);
    }
    if (repeats.present) {
      map['repeats'] = Variable<String>(repeats.value);
    }
    if (anchorAt.present) {
      map['anchor_at'] = Variable<String>(anchorAt.value);
    }
    if (nextAt.present) {
      map['next_at'] = Variable<String>(nextAt.value);
    }
    if (paused.present) {
      map['paused'] = Variable<bool>(paused.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecurringEntriesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('amountCents: $amountCents, ')
          ..write('description: $description, ')
          ..write('categoryUuid: $categoryUuid, ')
          ..write('repeats: $repeats, ')
          ..write('anchorAt: $anchorAt, ')
          ..write('nextAt: $nextAt, ')
          ..write('paused: $paused, ')
          ..write('deleted: $deleted, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $EntriesTable entries = $EntriesTable(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $BudgetsTable budgets = $BudgetsTable(this);
  late final $DeletedEntriesTable deletedEntries = $DeletedEntriesTable(this);
  late final $RecurringEntriesTable recurringEntries =
      $RecurringEntriesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities =>
      [entries, categories, budgets, deletedEntries, recurringEntries];
}

typedef $$EntriesTableCreateCompanionBuilder = EntriesCompanion Function({
  required String uuid,
  required int amountCents,
  Value<String?> description,
  Value<String?> categoryUuid,
  required String createdAt,
  required String updatedAt,
  Value<String?> editedAt,
  Value<String?> receiptImage,
  required int position,
  Value<int> rowid,
});
typedef $$EntriesTableUpdateCompanionBuilder = EntriesCompanion Function({
  Value<String> uuid,
  Value<int> amountCents,
  Value<String?> description,
  Value<String?> categoryUuid,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<String?> editedAt,
  Value<String?> receiptImage,
  Value<int> position,
  Value<int> rowid,
});

class $$EntriesTableFilterComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get editedAt => $composableBuilder(
      column: $table.editedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get receiptImage => $composableBuilder(
      column: $table.receiptImage, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnFilters(column));
}

class $$EntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get editedAt => $composableBuilder(
      column: $table.editedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get receiptImage => $composableBuilder(
      column: $table.receiptImage,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnOrderings(column));
}

class $$EntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumn<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get editedAt =>
      $composableBuilder(column: $table.editedAt, builder: (column) => column);

  GeneratedColumn<String> get receiptImage => $composableBuilder(
      column: $table.receiptImage, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$EntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $EntriesTable,
    EntryRow,
    $$EntriesTableFilterComposer,
    $$EntriesTableOrderingComposer,
    $$EntriesTableAnnotationComposer,
    $$EntriesTableCreateCompanionBuilder,
    $$EntriesTableUpdateCompanionBuilder,
    (EntryRow, BaseReferences<_$AppDatabase, $EntriesTable, EntryRow>),
    EntryRow,
    PrefetchHooks Function()> {
  $$EntriesTableTableManager(_$AppDatabase db, $EntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> uuid = const Value.absent(),
            Value<int> amountCents = const Value.absent(),
            Value<String?> description = const Value.absent(),
            Value<String?> categoryUuid = const Value.absent(),
            Value<String> createdAt = const Value.absent(),
            Value<String> updatedAt = const Value.absent(),
            Value<String?> editedAt = const Value.absent(),
            Value<String?> receiptImage = const Value.absent(),
            Value<int> position = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              EntriesCompanion(
            uuid: uuid,
            amountCents: amountCents,
            description: description,
            categoryUuid: categoryUuid,
            createdAt: createdAt,
            updatedAt: updatedAt,
            editedAt: editedAt,
            receiptImage: receiptImage,
            position: position,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String uuid,
            required int amountCents,
            Value<String?> description = const Value.absent(),
            Value<String?> categoryUuid = const Value.absent(),
            required String createdAt,
            required String updatedAt,
            Value<String?> editedAt = const Value.absent(),
            Value<String?> receiptImage = const Value.absent(),
            required int position,
            Value<int> rowid = const Value.absent(),
          }) =>
              EntriesCompanion.insert(
            uuid: uuid,
            amountCents: amountCents,
            description: description,
            categoryUuid: categoryUuid,
            createdAt: createdAt,
            updatedAt: updatedAt,
            editedAt: editedAt,
            receiptImage: receiptImage,
            position: position,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$EntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $EntriesTable,
    EntryRow,
    $$EntriesTableFilterComposer,
    $$EntriesTableOrderingComposer,
    $$EntriesTableAnnotationComposer,
    $$EntriesTableCreateCompanionBuilder,
    $$EntriesTableUpdateCompanionBuilder,
    (EntryRow, BaseReferences<_$AppDatabase, $EntriesTable, EntryRow>),
    EntryRow,
    PrefetchHooks Function()>;
typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  required String uuid,
  required String name,
  Value<String?> nameKey,
  required String type,
  Value<int?> colorCode,
  Value<int?> iconCode,
  Value<String?> parentUuid,
  Value<bool> archived,
  required String createdAt,
  required String updatedAt,
  required int position,
  Value<int> rowid,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<String> uuid,
  Value<String> name,
  Value<String?> nameKey,
  Value<String> type,
  Value<int?> colorCode,
  Value<int?> iconCode,
  Value<String?> parentUuid,
  Value<bool> archived,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<int> position,
  Value<int> rowid,
});

class $$CategoriesTableFilterComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get nameKey => $composableBuilder(
      column: $table.nameKey, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get type => $composableBuilder(
      column: $table.type, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get colorCode => $composableBuilder(
      column: $table.colorCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get iconCode => $composableBuilder(
      column: $table.iconCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get parentUuid => $composableBuilder(
      column: $table.parentUuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get archived => $composableBuilder(
      column: $table.archived, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnFilters(column));
}

class $$CategoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get nameKey => $composableBuilder(
      column: $table.nameKey, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get type => $composableBuilder(
      column: $table.type, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get colorCode => $composableBuilder(
      column: $table.colorCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get iconCode => $composableBuilder(
      column: $table.iconCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get parentUuid => $composableBuilder(
      column: $table.parentUuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get archived => $composableBuilder(
      column: $table.archived, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnOrderings(column));
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get colorCode =>
      $composableBuilder(column: $table.colorCode, builder: (column) => column);

  GeneratedColumn<int> get iconCode =>
      $composableBuilder(column: $table.iconCode, builder: (column) => column);

  GeneratedColumn<String> get parentUuid => $composableBuilder(
      column: $table.parentUuid, builder: (column) => column);

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$CategoriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $CategoriesTable,
    CategoryRow,
    $$CategoriesTableFilterComposer,
    $$CategoriesTableOrderingComposer,
    $$CategoriesTableAnnotationComposer,
    $$CategoriesTableCreateCompanionBuilder,
    $$CategoriesTableUpdateCompanionBuilder,
    (CategoryRow, BaseReferences<_$AppDatabase, $CategoriesTable, CategoryRow>),
    CategoryRow,
    PrefetchHooks Function()> {
  $$CategoriesTableTableManager(_$AppDatabase db, $CategoriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> uuid = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String?> nameKey = const Value.absent(),
            Value<String> type = const Value.absent(),
            Value<int?> colorCode = const Value.absent(),
            Value<int?> iconCode = const Value.absent(),
            Value<String?> parentUuid = const Value.absent(),
            Value<bool> archived = const Value.absent(),
            Value<String> createdAt = const Value.absent(),
            Value<String> updatedAt = const Value.absent(),
            Value<int> position = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              CategoriesCompanion(
            uuid: uuid,
            name: name,
            nameKey: nameKey,
            type: type,
            colorCode: colorCode,
            iconCode: iconCode,
            parentUuid: parentUuid,
            archived: archived,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String uuid,
            required String name,
            Value<String?> nameKey = const Value.absent(),
            required String type,
            Value<int?> colorCode = const Value.absent(),
            Value<int?> iconCode = const Value.absent(),
            Value<String?> parentUuid = const Value.absent(),
            Value<bool> archived = const Value.absent(),
            required String createdAt,
            required String updatedAt,
            required int position,
            Value<int> rowid = const Value.absent(),
          }) =>
              CategoriesCompanion.insert(
            uuid: uuid,
            name: name,
            nameKey: nameKey,
            type: type,
            colorCode: colorCode,
            iconCode: iconCode,
            parentUuid: parentUuid,
            archived: archived,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$CategoriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $CategoriesTable,
    CategoryRow,
    $$CategoriesTableFilterComposer,
    $$CategoriesTableOrderingComposer,
    $$CategoriesTableAnnotationComposer,
    $$CategoriesTableCreateCompanionBuilder,
    $$CategoriesTableUpdateCompanionBuilder,
    (CategoryRow, BaseReferences<_$AppDatabase, $CategoriesTable, CategoryRow>),
    CategoryRow,
    PrefetchHooks Function()>;
typedef $$BudgetsTableCreateCompanionBuilder = BudgetsCompanion Function({
  required String categoryUuid,
  required int limitCents,
  required String createdAt,
  required String updatedAt,
  required int position,
  Value<int> rowid,
});
typedef $$BudgetsTableUpdateCompanionBuilder = BudgetsCompanion Function({
  Value<String> categoryUuid,
  Value<int> limitCents,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<int> position,
  Value<int> rowid,
});

class $$BudgetsTableFilterComposer
    extends Composer<_$AppDatabase, $BudgetsTable> {
  $$BudgetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get limitCents => $composableBuilder(
      column: $table.limitCents, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnFilters(column));
}

class $$BudgetsTableOrderingComposer
    extends Composer<_$AppDatabase, $BudgetsTable> {
  $$BudgetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get limitCents => $composableBuilder(
      column: $table.limitCents, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnOrderings(column));
}

class $$BudgetsTableAnnotationComposer
    extends Composer<_$AppDatabase, $BudgetsTable> {
  $$BudgetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => column);

  GeneratedColumn<int> get limitCents => $composableBuilder(
      column: $table.limitCents, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$BudgetsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BudgetsTable,
    BudgetRow,
    $$BudgetsTableFilterComposer,
    $$BudgetsTableOrderingComposer,
    $$BudgetsTableAnnotationComposer,
    $$BudgetsTableCreateCompanionBuilder,
    $$BudgetsTableUpdateCompanionBuilder,
    (BudgetRow, BaseReferences<_$AppDatabase, $BudgetsTable, BudgetRow>),
    BudgetRow,
    PrefetchHooks Function()> {
  $$BudgetsTableTableManager(_$AppDatabase db, $BudgetsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BudgetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BudgetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BudgetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> categoryUuid = const Value.absent(),
            Value<int> limitCents = const Value.absent(),
            Value<String> createdAt = const Value.absent(),
            Value<String> updatedAt = const Value.absent(),
            Value<int> position = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              BudgetsCompanion(
            categoryUuid: categoryUuid,
            limitCents: limitCents,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String categoryUuid,
            required int limitCents,
            required String createdAt,
            required String updatedAt,
            required int position,
            Value<int> rowid = const Value.absent(),
          }) =>
              BudgetsCompanion.insert(
            categoryUuid: categoryUuid,
            limitCents: limitCents,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$BudgetsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BudgetsTable,
    BudgetRow,
    $$BudgetsTableFilterComposer,
    $$BudgetsTableOrderingComposer,
    $$BudgetsTableAnnotationComposer,
    $$BudgetsTableCreateCompanionBuilder,
    $$BudgetsTableUpdateCompanionBuilder,
    (BudgetRow, BaseReferences<_$AppDatabase, $BudgetsTable, BudgetRow>),
    BudgetRow,
    PrefetchHooks Function()>;
typedef $$DeletedEntriesTableCreateCompanionBuilder = DeletedEntriesCompanion
    Function({
  required String uuid,
  required String deletedAt,
  Value<int> rowid,
});
typedef $$DeletedEntriesTableUpdateCompanionBuilder = DeletedEntriesCompanion
    Function({
  Value<String> uuid,
  Value<String> deletedAt,
  Value<int> rowid,
});

class $$DeletedEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $DeletedEntriesTable> {
  $$DeletedEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get deletedAt => $composableBuilder(
      column: $table.deletedAt, builder: (column) => ColumnFilters(column));
}

class $$DeletedEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $DeletedEntriesTable> {
  $$DeletedEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get deletedAt => $composableBuilder(
      column: $table.deletedAt, builder: (column) => ColumnOrderings(column));
}

class $$DeletedEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $DeletedEntriesTable> {
  $$DeletedEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$DeletedEntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DeletedEntriesTable,
    DeletionRow,
    $$DeletedEntriesTableFilterComposer,
    $$DeletedEntriesTableOrderingComposer,
    $$DeletedEntriesTableAnnotationComposer,
    $$DeletedEntriesTableCreateCompanionBuilder,
    $$DeletedEntriesTableUpdateCompanionBuilder,
    (
      DeletionRow,
      BaseReferences<_$AppDatabase, $DeletedEntriesTable, DeletionRow>
    ),
    DeletionRow,
    PrefetchHooks Function()> {
  $$DeletedEntriesTableTableManager(
      _$AppDatabase db, $DeletedEntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeletedEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeletedEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeletedEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> uuid = const Value.absent(),
            Value<String> deletedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              DeletedEntriesCompanion(
            uuid: uuid,
            deletedAt: deletedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String uuid,
            required String deletedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              DeletedEntriesCompanion.insert(
            uuid: uuid,
            deletedAt: deletedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$DeletedEntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DeletedEntriesTable,
    DeletionRow,
    $$DeletedEntriesTableFilterComposer,
    $$DeletedEntriesTableOrderingComposer,
    $$DeletedEntriesTableAnnotationComposer,
    $$DeletedEntriesTableCreateCompanionBuilder,
    $$DeletedEntriesTableUpdateCompanionBuilder,
    (
      DeletionRow,
      BaseReferences<_$AppDatabase, $DeletedEntriesTable, DeletionRow>
    ),
    DeletionRow,
    PrefetchHooks Function()>;
typedef $$RecurringEntriesTableCreateCompanionBuilder
    = RecurringEntriesCompanion Function({
  required String uuid,
  required int amountCents,
  Value<String?> description,
  Value<String?> categoryUuid,
  required String repeats,
  required String anchorAt,
  required String nextAt,
  required bool paused,
  required bool deleted,
  required String createdAt,
  required String updatedAt,
  required int position,
  Value<int> rowid,
});
typedef $$RecurringEntriesTableUpdateCompanionBuilder
    = RecurringEntriesCompanion Function({
  Value<String> uuid,
  Value<int> amountCents,
  Value<String?> description,
  Value<String?> categoryUuid,
  Value<String> repeats,
  Value<String> anchorAt,
  Value<String> nextAt,
  Value<bool> paused,
  Value<bool> deleted,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<int> position,
  Value<int> rowid,
});

class $$RecurringEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $RecurringEntriesTable> {
  $$RecurringEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get repeats => $composableBuilder(
      column: $table.repeats, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get anchorAt => $composableBuilder(
      column: $table.anchorAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get nextAt => $composableBuilder(
      column: $table.nextAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get paused => $composableBuilder(
      column: $table.paused, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted => $composableBuilder(
      column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnFilters(column));
}

class $$RecurringEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $RecurringEntriesTable> {
  $$RecurringEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get repeats => $composableBuilder(
      column: $table.repeats, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get anchorAt => $composableBuilder(
      column: $table.anchorAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get nextAt => $composableBuilder(
      column: $table.nextAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get paused => $composableBuilder(
      column: $table.paused, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted => $composableBuilder(
      column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get position => $composableBuilder(
      column: $table.position, builder: (column) => ColumnOrderings(column));
}

class $$RecurringEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $RecurringEntriesTable> {
  $$RecurringEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<int> get amountCents => $composableBuilder(
      column: $table.amountCents, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumn<String> get categoryUuid => $composableBuilder(
      column: $table.categoryUuid, builder: (column) => column);

  GeneratedColumn<String> get repeats =>
      $composableBuilder(column: $table.repeats, builder: (column) => column);

  GeneratedColumn<String> get anchorAt =>
      $composableBuilder(column: $table.anchorAt, builder: (column) => column);

  GeneratedColumn<String> get nextAt =>
      $composableBuilder(column: $table.nextAt, builder: (column) => column);

  GeneratedColumn<bool> get paused =>
      $composableBuilder(column: $table.paused, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$RecurringEntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $RecurringEntriesTable,
    RecurringRow,
    $$RecurringEntriesTableFilterComposer,
    $$RecurringEntriesTableOrderingComposer,
    $$RecurringEntriesTableAnnotationComposer,
    $$RecurringEntriesTableCreateCompanionBuilder,
    $$RecurringEntriesTableUpdateCompanionBuilder,
    (
      RecurringRow,
      BaseReferences<_$AppDatabase, $RecurringEntriesTable, RecurringRow>
    ),
    RecurringRow,
    PrefetchHooks Function()> {
  $$RecurringEntriesTableTableManager(
      _$AppDatabase db, $RecurringEntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RecurringEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RecurringEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RecurringEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> uuid = const Value.absent(),
            Value<int> amountCents = const Value.absent(),
            Value<String?> description = const Value.absent(),
            Value<String?> categoryUuid = const Value.absent(),
            Value<String> repeats = const Value.absent(),
            Value<String> anchorAt = const Value.absent(),
            Value<String> nextAt = const Value.absent(),
            Value<bool> paused = const Value.absent(),
            Value<bool> deleted = const Value.absent(),
            Value<String> createdAt = const Value.absent(),
            Value<String> updatedAt = const Value.absent(),
            Value<int> position = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              RecurringEntriesCompanion(
            uuid: uuid,
            amountCents: amountCents,
            description: description,
            categoryUuid: categoryUuid,
            repeats: repeats,
            anchorAt: anchorAt,
            nextAt: nextAt,
            paused: paused,
            deleted: deleted,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String uuid,
            required int amountCents,
            Value<String?> description = const Value.absent(),
            Value<String?> categoryUuid = const Value.absent(),
            required String repeats,
            required String anchorAt,
            required String nextAt,
            required bool paused,
            required bool deleted,
            required String createdAt,
            required String updatedAt,
            required int position,
            Value<int> rowid = const Value.absent(),
          }) =>
              RecurringEntriesCompanion.insert(
            uuid: uuid,
            amountCents: amountCents,
            description: description,
            categoryUuid: categoryUuid,
            repeats: repeats,
            anchorAt: anchorAt,
            nextAt: nextAt,
            paused: paused,
            deleted: deleted,
            createdAt: createdAt,
            updatedAt: updatedAt,
            position: position,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$RecurringEntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $RecurringEntriesTable,
    RecurringRow,
    $$RecurringEntriesTableFilterComposer,
    $$RecurringEntriesTableOrderingComposer,
    $$RecurringEntriesTableAnnotationComposer,
    $$RecurringEntriesTableCreateCompanionBuilder,
    $$RecurringEntriesTableUpdateCompanionBuilder,
    (
      RecurringRow,
      BaseReferences<_$AppDatabase, $RecurringEntriesTable, RecurringRow>
    ),
    RecurringRow,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$EntriesTableTableManager get entries =>
      $$EntriesTableTableManager(_db, _db.entries);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$BudgetsTableTableManager get budgets =>
      $$BudgetsTableTableManager(_db, _db.budgets);
  $$DeletedEntriesTableTableManager get deletedEntries =>
      $$DeletedEntriesTableTableManager(_db, _db.deletedEntries);
  $$RecurringEntriesTableTableManager get recurringEntries =>
      $$RecurringEntriesTableTableManager(_db, _db.recurringEntries);
}
