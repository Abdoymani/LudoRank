// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $PlayersTable extends Players with TableInfo<$PlayersTable, Player> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlayersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _normalizedNameMeta = const VerificationMeta(
    'normalizedName',
  );
  @override
  late final GeneratedColumn<String> normalizedName = GeneratedColumn<String>(
    'normalized_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _nicknameMeta = const VerificationMeta(
    'nickname',
  );
  @override
  late final GeneratedColumn<String> nickname = GeneratedColumn<String>(
    'nickname',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _avatarMeta = const VerificationMeta('avatar');
  @override
  late final GeneratedColumn<String> avatar = GeneratedColumn<String>(
    'avatar',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    normalizedName,
    nickname,
    avatar,
    notes,
    isActive,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'players';
  @override
  VerificationContext validateIntegrity(
    Insertable<Player> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('normalized_name')) {
      context.handle(
        _normalizedNameMeta,
        normalizedName.isAcceptableOrUnknown(
          data['normalized_name']!,
          _normalizedNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_normalizedNameMeta);
    }
    if (data.containsKey('nickname')) {
      context.handle(
        _nicknameMeta,
        nickname.isAcceptableOrUnknown(data['nickname']!, _nicknameMeta),
      );
    }
    if (data.containsKey('avatar')) {
      context.handle(
        _avatarMeta,
        avatar.isAcceptableOrUnknown(data['avatar']!, _avatarMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Player map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Player(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      normalizedName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}normalized_name'],
      )!,
      nickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nickname'],
      ),
      avatar: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}avatar'],
      ),
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $PlayersTable createAlias(String alias) {
    return $PlayersTable(attachedDatabase, alias);
  }
}

class Player extends DataClass implements Insertable<Player> {
  final String id;
  final String name;

  /// The name as normalizePlayerName returns it. Unique, so two players
  /// cannot differ only by case, hamza, tashkeel or spacing.
  final String normalizedName;
  final String? nickname;
  final String? avatar;
  final String? notes;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Player({
    required this.id,
    required this.name,
    required this.normalizedName,
    this.nickname,
    this.avatar,
    this.notes,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['normalized_name'] = Variable<String>(normalizedName);
    if (!nullToAbsent || nickname != null) {
      map['nickname'] = Variable<String>(nickname);
    }
    if (!nullToAbsent || avatar != null) {
      map['avatar'] = Variable<String>(avatar);
    }
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    map['is_active'] = Variable<bool>(isActive);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  PlayersCompanion toCompanion(bool nullToAbsent) {
    return PlayersCompanion(
      id: Value(id),
      name: Value(name),
      normalizedName: Value(normalizedName),
      nickname: nickname == null && nullToAbsent
          ? const Value.absent()
          : Value(nickname),
      avatar: avatar == null && nullToAbsent
          ? const Value.absent()
          : Value(avatar),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      isActive: Value(isActive),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Player.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Player(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      normalizedName: serializer.fromJson<String>(json['normalizedName']),
      nickname: serializer.fromJson<String?>(json['nickname']),
      avatar: serializer.fromJson<String?>(json['avatar']),
      notes: serializer.fromJson<String?>(json['notes']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'normalizedName': serializer.toJson<String>(normalizedName),
      'nickname': serializer.toJson<String?>(nickname),
      'avatar': serializer.toJson<String?>(avatar),
      'notes': serializer.toJson<String?>(notes),
      'isActive': serializer.toJson<bool>(isActive),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Player copyWith({
    String? id,
    String? name,
    String? normalizedName,
    Value<String?> nickname = const Value.absent(),
    Value<String?> avatar = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Player(
    id: id ?? this.id,
    name: name ?? this.name,
    normalizedName: normalizedName ?? this.normalizedName,
    nickname: nickname.present ? nickname.value : this.nickname,
    avatar: avatar.present ? avatar.value : this.avatar,
    notes: notes.present ? notes.value : this.notes,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Player copyWithCompanion(PlayersCompanion data) {
    return Player(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      normalizedName: data.normalizedName.present
          ? data.normalizedName.value
          : this.normalizedName,
      nickname: data.nickname.present ? data.nickname.value : this.nickname,
      avatar: data.avatar.present ? data.avatar.value : this.avatar,
      notes: data.notes.present ? data.notes.value : this.notes,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Player(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('normalizedName: $normalizedName, ')
          ..write('nickname: $nickname, ')
          ..write('avatar: $avatar, ')
          ..write('notes: $notes, ')
          ..write('isActive: $isActive, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    normalizedName,
    nickname,
    avatar,
    notes,
    isActive,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Player &&
          other.id == this.id &&
          other.name == this.name &&
          other.normalizedName == this.normalizedName &&
          other.nickname == this.nickname &&
          other.avatar == this.avatar &&
          other.notes == this.notes &&
          other.isActive == this.isActive &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class PlayersCompanion extends UpdateCompanion<Player> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> normalizedName;
  final Value<String?> nickname;
  final Value<String?> avatar;
  final Value<String?> notes;
  final Value<bool> isActive;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const PlayersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.normalizedName = const Value.absent(),
    this.nickname = const Value.absent(),
    this.avatar = const Value.absent(),
    this.notes = const Value.absent(),
    this.isActive = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlayersCompanion.insert({
    required String id,
    required String name,
    required String normalizedName,
    this.nickname = const Value.absent(),
    this.avatar = const Value.absent(),
    this.notes = const Value.absent(),
    this.isActive = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       normalizedName = Value(normalizedName),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Player> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? normalizedName,
    Expression<String>? nickname,
    Expression<String>? avatar,
    Expression<String>? notes,
    Expression<bool>? isActive,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (normalizedName != null) 'normalized_name': normalizedName,
      if (nickname != null) 'nickname': nickname,
      if (avatar != null) 'avatar': avatar,
      if (notes != null) 'notes': notes,
      if (isActive != null) 'is_active': isActive,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlayersCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? normalizedName,
    Value<String?>? nickname,
    Value<String?>? avatar,
    Value<String?>? notes,
    Value<bool>? isActive,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return PlayersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      normalizedName: normalizedName ?? this.normalizedName,
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (normalizedName.present) {
      map['normalized_name'] = Variable<String>(normalizedName.value);
    }
    if (nickname.present) {
      map['nickname'] = Variable<String>(nickname.value);
    }
    if (avatar.present) {
      map['avatar'] = Variable<String>(avatar.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlayersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('normalizedName: $normalizedName, ')
          ..write('nickname: $nickname, ')
          ..write('avatar: $avatar, ')
          ..write('notes: $notes, ')
          ..write('isActive: $isActive, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TournamentsTable extends Tournaments
    with TableInfo<$TournamentsTable, Tournament> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TournamentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _gameModesMeta = const VerificationMeta(
    'gameModes',
  );
  @override
  late final GeneratedColumn<String> gameModes = GeneratedColumn<String>(
    'game_modes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('fast'),
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    status,
    createdAt,
    updatedAt,
    gameModes,
    notes,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tournaments';
  @override
  VerificationContext validateIntegrity(
    Insertable<Tournament> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('game_modes')) {
      context.handle(
        _gameModesMeta,
        gameModes.isAcceptableOrUnknown(data['game_modes']!, _gameModesMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Tournament map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Tournament(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      gameModes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}game_modes'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
    );
  }

  @override
  $TournamentsTable createAlias(String alias) {
    return $TournamentsTable(attachedDatabase, alias);
  }
}

class Tournament extends DataClass implements Insertable<Tournament> {
  final String id;
  final String name;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Game modes this tournament allows: GameMode ids, comma separated
  /// ("fast,hunter"). Added in schema 7; older tournaments are Fast.
  /// Declared last: ALTER TABLE ADD COLUMN appends it at the end.
  final String gameModes;

  /// The organiser's free notes (schema 12). Null = none.
  final String? notes;
  const Tournament({
    required this.id,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.gameModes,
    this.notes,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['game_modes'] = Variable<String>(gameModes);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    return map;
  }

  TournamentsCompanion toCompanion(bool nullToAbsent) {
    return TournamentsCompanion(
      id: Value(id),
      name: Value(name),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      gameModes: Value(gameModes),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
    );
  }

  factory Tournament.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Tournament(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      gameModes: serializer.fromJson<String>(json['gameModes']),
      notes: serializer.fromJson<String?>(json['notes']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'gameModes': serializer.toJson<String>(gameModes),
      'notes': serializer.toJson<String?>(notes),
    };
  }

  Tournament copyWith({
    String? id,
    String? name,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? gameModes,
    Value<String?> notes = const Value.absent(),
  }) => Tournament(
    id: id ?? this.id,
    name: name ?? this.name,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    gameModes: gameModes ?? this.gameModes,
    notes: notes.present ? notes.value : this.notes,
  );
  Tournament copyWithCompanion(TournamentsCompanion data) {
    return Tournament(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      gameModes: data.gameModes.present ? data.gameModes.value : this.gameModes,
      notes: data.notes.present ? data.notes.value : this.notes,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Tournament(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('gameModes: $gameModes, ')
          ..write('notes: $notes')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, status, createdAt, updatedAt, gameModes, notes);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Tournament &&
          other.id == this.id &&
          other.name == this.name &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.gameModes == this.gameModes &&
          other.notes == this.notes);
}

class TournamentsCompanion extends UpdateCompanion<Tournament> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<String> gameModes;
  final Value<String?> notes;
  final Value<int> rowid;
  const TournamentsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.gameModes = const Value.absent(),
    this.notes = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TournamentsCompanion.insert({
    required String id,
    required String name,
    required String status,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.gameModes = const Value.absent(),
    this.notes = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       status = Value(status),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Tournament> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<String>? gameModes,
    Expression<String>? notes,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (gameModes != null) 'game_modes': gameModes,
      if (notes != null) 'notes': notes,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TournamentsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<String>? gameModes,
    Value<String?>? notes,
    Value<int>? rowid,
  }) {
    return TournamentsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      gameModes: gameModes ?? this.gameModes,
      notes: notes ?? this.notes,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (gameModes.present) {
      map['game_modes'] = Variable<String>(gameModes.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TournamentsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('gameModes: $gameModes, ')
          ..write('notes: $notes, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TournamentPlayersTable extends TournamentPlayers
    with TableInfo<$TournamentPlayersTable, TournamentPlayer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TournamentPlayersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tournamentIdMeta = const VerificationMeta(
    'tournamentId',
  );
  @override
  late final GeneratedColumn<String> tournamentId = GeneratedColumn<String>(
    'tournament_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tournaments (id)',
    ),
  );
  static const VerificationMeta _playerIdMeta = const VerificationMeta(
    'playerId',
  );
  @override
  late final GeneratedColumn<String> playerId = GeneratedColumn<String>(
    'player_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES players (id)',
    ),
  );
  static const VerificationMeta _joinedAtMeta = const VerificationMeta(
    'joinedAt',
  );
  @override
  late final GeneratedColumn<DateTime> joinedAt = GeneratedColumn<DateTime>(
    'joined_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [id, tournamentId, playerId, joinedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tournament_players';
  @override
  VerificationContext validateIntegrity(
    Insertable<TournamentPlayer> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('tournament_id')) {
      context.handle(
        _tournamentIdMeta,
        tournamentId.isAcceptableOrUnknown(
          data['tournament_id']!,
          _tournamentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_tournamentIdMeta);
    }
    if (data.containsKey('player_id')) {
      context.handle(
        _playerIdMeta,
        playerId.isAcceptableOrUnknown(data['player_id']!, _playerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playerIdMeta);
    }
    if (data.containsKey('joined_at')) {
      context.handle(
        _joinedAtMeta,
        joinedAt.isAcceptableOrUnknown(data['joined_at']!, _joinedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TournamentPlayer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TournamentPlayer(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      tournamentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tournament_id'],
      )!,
      playerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}player_id'],
      )!,
      joinedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}joined_at'],
      )!,
    );
  }

  @override
  $TournamentPlayersTable createAlias(String alias) {
    return $TournamentPlayersTable(attachedDatabase, alias);
  }
}

class TournamentPlayer extends DataClass
    implements Insertable<TournamentPlayer> {
  final String id;
  final String tournamentId;
  final String playerId;
  final DateTime joinedAt;
  const TournamentPlayer({
    required this.id,
    required this.tournamentId,
    required this.playerId,
    required this.joinedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['tournament_id'] = Variable<String>(tournamentId);
    map['player_id'] = Variable<String>(playerId);
    map['joined_at'] = Variable<DateTime>(joinedAt);
    return map;
  }

  TournamentPlayersCompanion toCompanion(bool nullToAbsent) {
    return TournamentPlayersCompanion(
      id: Value(id),
      tournamentId: Value(tournamentId),
      playerId: Value(playerId),
      joinedAt: Value(joinedAt),
    );
  }

  factory TournamentPlayer.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TournamentPlayer(
      id: serializer.fromJson<String>(json['id']),
      tournamentId: serializer.fromJson<String>(json['tournamentId']),
      playerId: serializer.fromJson<String>(json['playerId']),
      joinedAt: serializer.fromJson<DateTime>(json['joinedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'tournamentId': serializer.toJson<String>(tournamentId),
      'playerId': serializer.toJson<String>(playerId),
      'joinedAt': serializer.toJson<DateTime>(joinedAt),
    };
  }

  TournamentPlayer copyWith({
    String? id,
    String? tournamentId,
    String? playerId,
    DateTime? joinedAt,
  }) => TournamentPlayer(
    id: id ?? this.id,
    tournamentId: tournamentId ?? this.tournamentId,
    playerId: playerId ?? this.playerId,
    joinedAt: joinedAt ?? this.joinedAt,
  );
  TournamentPlayer copyWithCompanion(TournamentPlayersCompanion data) {
    return TournamentPlayer(
      id: data.id.present ? data.id.value : this.id,
      tournamentId: data.tournamentId.present
          ? data.tournamentId.value
          : this.tournamentId,
      playerId: data.playerId.present ? data.playerId.value : this.playerId,
      joinedAt: data.joinedAt.present ? data.joinedAt.value : this.joinedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TournamentPlayer(')
          ..write('id: $id, ')
          ..write('tournamentId: $tournamentId, ')
          ..write('playerId: $playerId, ')
          ..write('joinedAt: $joinedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, tournamentId, playerId, joinedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TournamentPlayer &&
          other.id == this.id &&
          other.tournamentId == this.tournamentId &&
          other.playerId == this.playerId &&
          other.joinedAt == this.joinedAt);
}

class TournamentPlayersCompanion extends UpdateCompanion<TournamentPlayer> {
  final Value<String> id;
  final Value<String> tournamentId;
  final Value<String> playerId;
  final Value<DateTime> joinedAt;
  final Value<int> rowid;
  const TournamentPlayersCompanion({
    this.id = const Value.absent(),
    this.tournamentId = const Value.absent(),
    this.playerId = const Value.absent(),
    this.joinedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TournamentPlayersCompanion.insert({
    required String id,
    required String tournamentId,
    required String playerId,
    this.joinedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       tournamentId = Value(tournamentId),
       playerId = Value(playerId);
  static Insertable<TournamentPlayer> custom({
    Expression<String>? id,
    Expression<String>? tournamentId,
    Expression<String>? playerId,
    Expression<DateTime>? joinedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (tournamentId != null) 'tournament_id': tournamentId,
      if (playerId != null) 'player_id': playerId,
      if (joinedAt != null) 'joined_at': joinedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TournamentPlayersCompanion copyWith({
    Value<String>? id,
    Value<String>? tournamentId,
    Value<String>? playerId,
    Value<DateTime>? joinedAt,
    Value<int>? rowid,
  }) {
    return TournamentPlayersCompanion(
      id: id ?? this.id,
      tournamentId: tournamentId ?? this.tournamentId,
      playerId: playerId ?? this.playerId,
      joinedAt: joinedAt ?? this.joinedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (tournamentId.present) {
      map['tournament_id'] = Variable<String>(tournamentId.value);
    }
    if (playerId.present) {
      map['player_id'] = Variable<String>(playerId.value);
    }
    if (joinedAt.present) {
      map['joined_at'] = Variable<DateTime>(joinedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TournamentPlayersCompanion(')
          ..write('id: $id, ')
          ..write('tournamentId: $tournamentId, ')
          ..write('playerId: $playerId, ')
          ..write('joinedAt: $joinedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MatchesTable extends Matches with TableInfo<$MatchesTable, MatchData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MatchesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tournamentIdMeta = const VerificationMeta(
    'tournamentId',
  );
  @override
  late final GeneratedColumn<String> tournamentId = GeneratedColumn<String>(
    'tournament_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tournaments (id)',
    ),
  );
  static const VerificationMeta _matchNumberMeta = const VerificationMeta(
    'matchNumber',
  );
  @override
  late final GeneratedColumn<int> matchNumber = GeneratedColumn<int>(
    'match_number',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _playersCountMeta = const VerificationMeta(
    'playersCount',
  );
  @override
  late final GeneratedColumn<int> playersCount = GeneratedColumn<int>(
    'players_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _gameStateJsonMeta = const VerificationMeta(
    'gameStateJson',
  );
  @override
  late final GeneratedColumn<String> gameStateJson = GeneratedColumn<String>(
    'game_state_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _gameModeMeta = const VerificationMeta(
    'gameMode',
  );
  @override
  late final GeneratedColumn<String> gameMode = GeneratedColumn<String>(
    'game_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('fast'),
  );
  static const VerificationMeta _limitRoundsMeta = const VerificationMeta(
    'limitRounds',
  );
  @override
  late final GeneratedColumn<int> limitRounds = GeneratedColumn<int>(
    'limit_rounds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _limitMinutesMeta = const VerificationMeta(
    'limitMinutes',
  );
  @override
  late final GeneratedColumn<int> limitMinutes = GeneratedColumn<int>(
    'limit_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _summaryJsonMeta = const VerificationMeta(
    'summaryJson',
  );
  @override
  late final GeneratedColumn<String> summaryJson = GeneratedColumn<String>(
    'summary_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startingSeatMeta = const VerificationMeta(
    'startingSeat',
  );
  @override
  late final GeneratedColumn<int> startingSeat = GeneratedColumn<int>(
    'starting_seat',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _isFinalMeta = const VerificationMeta(
    'isFinal',
  );
  @override
  late final GeneratedColumn<bool> isFinal = GeneratedColumn<bool>(
    'is_final',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_final" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _seatColorsMeta = const VerificationMeta(
    'seatColors',
  );
  @override
  late final GeneratedColumn<String> seatColors = GeneratedColumn<String>(
    'seat_colors',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    tournamentId,
    matchNumber,
    status,
    createdAt,
    updatedAt,
    playersCount,
    gameStateJson,
    gameMode,
    limitRounds,
    limitMinutes,
    summaryJson,
    startingSeat,
    isFinal,
    seatColors,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'matches';
  @override
  VerificationContext validateIntegrity(
    Insertable<MatchData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('tournament_id')) {
      context.handle(
        _tournamentIdMeta,
        tournamentId.isAcceptableOrUnknown(
          data['tournament_id']!,
          _tournamentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_tournamentIdMeta);
    }
    if (data.containsKey('match_number')) {
      context.handle(
        _matchNumberMeta,
        matchNumber.isAcceptableOrUnknown(
          data['match_number']!,
          _matchNumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_matchNumberMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('players_count')) {
      context.handle(
        _playersCountMeta,
        playersCount.isAcceptableOrUnknown(
          data['players_count']!,
          _playersCountMeta,
        ),
      );
    }
    if (data.containsKey('game_state_json')) {
      context.handle(
        _gameStateJsonMeta,
        gameStateJson.isAcceptableOrUnknown(
          data['game_state_json']!,
          _gameStateJsonMeta,
        ),
      );
    }
    if (data.containsKey('game_mode')) {
      context.handle(
        _gameModeMeta,
        gameMode.isAcceptableOrUnknown(data['game_mode']!, _gameModeMeta),
      );
    }
    if (data.containsKey('limit_rounds')) {
      context.handle(
        _limitRoundsMeta,
        limitRounds.isAcceptableOrUnknown(
          data['limit_rounds']!,
          _limitRoundsMeta,
        ),
      );
    }
    if (data.containsKey('limit_minutes')) {
      context.handle(
        _limitMinutesMeta,
        limitMinutes.isAcceptableOrUnknown(
          data['limit_minutes']!,
          _limitMinutesMeta,
        ),
      );
    }
    if (data.containsKey('summary_json')) {
      context.handle(
        _summaryJsonMeta,
        summaryJson.isAcceptableOrUnknown(
          data['summary_json']!,
          _summaryJsonMeta,
        ),
      );
    }
    if (data.containsKey('starting_seat')) {
      context.handle(
        _startingSeatMeta,
        startingSeat.isAcceptableOrUnknown(
          data['starting_seat']!,
          _startingSeatMeta,
        ),
      );
    }
    if (data.containsKey('is_final')) {
      context.handle(
        _isFinalMeta,
        isFinal.isAcceptableOrUnknown(data['is_final']!, _isFinalMeta),
      );
    }
    if (data.containsKey('seat_colors')) {
      context.handle(
        _seatColorsMeta,
        seatColors.isAcceptableOrUnknown(data['seat_colors']!, _seatColorsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MatchData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MatchData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      tournamentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tournament_id'],
      )!,
      matchNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}match_number'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      playersCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}players_count'],
      )!,
      gameStateJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}game_state_json'],
      ),
      gameMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}game_mode'],
      )!,
      limitRounds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}limit_rounds'],
      ),
      limitMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}limit_minutes'],
      ),
      summaryJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary_json'],
      ),
      startingSeat: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starting_seat'],
      )!,
      isFinal: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_final'],
      )!,
      seatColors: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}seat_colors'],
      ),
    );
  }

  @override
  $MatchesTable createAlias(String alias) {
    return $MatchesTable(attachedDatabase, alias);
  }
}

class MatchData extends DataClass implements Insertable<MatchData> {
  /// Match ID (UUID)
  final String id;

  /// Tournament ID
  final String tournamentId;

  /// رقم المباراة داخل البطولة (1, 2, 3, ...).
  /// يتم تعيينه تلقائيًا عند الإنشاء.
  final int matchNumber;

  /// pending
  /// playing
  /// finished
  /// cancelled
  final String status;

  /// Created At
  final DateTime createdAt;

  /// Updated At
  final DateTime updatedAt;

  /// Number of players
  final int playersCount;

  /// Serialized LudoGameState JSON.
  ///
  /// Null for matches that do not have a saved game state yet.
  final String? gameStateJson;

  /// GameMode id this match is played in. Added in schema 7; older
  /// matches are Fast. Declared last (ALTER TABLE ADD COLUMN appends).
  final String gameMode;

  /// Optional length limit (schema 9): full rounds, or minutes of play.
  /// Null = no limit.
  final int? limitRounds;
  final int? limitMinutes;

  /// The match log, written when the match finishes (schema 9): rounds,
  /// turns, play time, whether the limit ended it, and its notable
  /// moments. Null for matches finished before.
  final String? summaryJson;

  /// The seat that plays first (schema 10). Older matches all started
  /// with seat 1, which is the default.
  final int startingSeat;

  /// The tournament's final, played by its top players at the end. Its
  /// points do not count in the standings; its winner is the champion.
  final bool isFinal;

  /// The board colour of each seat in seat order, by LudoPlayerColor name
  /// ("yellow,red"), schema 13. Null = the default colours (2 players:
  /// green and blue; 3 or 4: green, yellow, blue, red). See SeatColors.
  final String? seatColors;
  const MatchData({
    required this.id,
    required this.tournamentId,
    required this.matchNumber,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.playersCount,
    this.gameStateJson,
    required this.gameMode,
    this.limitRounds,
    this.limitMinutes,
    this.summaryJson,
    required this.startingSeat,
    required this.isFinal,
    this.seatColors,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['tournament_id'] = Variable<String>(tournamentId);
    map['match_number'] = Variable<int>(matchNumber);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['players_count'] = Variable<int>(playersCount);
    if (!nullToAbsent || gameStateJson != null) {
      map['game_state_json'] = Variable<String>(gameStateJson);
    }
    map['game_mode'] = Variable<String>(gameMode);
    if (!nullToAbsent || limitRounds != null) {
      map['limit_rounds'] = Variable<int>(limitRounds);
    }
    if (!nullToAbsent || limitMinutes != null) {
      map['limit_minutes'] = Variable<int>(limitMinutes);
    }
    if (!nullToAbsent || summaryJson != null) {
      map['summary_json'] = Variable<String>(summaryJson);
    }
    map['starting_seat'] = Variable<int>(startingSeat);
    map['is_final'] = Variable<bool>(isFinal);
    if (!nullToAbsent || seatColors != null) {
      map['seat_colors'] = Variable<String>(seatColors);
    }
    return map;
  }

  MatchesCompanion toCompanion(bool nullToAbsent) {
    return MatchesCompanion(
      id: Value(id),
      tournamentId: Value(tournamentId),
      matchNumber: Value(matchNumber),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      playersCount: Value(playersCount),
      gameStateJson: gameStateJson == null && nullToAbsent
          ? const Value.absent()
          : Value(gameStateJson),
      gameMode: Value(gameMode),
      limitRounds: limitRounds == null && nullToAbsent
          ? const Value.absent()
          : Value(limitRounds),
      limitMinutes: limitMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(limitMinutes),
      summaryJson: summaryJson == null && nullToAbsent
          ? const Value.absent()
          : Value(summaryJson),
      startingSeat: Value(startingSeat),
      isFinal: Value(isFinal),
      seatColors: seatColors == null && nullToAbsent
          ? const Value.absent()
          : Value(seatColors),
    );
  }

  factory MatchData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MatchData(
      id: serializer.fromJson<String>(json['id']),
      tournamentId: serializer.fromJson<String>(json['tournamentId']),
      matchNumber: serializer.fromJson<int>(json['matchNumber']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      playersCount: serializer.fromJson<int>(json['playersCount']),
      gameStateJson: serializer.fromJson<String?>(json['gameStateJson']),
      gameMode: serializer.fromJson<String>(json['gameMode']),
      limitRounds: serializer.fromJson<int?>(json['limitRounds']),
      limitMinutes: serializer.fromJson<int?>(json['limitMinutes']),
      summaryJson: serializer.fromJson<String?>(json['summaryJson']),
      startingSeat: serializer.fromJson<int>(json['startingSeat']),
      isFinal: serializer.fromJson<bool>(json['isFinal']),
      seatColors: serializer.fromJson<String?>(json['seatColors']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'tournamentId': serializer.toJson<String>(tournamentId),
      'matchNumber': serializer.toJson<int>(matchNumber),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'playersCount': serializer.toJson<int>(playersCount),
      'gameStateJson': serializer.toJson<String?>(gameStateJson),
      'gameMode': serializer.toJson<String>(gameMode),
      'limitRounds': serializer.toJson<int?>(limitRounds),
      'limitMinutes': serializer.toJson<int?>(limitMinutes),
      'summaryJson': serializer.toJson<String?>(summaryJson),
      'startingSeat': serializer.toJson<int>(startingSeat),
      'isFinal': serializer.toJson<bool>(isFinal),
      'seatColors': serializer.toJson<String?>(seatColors),
    };
  }

  MatchData copyWith({
    String? id,
    String? tournamentId,
    int? matchNumber,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? playersCount,
    Value<String?> gameStateJson = const Value.absent(),
    String? gameMode,
    Value<int?> limitRounds = const Value.absent(),
    Value<int?> limitMinutes = const Value.absent(),
    Value<String?> summaryJson = const Value.absent(),
    int? startingSeat,
    bool? isFinal,
    Value<String?> seatColors = const Value.absent(),
  }) => MatchData(
    id: id ?? this.id,
    tournamentId: tournamentId ?? this.tournamentId,
    matchNumber: matchNumber ?? this.matchNumber,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    playersCount: playersCount ?? this.playersCount,
    gameStateJson: gameStateJson.present
        ? gameStateJson.value
        : this.gameStateJson,
    gameMode: gameMode ?? this.gameMode,
    limitRounds: limitRounds.present ? limitRounds.value : this.limitRounds,
    limitMinutes: limitMinutes.present ? limitMinutes.value : this.limitMinutes,
    summaryJson: summaryJson.present ? summaryJson.value : this.summaryJson,
    startingSeat: startingSeat ?? this.startingSeat,
    isFinal: isFinal ?? this.isFinal,
    seatColors: seatColors.present ? seatColors.value : this.seatColors,
  );
  MatchData copyWithCompanion(MatchesCompanion data) {
    return MatchData(
      id: data.id.present ? data.id.value : this.id,
      tournamentId: data.tournamentId.present
          ? data.tournamentId.value
          : this.tournamentId,
      matchNumber: data.matchNumber.present
          ? data.matchNumber.value
          : this.matchNumber,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      playersCount: data.playersCount.present
          ? data.playersCount.value
          : this.playersCount,
      gameStateJson: data.gameStateJson.present
          ? data.gameStateJson.value
          : this.gameStateJson,
      gameMode: data.gameMode.present ? data.gameMode.value : this.gameMode,
      limitRounds: data.limitRounds.present
          ? data.limitRounds.value
          : this.limitRounds,
      limitMinutes: data.limitMinutes.present
          ? data.limitMinutes.value
          : this.limitMinutes,
      summaryJson: data.summaryJson.present
          ? data.summaryJson.value
          : this.summaryJson,
      startingSeat: data.startingSeat.present
          ? data.startingSeat.value
          : this.startingSeat,
      isFinal: data.isFinal.present ? data.isFinal.value : this.isFinal,
      seatColors: data.seatColors.present
          ? data.seatColors.value
          : this.seatColors,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MatchData(')
          ..write('id: $id, ')
          ..write('tournamentId: $tournamentId, ')
          ..write('matchNumber: $matchNumber, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('playersCount: $playersCount, ')
          ..write('gameStateJson: $gameStateJson, ')
          ..write('gameMode: $gameMode, ')
          ..write('limitRounds: $limitRounds, ')
          ..write('limitMinutes: $limitMinutes, ')
          ..write('summaryJson: $summaryJson, ')
          ..write('startingSeat: $startingSeat, ')
          ..write('isFinal: $isFinal, ')
          ..write('seatColors: $seatColors')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    tournamentId,
    matchNumber,
    status,
    createdAt,
    updatedAt,
    playersCount,
    gameStateJson,
    gameMode,
    limitRounds,
    limitMinutes,
    summaryJson,
    startingSeat,
    isFinal,
    seatColors,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MatchData &&
          other.id == this.id &&
          other.tournamentId == this.tournamentId &&
          other.matchNumber == this.matchNumber &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.playersCount == this.playersCount &&
          other.gameStateJson == this.gameStateJson &&
          other.gameMode == this.gameMode &&
          other.limitRounds == this.limitRounds &&
          other.limitMinutes == this.limitMinutes &&
          other.summaryJson == this.summaryJson &&
          other.startingSeat == this.startingSeat &&
          other.isFinal == this.isFinal &&
          other.seatColors == this.seatColors);
}

class MatchesCompanion extends UpdateCompanion<MatchData> {
  final Value<String> id;
  final Value<String> tournamentId;
  final Value<int> matchNumber;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> playersCount;
  final Value<String?> gameStateJson;
  final Value<String> gameMode;
  final Value<int?> limitRounds;
  final Value<int?> limitMinutes;
  final Value<String?> summaryJson;
  final Value<int> startingSeat;
  final Value<bool> isFinal;
  final Value<String?> seatColors;
  final Value<int> rowid;
  const MatchesCompanion({
    this.id = const Value.absent(),
    this.tournamentId = const Value.absent(),
    this.matchNumber = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.playersCount = const Value.absent(),
    this.gameStateJson = const Value.absent(),
    this.gameMode = const Value.absent(),
    this.limitRounds = const Value.absent(),
    this.limitMinutes = const Value.absent(),
    this.summaryJson = const Value.absent(),
    this.startingSeat = const Value.absent(),
    this.isFinal = const Value.absent(),
    this.seatColors = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MatchesCompanion.insert({
    required String id,
    required String tournamentId,
    required int matchNumber,
    required String status,
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.playersCount = const Value.absent(),
    this.gameStateJson = const Value.absent(),
    this.gameMode = const Value.absent(),
    this.limitRounds = const Value.absent(),
    this.limitMinutes = const Value.absent(),
    this.summaryJson = const Value.absent(),
    this.startingSeat = const Value.absent(),
    this.isFinal = const Value.absent(),
    this.seatColors = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       tournamentId = Value(tournamentId),
       matchNumber = Value(matchNumber),
       status = Value(status);
  static Insertable<MatchData> custom({
    Expression<String>? id,
    Expression<String>? tournamentId,
    Expression<int>? matchNumber,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? playersCount,
    Expression<String>? gameStateJson,
    Expression<String>? gameMode,
    Expression<int>? limitRounds,
    Expression<int>? limitMinutes,
    Expression<String>? summaryJson,
    Expression<int>? startingSeat,
    Expression<bool>? isFinal,
    Expression<String>? seatColors,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (tournamentId != null) 'tournament_id': tournamentId,
      if (matchNumber != null) 'match_number': matchNumber,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (playersCount != null) 'players_count': playersCount,
      if (gameStateJson != null) 'game_state_json': gameStateJson,
      if (gameMode != null) 'game_mode': gameMode,
      if (limitRounds != null) 'limit_rounds': limitRounds,
      if (limitMinutes != null) 'limit_minutes': limitMinutes,
      if (summaryJson != null) 'summary_json': summaryJson,
      if (startingSeat != null) 'starting_seat': startingSeat,
      if (isFinal != null) 'is_final': isFinal,
      if (seatColors != null) 'seat_colors': seatColors,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MatchesCompanion copyWith({
    Value<String>? id,
    Value<String>? tournamentId,
    Value<int>? matchNumber,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? playersCount,
    Value<String?>? gameStateJson,
    Value<String>? gameMode,
    Value<int?>? limitRounds,
    Value<int?>? limitMinutes,
    Value<String?>? summaryJson,
    Value<int>? startingSeat,
    Value<bool>? isFinal,
    Value<String?>? seatColors,
    Value<int>? rowid,
  }) {
    return MatchesCompanion(
      id: id ?? this.id,
      tournamentId: tournamentId ?? this.tournamentId,
      matchNumber: matchNumber ?? this.matchNumber,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      playersCount: playersCount ?? this.playersCount,
      gameStateJson: gameStateJson ?? this.gameStateJson,
      gameMode: gameMode ?? this.gameMode,
      limitRounds: limitRounds ?? this.limitRounds,
      limitMinutes: limitMinutes ?? this.limitMinutes,
      summaryJson: summaryJson ?? this.summaryJson,
      startingSeat: startingSeat ?? this.startingSeat,
      isFinal: isFinal ?? this.isFinal,
      seatColors: seatColors ?? this.seatColors,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (tournamentId.present) {
      map['tournament_id'] = Variable<String>(tournamentId.value);
    }
    if (matchNumber.present) {
      map['match_number'] = Variable<int>(matchNumber.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (playersCount.present) {
      map['players_count'] = Variable<int>(playersCount.value);
    }
    if (gameStateJson.present) {
      map['game_state_json'] = Variable<String>(gameStateJson.value);
    }
    if (gameMode.present) {
      map['game_mode'] = Variable<String>(gameMode.value);
    }
    if (limitRounds.present) {
      map['limit_rounds'] = Variable<int>(limitRounds.value);
    }
    if (limitMinutes.present) {
      map['limit_minutes'] = Variable<int>(limitMinutes.value);
    }
    if (summaryJson.present) {
      map['summary_json'] = Variable<String>(summaryJson.value);
    }
    if (startingSeat.present) {
      map['starting_seat'] = Variable<int>(startingSeat.value);
    }
    if (isFinal.present) {
      map['is_final'] = Variable<bool>(isFinal.value);
    }
    if (seatColors.present) {
      map['seat_colors'] = Variable<String>(seatColors.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MatchesCompanion(')
          ..write('id: $id, ')
          ..write('tournamentId: $tournamentId, ')
          ..write('matchNumber: $matchNumber, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('playersCount: $playersCount, ')
          ..write('gameStateJson: $gameStateJson, ')
          ..write('gameMode: $gameMode, ')
          ..write('limitRounds: $limitRounds, ')
          ..write('limitMinutes: $limitMinutes, ')
          ..write('summaryJson: $summaryJson, ')
          ..write('startingSeat: $startingSeat, ')
          ..write('isFinal: $isFinal, ')
          ..write('seatColors: $seatColors, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MatchPlayersTable extends MatchPlayers
    with TableInfo<$MatchPlayersTable, MatchPlayer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MatchPlayersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _matchIdMeta = const VerificationMeta(
    'matchId',
  );
  @override
  late final GeneratedColumn<String> matchId = GeneratedColumn<String>(
    'match_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES matches (id)',
    ),
  );
  static const VerificationMeta _playerIdMeta = const VerificationMeta(
    'playerId',
  );
  @override
  late final GeneratedColumn<String> playerId = GeneratedColumn<String>(
    'player_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES players (id)',
    ),
  );
  static const VerificationMeta _seatMeta = const VerificationMeta('seat');
  @override
  late final GeneratedColumn<int> seat = GeneratedColumn<int>(
    'seat',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rankMeta = const VerificationMeta('rank');
  @override
  late final GeneratedColumn<int> rank = GeneratedColumn<int>(
    'rank',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pointsMeta = const VerificationMeta('points');
  @override
  late final GeneratedColumn<int> points = GeneratedColumn<int>(
    'points',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _finishedMeta = const VerificationMeta(
    'finished',
  );
  @override
  late final GeneratedColumn<bool> finished = GeneratedColumn<bool>(
    'finished',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("finished" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _withdrawnMeta = const VerificationMeta(
    'withdrawn',
  );
  @override
  late final GeneratedColumn<bool> withdrawn = GeneratedColumn<bool>(
    'withdrawn',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("withdrawn" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    matchId,
    playerId,
    seat,
    rank,
    points,
    finished,
    withdrawn,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'match_players';
  @override
  VerificationContext validateIntegrity(
    Insertable<MatchPlayer> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('match_id')) {
      context.handle(
        _matchIdMeta,
        matchId.isAcceptableOrUnknown(data['match_id']!, _matchIdMeta),
      );
    } else if (isInserting) {
      context.missing(_matchIdMeta);
    }
    if (data.containsKey('player_id')) {
      context.handle(
        _playerIdMeta,
        playerId.isAcceptableOrUnknown(data['player_id']!, _playerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playerIdMeta);
    }
    if (data.containsKey('seat')) {
      context.handle(
        _seatMeta,
        seat.isAcceptableOrUnknown(data['seat']!, _seatMeta),
      );
    } else if (isInserting) {
      context.missing(_seatMeta);
    }
    if (data.containsKey('rank')) {
      context.handle(
        _rankMeta,
        rank.isAcceptableOrUnknown(data['rank']!, _rankMeta),
      );
    }
    if (data.containsKey('points')) {
      context.handle(
        _pointsMeta,
        points.isAcceptableOrUnknown(data['points']!, _pointsMeta),
      );
    }
    if (data.containsKey('finished')) {
      context.handle(
        _finishedMeta,
        finished.isAcceptableOrUnknown(data['finished']!, _finishedMeta),
      );
    }
    if (data.containsKey('withdrawn')) {
      context.handle(
        _withdrawnMeta,
        withdrawn.isAcceptableOrUnknown(data['withdrawn']!, _withdrawnMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MatchPlayer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MatchPlayer(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      matchId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}match_id'],
      )!,
      playerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}player_id'],
      )!,
      seat: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seat'],
      )!,
      rank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rank'],
      ),
      points: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}points'],
      )!,
      finished: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}finished'],
      )!,
      withdrawn: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}withdrawn'],
      )!,
    );
  }

  @override
  $MatchPlayersTable createAlias(String alias) {
    return $MatchPlayersTable(attachedDatabase, alias);
  }
}

class MatchPlayer extends DataClass implements Insertable<MatchPlayer> {
  final String id;
  final String matchId;
  final String playerId;

  /// ترتيب اللاعب داخل المباراة
  final int seat;

  /// ترتيبه بعد انتهاء المباراة
  final int? rank;

  /// النقاط التى حصل عليها
  final int points;

  /// هل اللاعب أنهى المباراة؟
  final bool finished;

  /// The player left this match before it ended (schema 12): last place
  /// with that place's normal points. Only this match; they stay in the
  /// tournament.
  final bool withdrawn;
  const MatchPlayer({
    required this.id,
    required this.matchId,
    required this.playerId,
    required this.seat,
    this.rank,
    required this.points,
    required this.finished,
    required this.withdrawn,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['match_id'] = Variable<String>(matchId);
    map['player_id'] = Variable<String>(playerId);
    map['seat'] = Variable<int>(seat);
    if (!nullToAbsent || rank != null) {
      map['rank'] = Variable<int>(rank);
    }
    map['points'] = Variable<int>(points);
    map['finished'] = Variable<bool>(finished);
    map['withdrawn'] = Variable<bool>(withdrawn);
    return map;
  }

  MatchPlayersCompanion toCompanion(bool nullToAbsent) {
    return MatchPlayersCompanion(
      id: Value(id),
      matchId: Value(matchId),
      playerId: Value(playerId),
      seat: Value(seat),
      rank: rank == null && nullToAbsent ? const Value.absent() : Value(rank),
      points: Value(points),
      finished: Value(finished),
      withdrawn: Value(withdrawn),
    );
  }

  factory MatchPlayer.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MatchPlayer(
      id: serializer.fromJson<String>(json['id']),
      matchId: serializer.fromJson<String>(json['matchId']),
      playerId: serializer.fromJson<String>(json['playerId']),
      seat: serializer.fromJson<int>(json['seat']),
      rank: serializer.fromJson<int?>(json['rank']),
      points: serializer.fromJson<int>(json['points']),
      finished: serializer.fromJson<bool>(json['finished']),
      withdrawn: serializer.fromJson<bool>(json['withdrawn']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'matchId': serializer.toJson<String>(matchId),
      'playerId': serializer.toJson<String>(playerId),
      'seat': serializer.toJson<int>(seat),
      'rank': serializer.toJson<int?>(rank),
      'points': serializer.toJson<int>(points),
      'finished': serializer.toJson<bool>(finished),
      'withdrawn': serializer.toJson<bool>(withdrawn),
    };
  }

  MatchPlayer copyWith({
    String? id,
    String? matchId,
    String? playerId,
    int? seat,
    Value<int?> rank = const Value.absent(),
    int? points,
    bool? finished,
    bool? withdrawn,
  }) => MatchPlayer(
    id: id ?? this.id,
    matchId: matchId ?? this.matchId,
    playerId: playerId ?? this.playerId,
    seat: seat ?? this.seat,
    rank: rank.present ? rank.value : this.rank,
    points: points ?? this.points,
    finished: finished ?? this.finished,
    withdrawn: withdrawn ?? this.withdrawn,
  );
  MatchPlayer copyWithCompanion(MatchPlayersCompanion data) {
    return MatchPlayer(
      id: data.id.present ? data.id.value : this.id,
      matchId: data.matchId.present ? data.matchId.value : this.matchId,
      playerId: data.playerId.present ? data.playerId.value : this.playerId,
      seat: data.seat.present ? data.seat.value : this.seat,
      rank: data.rank.present ? data.rank.value : this.rank,
      points: data.points.present ? data.points.value : this.points,
      finished: data.finished.present ? data.finished.value : this.finished,
      withdrawn: data.withdrawn.present ? data.withdrawn.value : this.withdrawn,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MatchPlayer(')
          ..write('id: $id, ')
          ..write('matchId: $matchId, ')
          ..write('playerId: $playerId, ')
          ..write('seat: $seat, ')
          ..write('rank: $rank, ')
          ..write('points: $points, ')
          ..write('finished: $finished, ')
          ..write('withdrawn: $withdrawn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    matchId,
    playerId,
    seat,
    rank,
    points,
    finished,
    withdrawn,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MatchPlayer &&
          other.id == this.id &&
          other.matchId == this.matchId &&
          other.playerId == this.playerId &&
          other.seat == this.seat &&
          other.rank == this.rank &&
          other.points == this.points &&
          other.finished == this.finished &&
          other.withdrawn == this.withdrawn);
}

class MatchPlayersCompanion extends UpdateCompanion<MatchPlayer> {
  final Value<String> id;
  final Value<String> matchId;
  final Value<String> playerId;
  final Value<int> seat;
  final Value<int?> rank;
  final Value<int> points;
  final Value<bool> finished;
  final Value<bool> withdrawn;
  final Value<int> rowid;
  const MatchPlayersCompanion({
    this.id = const Value.absent(),
    this.matchId = const Value.absent(),
    this.playerId = const Value.absent(),
    this.seat = const Value.absent(),
    this.rank = const Value.absent(),
    this.points = const Value.absent(),
    this.finished = const Value.absent(),
    this.withdrawn = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MatchPlayersCompanion.insert({
    required String id,
    required String matchId,
    required String playerId,
    required int seat,
    this.rank = const Value.absent(),
    this.points = const Value.absent(),
    this.finished = const Value.absent(),
    this.withdrawn = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       matchId = Value(matchId),
       playerId = Value(playerId),
       seat = Value(seat);
  static Insertable<MatchPlayer> custom({
    Expression<String>? id,
    Expression<String>? matchId,
    Expression<String>? playerId,
    Expression<int>? seat,
    Expression<int>? rank,
    Expression<int>? points,
    Expression<bool>? finished,
    Expression<bool>? withdrawn,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (matchId != null) 'match_id': matchId,
      if (playerId != null) 'player_id': playerId,
      if (seat != null) 'seat': seat,
      if (rank != null) 'rank': rank,
      if (points != null) 'points': points,
      if (finished != null) 'finished': finished,
      if (withdrawn != null) 'withdrawn': withdrawn,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MatchPlayersCompanion copyWith({
    Value<String>? id,
    Value<String>? matchId,
    Value<String>? playerId,
    Value<int>? seat,
    Value<int?>? rank,
    Value<int>? points,
    Value<bool>? finished,
    Value<bool>? withdrawn,
    Value<int>? rowid,
  }) {
    return MatchPlayersCompanion(
      id: id ?? this.id,
      matchId: matchId ?? this.matchId,
      playerId: playerId ?? this.playerId,
      seat: seat ?? this.seat,
      rank: rank ?? this.rank,
      points: points ?? this.points,
      finished: finished ?? this.finished,
      withdrawn: withdrawn ?? this.withdrawn,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (matchId.present) {
      map['match_id'] = Variable<String>(matchId.value);
    }
    if (playerId.present) {
      map['player_id'] = Variable<String>(playerId.value);
    }
    if (seat.present) {
      map['seat'] = Variable<int>(seat.value);
    }
    if (rank.present) {
      map['rank'] = Variable<int>(rank.value);
    }
    if (points.present) {
      map['points'] = Variable<int>(points.value);
    }
    if (finished.present) {
      map['finished'] = Variable<bool>(finished.value);
    }
    if (withdrawn.present) {
      map['withdrawn'] = Variable<bool>(withdrawn.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MatchPlayersCompanion(')
          ..write('id: $id, ')
          ..write('matchId: $matchId, ')
          ..write('playerId: $playerId, ')
          ..write('seat: $seat, ')
          ..write('rank: $rank, ')
          ..write('points: $points, ')
          ..write('finished: $finished, ')
          ..write('withdrawn: $withdrawn, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MatchPlayerStatsTable extends MatchPlayerStats
    with TableInfo<$MatchPlayerStatsTable, MatchPlayerStatsData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MatchPlayerStatsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _matchIdMeta = const VerificationMeta(
    'matchId',
  );
  @override
  late final GeneratedColumn<String> matchId = GeneratedColumn<String>(
    'match_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES matches (id)',
    ),
  );
  static const VerificationMeta _playerIdMeta = const VerificationMeta(
    'playerId',
  );
  @override
  late final GeneratedColumn<String> playerId = GeneratedColumn<String>(
    'player_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES players (id)',
    ),
  );
  static const VerificationMeta _capturesMeta = const VerificationMeta(
    'captures',
  );
  @override
  late final GeneratedColumn<int> captures = GeneratedColumn<int>(
    'captures',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _timesCapturedMeta = const VerificationMeta(
    'timesCaptured',
  );
  @override
  late final GeneratedColumn<int> timesCaptured = GeneratedColumn<int>(
    'times_captured',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _sixesMeta = const VerificationMeta('sixes');
  @override
  late final GeneratedColumn<int> sixes = GeneratedColumn<int>(
    'sixes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _rollsMeta = const VerificationMeta('rolls');
  @override
  late final GeneratedColumn<int> rolls = GeneratedColumn<int>(
    'rolls',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _tokensHomeMeta = const VerificationMeta(
    'tokensHome',
  );
  @override
  late final GeneratedColumn<int> tokensHome = GeneratedColumn<int>(
    'tokens_home',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    matchId,
    playerId,
    captures,
    timesCaptured,
    sixes,
    rolls,
    tokensHome,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'match_player_stats';
  @override
  VerificationContext validateIntegrity(
    Insertable<MatchPlayerStatsData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('match_id')) {
      context.handle(
        _matchIdMeta,
        matchId.isAcceptableOrUnknown(data['match_id']!, _matchIdMeta),
      );
    } else if (isInserting) {
      context.missing(_matchIdMeta);
    }
    if (data.containsKey('player_id')) {
      context.handle(
        _playerIdMeta,
        playerId.isAcceptableOrUnknown(data['player_id']!, _playerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playerIdMeta);
    }
    if (data.containsKey('captures')) {
      context.handle(
        _capturesMeta,
        captures.isAcceptableOrUnknown(data['captures']!, _capturesMeta),
      );
    }
    if (data.containsKey('times_captured')) {
      context.handle(
        _timesCapturedMeta,
        timesCaptured.isAcceptableOrUnknown(
          data['times_captured']!,
          _timesCapturedMeta,
        ),
      );
    }
    if (data.containsKey('sixes')) {
      context.handle(
        _sixesMeta,
        sixes.isAcceptableOrUnknown(data['sixes']!, _sixesMeta),
      );
    }
    if (data.containsKey('rolls')) {
      context.handle(
        _rollsMeta,
        rolls.isAcceptableOrUnknown(data['rolls']!, _rollsMeta),
      );
    }
    if (data.containsKey('tokens_home')) {
      context.handle(
        _tokensHomeMeta,
        tokensHome.isAcceptableOrUnknown(data['tokens_home']!, _tokensHomeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {matchId, playerId};
  @override
  MatchPlayerStatsData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MatchPlayerStatsData(
      matchId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}match_id'],
      )!,
      playerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}player_id'],
      )!,
      captures: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}captures'],
      )!,
      timesCaptured: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}times_captured'],
      )!,
      sixes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sixes'],
      )!,
      rolls: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rolls'],
      )!,
      tokensHome: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tokens_home'],
      )!,
    );
  }

  @override
  $MatchPlayerStatsTable createAlias(String alias) {
    return $MatchPlayerStatsTable(attachedDatabase, alias);
  }
}

class MatchPlayerStatsData extends DataClass
    implements Insertable<MatchPlayerStatsData> {
  final String matchId;
  final String playerId;
  final int captures;
  final int timesCaptured;
  final int sixes;
  final int rolls;
  final int tokensHome;
  const MatchPlayerStatsData({
    required this.matchId,
    required this.playerId,
    required this.captures,
    required this.timesCaptured,
    required this.sixes,
    required this.rolls,
    required this.tokensHome,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['match_id'] = Variable<String>(matchId);
    map['player_id'] = Variable<String>(playerId);
    map['captures'] = Variable<int>(captures);
    map['times_captured'] = Variable<int>(timesCaptured);
    map['sixes'] = Variable<int>(sixes);
    map['rolls'] = Variable<int>(rolls);
    map['tokens_home'] = Variable<int>(tokensHome);
    return map;
  }

  MatchPlayerStatsCompanion toCompanion(bool nullToAbsent) {
    return MatchPlayerStatsCompanion(
      matchId: Value(matchId),
      playerId: Value(playerId),
      captures: Value(captures),
      timesCaptured: Value(timesCaptured),
      sixes: Value(sixes),
      rolls: Value(rolls),
      tokensHome: Value(tokensHome),
    );
  }

  factory MatchPlayerStatsData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MatchPlayerStatsData(
      matchId: serializer.fromJson<String>(json['matchId']),
      playerId: serializer.fromJson<String>(json['playerId']),
      captures: serializer.fromJson<int>(json['captures']),
      timesCaptured: serializer.fromJson<int>(json['timesCaptured']),
      sixes: serializer.fromJson<int>(json['sixes']),
      rolls: serializer.fromJson<int>(json['rolls']),
      tokensHome: serializer.fromJson<int>(json['tokensHome']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'matchId': serializer.toJson<String>(matchId),
      'playerId': serializer.toJson<String>(playerId),
      'captures': serializer.toJson<int>(captures),
      'timesCaptured': serializer.toJson<int>(timesCaptured),
      'sixes': serializer.toJson<int>(sixes),
      'rolls': serializer.toJson<int>(rolls),
      'tokensHome': serializer.toJson<int>(tokensHome),
    };
  }

  MatchPlayerStatsData copyWith({
    String? matchId,
    String? playerId,
    int? captures,
    int? timesCaptured,
    int? sixes,
    int? rolls,
    int? tokensHome,
  }) => MatchPlayerStatsData(
    matchId: matchId ?? this.matchId,
    playerId: playerId ?? this.playerId,
    captures: captures ?? this.captures,
    timesCaptured: timesCaptured ?? this.timesCaptured,
    sixes: sixes ?? this.sixes,
    rolls: rolls ?? this.rolls,
    tokensHome: tokensHome ?? this.tokensHome,
  );
  MatchPlayerStatsData copyWithCompanion(MatchPlayerStatsCompanion data) {
    return MatchPlayerStatsData(
      matchId: data.matchId.present ? data.matchId.value : this.matchId,
      playerId: data.playerId.present ? data.playerId.value : this.playerId,
      captures: data.captures.present ? data.captures.value : this.captures,
      timesCaptured: data.timesCaptured.present
          ? data.timesCaptured.value
          : this.timesCaptured,
      sixes: data.sixes.present ? data.sixes.value : this.sixes,
      rolls: data.rolls.present ? data.rolls.value : this.rolls,
      tokensHome: data.tokensHome.present
          ? data.tokensHome.value
          : this.tokensHome,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MatchPlayerStatsData(')
          ..write('matchId: $matchId, ')
          ..write('playerId: $playerId, ')
          ..write('captures: $captures, ')
          ..write('timesCaptured: $timesCaptured, ')
          ..write('sixes: $sixes, ')
          ..write('rolls: $rolls, ')
          ..write('tokensHome: $tokensHome')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    matchId,
    playerId,
    captures,
    timesCaptured,
    sixes,
    rolls,
    tokensHome,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MatchPlayerStatsData &&
          other.matchId == this.matchId &&
          other.playerId == this.playerId &&
          other.captures == this.captures &&
          other.timesCaptured == this.timesCaptured &&
          other.sixes == this.sixes &&
          other.rolls == this.rolls &&
          other.tokensHome == this.tokensHome);
}

class MatchPlayerStatsCompanion extends UpdateCompanion<MatchPlayerStatsData> {
  final Value<String> matchId;
  final Value<String> playerId;
  final Value<int> captures;
  final Value<int> timesCaptured;
  final Value<int> sixes;
  final Value<int> rolls;
  final Value<int> tokensHome;
  final Value<int> rowid;
  const MatchPlayerStatsCompanion({
    this.matchId = const Value.absent(),
    this.playerId = const Value.absent(),
    this.captures = const Value.absent(),
    this.timesCaptured = const Value.absent(),
    this.sixes = const Value.absent(),
    this.rolls = const Value.absent(),
    this.tokensHome = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MatchPlayerStatsCompanion.insert({
    required String matchId,
    required String playerId,
    this.captures = const Value.absent(),
    this.timesCaptured = const Value.absent(),
    this.sixes = const Value.absent(),
    this.rolls = const Value.absent(),
    this.tokensHome = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : matchId = Value(matchId),
       playerId = Value(playerId);
  static Insertable<MatchPlayerStatsData> custom({
    Expression<String>? matchId,
    Expression<String>? playerId,
    Expression<int>? captures,
    Expression<int>? timesCaptured,
    Expression<int>? sixes,
    Expression<int>? rolls,
    Expression<int>? tokensHome,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (matchId != null) 'match_id': matchId,
      if (playerId != null) 'player_id': playerId,
      if (captures != null) 'captures': captures,
      if (timesCaptured != null) 'times_captured': timesCaptured,
      if (sixes != null) 'sixes': sixes,
      if (rolls != null) 'rolls': rolls,
      if (tokensHome != null) 'tokens_home': tokensHome,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MatchPlayerStatsCompanion copyWith({
    Value<String>? matchId,
    Value<String>? playerId,
    Value<int>? captures,
    Value<int>? timesCaptured,
    Value<int>? sixes,
    Value<int>? rolls,
    Value<int>? tokensHome,
    Value<int>? rowid,
  }) {
    return MatchPlayerStatsCompanion(
      matchId: matchId ?? this.matchId,
      playerId: playerId ?? this.playerId,
      captures: captures ?? this.captures,
      timesCaptured: timesCaptured ?? this.timesCaptured,
      sixes: sixes ?? this.sixes,
      rolls: rolls ?? this.rolls,
      tokensHome: tokensHome ?? this.tokensHome,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (matchId.present) {
      map['match_id'] = Variable<String>(matchId.value);
    }
    if (playerId.present) {
      map['player_id'] = Variable<String>(playerId.value);
    }
    if (captures.present) {
      map['captures'] = Variable<int>(captures.value);
    }
    if (timesCaptured.present) {
      map['times_captured'] = Variable<int>(timesCaptured.value);
    }
    if (sixes.present) {
      map['sixes'] = Variable<int>(sixes.value);
    }
    if (rolls.present) {
      map['rolls'] = Variable<int>(rolls.value);
    }
    if (tokensHome.present) {
      map['tokens_home'] = Variable<int>(tokensHome.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MatchPlayerStatsCompanion(')
          ..write('matchId: $matchId, ')
          ..write('playerId: $playerId, ')
          ..write('captures: $captures, ')
          ..write('timesCaptured: $timesCaptured, ')
          ..write('sixes: $sixes, ')
          ..write('rolls: $rolls, ')
          ..write('tokensHome: $tokensHome, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $PlayersTable players = $PlayersTable(this);
  late final $TournamentsTable tournaments = $TournamentsTable(this);
  late final $TournamentPlayersTable tournamentPlayers =
      $TournamentPlayersTable(this);
  late final $MatchesTable matches = $MatchesTable(this);
  late final $MatchPlayersTable matchPlayers = $MatchPlayersTable(this);
  late final $MatchPlayerStatsTable matchPlayerStats = $MatchPlayerStatsTable(
    this,
  );
  late final Index idxTournamentPlayersPlayer = Index(
    'idx_tournament_players_player',
    'CREATE INDEX idx_tournament_players_player ON tournament_players (player_id)',
  );
  late final Index uxTournamentPlayersTournamentPlayer = Index(
    'ux_tournament_players_tournament_player',
    'CREATE UNIQUE INDEX ux_tournament_players_tournament_player ON tournament_players (tournament_id, player_id)',
  );
  late final Index idxMatchesTournament = Index(
    'idx_matches_tournament',
    'CREATE INDEX idx_matches_tournament ON matches (tournament_id)',
  );
  late final Index uxMatchesTournamentNumber = Index(
    'ux_matches_tournament_number',
    'CREATE UNIQUE INDEX ux_matches_tournament_number ON matches (tournament_id, match_number)',
  );
  late final Index idxMatchPlayersMatch = Index(
    'idx_match_players_match',
    'CREATE INDEX idx_match_players_match ON match_players (match_id)',
  );
  late final Index idxMatchPlayersPlayer = Index(
    'idx_match_players_player',
    'CREATE INDEX idx_match_players_player ON match_players (player_id)',
  );
  late final Index uxMatchPlayersMatchSeat = Index(
    'ux_match_players_match_seat',
    'CREATE UNIQUE INDEX ux_match_players_match_seat ON match_players (match_id, seat)',
  );
  late final Index uxMatchPlayersMatchPlayer = Index(
    'ux_match_players_match_player',
    'CREATE UNIQUE INDEX ux_match_players_match_player ON match_players (match_id, player_id)',
  );
  late final PlayerDao playerDao = PlayerDao(this as AppDatabase);
  late final TournamentDao tournamentDao = TournamentDao(this as AppDatabase);
  late final TournamentPlayerDao tournamentPlayerDao = TournamentPlayerDao(
    this as AppDatabase,
  );
  late final MatchDao matchDao = MatchDao(this as AppDatabase);
  late final MatchPlayerDao matchPlayerDao = MatchPlayerDao(
    this as AppDatabase,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    players,
    tournaments,
    tournamentPlayers,
    matches,
    matchPlayers,
    matchPlayerStats,
    idxTournamentPlayersPlayer,
    uxTournamentPlayersTournamentPlayer,
    idxMatchesTournament,
    uxMatchesTournamentNumber,
    idxMatchPlayersMatch,
    idxMatchPlayersPlayer,
    uxMatchPlayersMatchSeat,
    uxMatchPlayersMatchPlayer,
  ];
}

typedef $$PlayersTableCreateCompanionBuilder =
    PlayersCompanion Function({
      required String id,
      required String name,
      required String normalizedName,
      Value<String?> nickname,
      Value<String?> avatar,
      Value<String?> notes,
      Value<bool> isActive,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$PlayersTableUpdateCompanionBuilder =
    PlayersCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> normalizedName,
      Value<String?> nickname,
      Value<String?> avatar,
      Value<String?> notes,
      Value<bool> isActive,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

final class $$PlayersTableReferences
    extends BaseReferences<_$AppDatabase, $PlayersTable, Player> {
  $$PlayersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TournamentPlayersTable, List<TournamentPlayer>>
  _tournamentPlayersRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.tournamentPlayers,
        aliasName: 'players__id__tournament_players__player_id',
      );

  $$TournamentPlayersTableProcessedTableManager get tournamentPlayersRefs {
    final manager = $$TournamentPlayersTableTableManager(
      $_db,
      $_db.tournamentPlayers,
    ).filter((f) => f.playerId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _tournamentPlayersRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MatchPlayersTable, List<MatchPlayer>>
  _matchPlayersRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.matchPlayers,
    aliasName: 'players__id__match_players__player_id',
  );

  $$MatchPlayersTableProcessedTableManager get matchPlayersRefs {
    final manager = $$MatchPlayersTableTableManager(
      $_db,
      $_db.matchPlayers,
    ).filter((f) => f.playerId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_matchPlayersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MatchPlayerStatsTable, List<MatchPlayerStatsData>>
  _matchPlayerStatsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.matchPlayerStats,
    aliasName: 'players__id__match_player_stats__player_id',
  );

  $$MatchPlayerStatsTableProcessedTableManager get matchPlayerStatsRefs {
    final manager = $$MatchPlayerStatsTableTableManager(
      $_db,
      $_db.matchPlayerStats,
    ).filter((f) => f.playerId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _matchPlayerStatsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PlayersTableFilterComposer
    extends Composer<_$AppDatabase, $PlayersTable> {
  $$PlayersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get normalizedName => $composableBuilder(
    column: $table.normalizedName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get avatar => $composableBuilder(
    column: $table.avatar,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> tournamentPlayersRefs(
    Expression<bool> Function($$TournamentPlayersTableFilterComposer f) f,
  ) {
    final $$TournamentPlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tournamentPlayers,
      getReferencedColumn: (t) => t.playerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentPlayersTableFilterComposer(
            $db: $db,
            $table: $db.tournamentPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> matchPlayersRefs(
    Expression<bool> Function($$MatchPlayersTableFilterComposer f) f,
  ) {
    final $$MatchPlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayers,
      getReferencedColumn: (t) => t.playerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayersTableFilterComposer(
            $db: $db,
            $table: $db.matchPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> matchPlayerStatsRefs(
    Expression<bool> Function($$MatchPlayerStatsTableFilterComposer f) f,
  ) {
    final $$MatchPlayerStatsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayerStats,
      getReferencedColumn: (t) => t.playerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayerStatsTableFilterComposer(
            $db: $db,
            $table: $db.matchPlayerStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlayersTableOrderingComposer
    extends Composer<_$AppDatabase, $PlayersTable> {
  $$PlayersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get normalizedName => $composableBuilder(
    column: $table.normalizedName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get avatar => $composableBuilder(
    column: $table.avatar,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PlayersTableAnnotationComposer
    extends Composer<_$AppDatabase, $PlayersTable> {
  $$PlayersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get normalizedName => $composableBuilder(
    column: $table.normalizedName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nickname =>
      $composableBuilder(column: $table.nickname, builder: (column) => column);

  GeneratedColumn<String> get avatar =>
      $composableBuilder(column: $table.avatar, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> tournamentPlayersRefs<T extends Object>(
    Expression<T> Function($$TournamentPlayersTableAnnotationComposer a) f,
  ) {
    final $$TournamentPlayersTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.tournamentPlayers,
          getReferencedColumn: (t) => t.playerId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TournamentPlayersTableAnnotationComposer(
                $db: $db,
                $table: $db.tournamentPlayers,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> matchPlayersRefs<T extends Object>(
    Expression<T> Function($$MatchPlayersTableAnnotationComposer a) f,
  ) {
    final $$MatchPlayersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayers,
      getReferencedColumn: (t) => t.playerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayersTableAnnotationComposer(
            $db: $db,
            $table: $db.matchPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> matchPlayerStatsRefs<T extends Object>(
    Expression<T> Function($$MatchPlayerStatsTableAnnotationComposer a) f,
  ) {
    final $$MatchPlayerStatsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayerStats,
      getReferencedColumn: (t) => t.playerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayerStatsTableAnnotationComposer(
            $db: $db,
            $table: $db.matchPlayerStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlayersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PlayersTable,
          Player,
          $$PlayersTableFilterComposer,
          $$PlayersTableOrderingComposer,
          $$PlayersTableAnnotationComposer,
          $$PlayersTableCreateCompanionBuilder,
          $$PlayersTableUpdateCompanionBuilder,
          (Player, $$PlayersTableReferences),
          Player,
          PrefetchHooks Function({
            bool tournamentPlayersRefs,
            bool matchPlayersRefs,
            bool matchPlayerStatsRefs,
          })
        > {
  $$PlayersTableTableManager(_$AppDatabase db, $PlayersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlayersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlayersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlayersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> normalizedName = const Value.absent(),
                Value<String?> nickname = const Value.absent(),
                Value<String?> avatar = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlayersCompanion(
                id: id,
                name: name,
                normalizedName: normalizedName,
                nickname: nickname,
                avatar: avatar,
                notes: notes,
                isActive: isActive,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String normalizedName,
                Value<String?> nickname = const Value.absent(),
                Value<String?> avatar = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => PlayersCompanion.insert(
                id: id,
                name: name,
                normalizedName: normalizedName,
                nickname: nickname,
                avatar: avatar,
                notes: notes,
                isActive: isActive,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlayersTable, Player>(table),
                  $$PlayersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                tournamentPlayersRefs = false,
                matchPlayersRefs = false,
                matchPlayerStatsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (tournamentPlayersRefs) db.tournamentPlayers,
                    if (matchPlayersRefs) db.matchPlayers,
                    if (matchPlayerStatsRefs) db.matchPlayerStats,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (tournamentPlayersRefs)
                        await $_getPrefetchedDataByColumns<
                          Player,
                          $PlayersTable,
                          TournamentPlayer,
                          $TournamentPlayersTable
                        >(
                          currentTable: table,
                          referencedTable: $$PlayersTableReferences
                              ._tournamentPlayersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PlayersTableReferences(
                                db,
                                table,
                                p0,
                              ).tournamentPlayersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'player_id',
                          typedResults: items,
                        ),
                      if (matchPlayersRefs)
                        await $_getPrefetchedDataByColumns<
                          Player,
                          $PlayersTable,
                          MatchPlayer,
                          $MatchPlayersTable
                        >(
                          currentTable: table,
                          referencedTable: $$PlayersTableReferences
                              ._matchPlayersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PlayersTableReferences(
                                db,
                                table,
                                p0,
                              ).matchPlayersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'player_id',
                          typedResults: items,
                        ),
                      if (matchPlayerStatsRefs)
                        await $_getPrefetchedDataByColumns<
                          Player,
                          $PlayersTable,
                          MatchPlayerStatsData,
                          $MatchPlayerStatsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PlayersTableReferences
                              ._matchPlayerStatsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PlayersTableReferences(
                                db,
                                table,
                                p0,
                              ).matchPlayerStatsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'player_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$PlayersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PlayersTable,
      Player,
      $$PlayersTableFilterComposer,
      $$PlayersTableOrderingComposer,
      $$PlayersTableAnnotationComposer,
      $$PlayersTableCreateCompanionBuilder,
      $$PlayersTableUpdateCompanionBuilder,
      (Player, $$PlayersTableReferences),
      Player,
      PrefetchHooks Function({
        bool tournamentPlayersRefs,
        bool matchPlayersRefs,
        bool matchPlayerStatsRefs,
      })
    >;
typedef $$TournamentsTableCreateCompanionBuilder =
    TournamentsCompanion Function({
      required String id,
      required String name,
      required String status,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<String> gameModes,
      Value<String?> notes,
      Value<int> rowid,
    });
typedef $$TournamentsTableUpdateCompanionBuilder =
    TournamentsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<String> gameModes,
      Value<String?> notes,
      Value<int> rowid,
    });

final class $$TournamentsTableReferences
    extends BaseReferences<_$AppDatabase, $TournamentsTable, Tournament> {
  $$TournamentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TournamentPlayersTable, List<TournamentPlayer>>
  _tournamentPlayersRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.tournamentPlayers,
        aliasName: 'tournaments__id__tournament_players__tournament_id',
      );

  $$TournamentPlayersTableProcessedTableManager get tournamentPlayersRefs {
    final manager = $$TournamentPlayersTableTableManager(
      $_db,
      $_db.tournamentPlayers,
    ).filter((f) => f.tournamentId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _tournamentPlayersRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MatchesTable, List<MatchData>> _matchesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.matches,
    aliasName: 'tournaments__id__matches__tournament_id',
  );

  $$MatchesTableProcessedTableManager get matchesRefs {
    final manager = $$MatchesTableTableManager(
      $_db,
      $_db.matches,
    ).filter((f) => f.tournamentId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_matchesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TournamentsTableFilterComposer
    extends Composer<_$AppDatabase, $TournamentsTable> {
  $$TournamentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gameModes => $composableBuilder(
    column: $table.gameModes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> tournamentPlayersRefs(
    Expression<bool> Function($$TournamentPlayersTableFilterComposer f) f,
  ) {
    final $$TournamentPlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tournamentPlayers,
      getReferencedColumn: (t) => t.tournamentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentPlayersTableFilterComposer(
            $db: $db,
            $table: $db.tournamentPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> matchesRefs(
    Expression<bool> Function($$MatchesTableFilterComposer f) f,
  ) {
    final $$MatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.tournamentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableFilterComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TournamentsTableOrderingComposer
    extends Composer<_$AppDatabase, $TournamentsTable> {
  $$TournamentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gameModes => $composableBuilder(
    column: $table.gameModes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TournamentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TournamentsTable> {
  $$TournamentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get gameModes =>
      $composableBuilder(column: $table.gameModes, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  Expression<T> tournamentPlayersRefs<T extends Object>(
    Expression<T> Function($$TournamentPlayersTableAnnotationComposer a) f,
  ) {
    final $$TournamentPlayersTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.tournamentPlayers,
          getReferencedColumn: (t) => t.tournamentId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TournamentPlayersTableAnnotationComposer(
                $db: $db,
                $table: $db.tournamentPlayers,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> matchesRefs<T extends Object>(
    Expression<T> Function($$MatchesTableAnnotationComposer a) f,
  ) {
    final $$MatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.tournamentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TournamentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TournamentsTable,
          Tournament,
          $$TournamentsTableFilterComposer,
          $$TournamentsTableOrderingComposer,
          $$TournamentsTableAnnotationComposer,
          $$TournamentsTableCreateCompanionBuilder,
          $$TournamentsTableUpdateCompanionBuilder,
          (Tournament, $$TournamentsTableReferences),
          Tournament,
          PrefetchHooks Function({bool tournamentPlayersRefs, bool matchesRefs})
        > {
  $$TournamentsTableTableManager(_$AppDatabase db, $TournamentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TournamentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TournamentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TournamentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String> gameModes = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TournamentsCompanion(
                id: id,
                name: name,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                gameModes: gameModes,
                notes: notes,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String status,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<String> gameModes = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TournamentsCompanion.insert(
                id: id,
                name: name,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                gameModes: gameModes,
                notes: notes,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TournamentsTable, Tournament>(table),
                  $$TournamentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({tournamentPlayersRefs = false, matchesRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (tournamentPlayersRefs) db.tournamentPlayers,
                    if (matchesRefs) db.matches,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (tournamentPlayersRefs)
                        await $_getPrefetchedDataByColumns<
                          Tournament,
                          $TournamentsTable,
                          TournamentPlayer,
                          $TournamentPlayersTable
                        >(
                          currentTable: table,
                          referencedTable: $$TournamentsTableReferences
                              ._tournamentPlayersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TournamentsTableReferences(
                                db,
                                table,
                                p0,
                              ).tournamentPlayersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'tournament_id',
                          typedResults: items,
                        ),
                      if (matchesRefs)
                        await $_getPrefetchedDataByColumns<
                          Tournament,
                          $TournamentsTable,
                          MatchData,
                          $MatchesTable
                        >(
                          currentTable: table,
                          referencedTable: $$TournamentsTableReferences
                              ._matchesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TournamentsTableReferences(
                                db,
                                table,
                                p0,
                              ).matchesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'tournament_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$TournamentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TournamentsTable,
      Tournament,
      $$TournamentsTableFilterComposer,
      $$TournamentsTableOrderingComposer,
      $$TournamentsTableAnnotationComposer,
      $$TournamentsTableCreateCompanionBuilder,
      $$TournamentsTableUpdateCompanionBuilder,
      (Tournament, $$TournamentsTableReferences),
      Tournament,
      PrefetchHooks Function({bool tournamentPlayersRefs, bool matchesRefs})
    >;
typedef $$TournamentPlayersTableCreateCompanionBuilder =
    TournamentPlayersCompanion Function({
      required String id,
      required String tournamentId,
      required String playerId,
      Value<DateTime> joinedAt,
      Value<int> rowid,
    });
typedef $$TournamentPlayersTableUpdateCompanionBuilder =
    TournamentPlayersCompanion Function({
      Value<String> id,
      Value<String> tournamentId,
      Value<String> playerId,
      Value<DateTime> joinedAt,
      Value<int> rowid,
    });

final class $$TournamentPlayersTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TournamentPlayersTable,
          TournamentPlayer
        > {
  $$TournamentPlayersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TournamentsTable _tournamentIdTable(_$AppDatabase db) => db
      .tournaments
      .createAlias('tournament_players__tournament_id__tournaments__id');

  $$TournamentsTableProcessedTableManager get tournamentId {
    final $_column = $_itemColumn<String>('tournament_id')!;

    final manager = $$TournamentsTableTableManager(
      $_db,
      $_db.tournaments,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_tournamentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PlayersTable _playerIdTable(_$AppDatabase db) =>
      db.players.createAlias('tournament_players__player_id__players__id');

  $$PlayersTableProcessedTableManager get playerId {
    final $_column = $_itemColumn<String>('player_id')!;

    final manager = $$PlayersTableTableManager(
      $_db,
      $_db.players,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playerIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TournamentPlayersTableFilterComposer
    extends Composer<_$AppDatabase, $TournamentPlayersTable> {
  $$TournamentPlayersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$TournamentsTableFilterComposer get tournamentId {
    final $$TournamentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableFilterComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableFilterComposer get playerId {
    final $$PlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableFilterComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TournamentPlayersTableOrderingComposer
    extends Composer<_$AppDatabase, $TournamentPlayersTable> {
  $$TournamentPlayersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$TournamentsTableOrderingComposer get tournamentId {
    final $$TournamentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableOrderingComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableOrderingComposer get playerId {
    final $$PlayersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableOrderingComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TournamentPlayersTableAnnotationComposer
    extends Composer<_$AppDatabase, $TournamentPlayersTable> {
  $$TournamentPlayersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get joinedAt =>
      $composableBuilder(column: $table.joinedAt, builder: (column) => column);

  $$TournamentsTableAnnotationComposer get tournamentId {
    final $$TournamentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableAnnotationComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableAnnotationComposer get playerId {
    final $$PlayersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableAnnotationComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TournamentPlayersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TournamentPlayersTable,
          TournamentPlayer,
          $$TournamentPlayersTableFilterComposer,
          $$TournamentPlayersTableOrderingComposer,
          $$TournamentPlayersTableAnnotationComposer,
          $$TournamentPlayersTableCreateCompanionBuilder,
          $$TournamentPlayersTableUpdateCompanionBuilder,
          (TournamentPlayer, $$TournamentPlayersTableReferences),
          TournamentPlayer,
          PrefetchHooks Function({bool tournamentId, bool playerId})
        > {
  $$TournamentPlayersTableTableManager(
    _$AppDatabase db,
    $TournamentPlayersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TournamentPlayersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TournamentPlayersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TournamentPlayersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> tournamentId = const Value.absent(),
                Value<String> playerId = const Value.absent(),
                Value<DateTime> joinedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TournamentPlayersCompanion(
                id: id,
                tournamentId: tournamentId,
                playerId: playerId,
                joinedAt: joinedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String tournamentId,
                required String playerId,
                Value<DateTime> joinedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TournamentPlayersCompanion.insert(
                id: id,
                tournamentId: tournamentId,
                playerId: playerId,
                joinedAt: joinedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TournamentPlayersTable, TournamentPlayer>(table),
                  $$TournamentPlayersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({tournamentId = false, playerId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (tournamentId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.tournamentId,
                                referencedTable:
                                    $$TournamentPlayersTableReferences
                                        ._tournamentIdTable(db),
                                referencedColumn:
                                    $$TournamentPlayersTableReferences
                                        ._tournamentIdTable(db)
                                        .id,
                              )
                              as T;
                    }
                    if (playerId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.playerId,
                                referencedTable:
                                    $$TournamentPlayersTableReferences
                                        ._playerIdTable(db),
                                referencedColumn:
                                    $$TournamentPlayersTableReferences
                                        ._playerIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TournamentPlayersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TournamentPlayersTable,
      TournamentPlayer,
      $$TournamentPlayersTableFilterComposer,
      $$TournamentPlayersTableOrderingComposer,
      $$TournamentPlayersTableAnnotationComposer,
      $$TournamentPlayersTableCreateCompanionBuilder,
      $$TournamentPlayersTableUpdateCompanionBuilder,
      (TournamentPlayer, $$TournamentPlayersTableReferences),
      TournamentPlayer,
      PrefetchHooks Function({bool tournamentId, bool playerId})
    >;
typedef $$MatchesTableCreateCompanionBuilder =
    MatchesCompanion Function({
      required String id,
      required String tournamentId,
      required int matchNumber,
      required String status,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> playersCount,
      Value<String?> gameStateJson,
      Value<String> gameMode,
      Value<int?> limitRounds,
      Value<int?> limitMinutes,
      Value<String?> summaryJson,
      Value<int> startingSeat,
      Value<bool> isFinal,
      Value<String?> seatColors,
      Value<int> rowid,
    });
typedef $$MatchesTableUpdateCompanionBuilder =
    MatchesCompanion Function({
      Value<String> id,
      Value<String> tournamentId,
      Value<int> matchNumber,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> playersCount,
      Value<String?> gameStateJson,
      Value<String> gameMode,
      Value<int?> limitRounds,
      Value<int?> limitMinutes,
      Value<String?> summaryJson,
      Value<int> startingSeat,
      Value<bool> isFinal,
      Value<String?> seatColors,
      Value<int> rowid,
    });

final class $$MatchesTableReferences
    extends BaseReferences<_$AppDatabase, $MatchesTable, MatchData> {
  $$MatchesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TournamentsTable _tournamentIdTable(_$AppDatabase db) =>
      db.tournaments.createAlias('matches__tournament_id__tournaments__id');

  $$TournamentsTableProcessedTableManager get tournamentId {
    final $_column = $_itemColumn<String>('tournament_id')!;

    final manager = $$TournamentsTableTableManager(
      $_db,
      $_db.tournaments,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_tournamentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$MatchPlayersTable, List<MatchPlayer>>
  _matchPlayersRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.matchPlayers,
    aliasName: 'matches__id__match_players__match_id',
  );

  $$MatchPlayersTableProcessedTableManager get matchPlayersRefs {
    final manager = $$MatchPlayersTableTableManager(
      $_db,
      $_db.matchPlayers,
    ).filter((f) => f.matchId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_matchPlayersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MatchPlayerStatsTable, List<MatchPlayerStatsData>>
  _matchPlayerStatsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.matchPlayerStats,
    aliasName: 'matches__id__match_player_stats__match_id',
  );

  $$MatchPlayerStatsTableProcessedTableManager get matchPlayerStatsRefs {
    final manager = $$MatchPlayerStatsTableTableManager(
      $_db,
      $_db.matchPlayerStats,
    ).filter((f) => f.matchId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _matchPlayerStatsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MatchesTableFilterComposer
    extends Composer<_$AppDatabase, $MatchesTable> {
  $$MatchesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get matchNumber => $composableBuilder(
    column: $table.matchNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get playersCount => $composableBuilder(
    column: $table.playersCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gameStateJson => $composableBuilder(
    column: $table.gameStateJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gameMode => $composableBuilder(
    column: $table.gameMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get limitRounds => $composableBuilder(
    column: $table.limitRounds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get limitMinutes => $composableBuilder(
    column: $table.limitMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startingSeat => $composableBuilder(
    column: $table.startingSeat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFinal => $composableBuilder(
    column: $table.isFinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get seatColors => $composableBuilder(
    column: $table.seatColors,
    builder: (column) => ColumnFilters(column),
  );

  $$TournamentsTableFilterComposer get tournamentId {
    final $$TournamentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableFilterComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> matchPlayersRefs(
    Expression<bool> Function($$MatchPlayersTableFilterComposer f) f,
  ) {
    final $$MatchPlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayers,
      getReferencedColumn: (t) => t.matchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayersTableFilterComposer(
            $db: $db,
            $table: $db.matchPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> matchPlayerStatsRefs(
    Expression<bool> Function($$MatchPlayerStatsTableFilterComposer f) f,
  ) {
    final $$MatchPlayerStatsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayerStats,
      getReferencedColumn: (t) => t.matchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayerStatsTableFilterComposer(
            $db: $db,
            $table: $db.matchPlayerStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MatchesTableOrderingComposer
    extends Composer<_$AppDatabase, $MatchesTable> {
  $$MatchesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get matchNumber => $composableBuilder(
    column: $table.matchNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get playersCount => $composableBuilder(
    column: $table.playersCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gameStateJson => $composableBuilder(
    column: $table.gameStateJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gameMode => $composableBuilder(
    column: $table.gameMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get limitRounds => $composableBuilder(
    column: $table.limitRounds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get limitMinutes => $composableBuilder(
    column: $table.limitMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startingSeat => $composableBuilder(
    column: $table.startingSeat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFinal => $composableBuilder(
    column: $table.isFinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get seatColors => $composableBuilder(
    column: $table.seatColors,
    builder: (column) => ColumnOrderings(column),
  );

  $$TournamentsTableOrderingComposer get tournamentId {
    final $$TournamentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableOrderingComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MatchesTable> {
  $$MatchesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get matchNumber => $composableBuilder(
    column: $table.matchNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get playersCount => $composableBuilder(
    column: $table.playersCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get gameStateJson => $composableBuilder(
    column: $table.gameStateJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get gameMode =>
      $composableBuilder(column: $table.gameMode, builder: (column) => column);

  GeneratedColumn<int> get limitRounds => $composableBuilder(
    column: $table.limitRounds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get limitMinutes => $composableBuilder(
    column: $table.limitMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startingSeat => $composableBuilder(
    column: $table.startingSeat,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isFinal =>
      $composableBuilder(column: $table.isFinal, builder: (column) => column);

  GeneratedColumn<String> get seatColors => $composableBuilder(
    column: $table.seatColors,
    builder: (column) => column,
  );

  $$TournamentsTableAnnotationComposer get tournamentId {
    final $$TournamentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tournamentId,
      referencedTable: $db.tournaments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TournamentsTableAnnotationComposer(
            $db: $db,
            $table: $db.tournaments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> matchPlayersRefs<T extends Object>(
    Expression<T> Function($$MatchPlayersTableAnnotationComposer a) f,
  ) {
    final $$MatchPlayersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayers,
      getReferencedColumn: (t) => t.matchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayersTableAnnotationComposer(
            $db: $db,
            $table: $db.matchPlayers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> matchPlayerStatsRefs<T extends Object>(
    Expression<T> Function($$MatchPlayerStatsTableAnnotationComposer a) f,
  ) {
    final $$MatchPlayerStatsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.matchPlayerStats,
      getReferencedColumn: (t) => t.matchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchPlayerStatsTableAnnotationComposer(
            $db: $db,
            $table: $db.matchPlayerStats,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MatchesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MatchesTable,
          MatchData,
          $$MatchesTableFilterComposer,
          $$MatchesTableOrderingComposer,
          $$MatchesTableAnnotationComposer,
          $$MatchesTableCreateCompanionBuilder,
          $$MatchesTableUpdateCompanionBuilder,
          (MatchData, $$MatchesTableReferences),
          MatchData,
          PrefetchHooks Function({
            bool tournamentId,
            bool matchPlayersRefs,
            bool matchPlayerStatsRefs,
          })
        > {
  $$MatchesTableTableManager(_$AppDatabase db, $MatchesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MatchesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MatchesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MatchesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> tournamentId = const Value.absent(),
                Value<int> matchNumber = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> playersCount = const Value.absent(),
                Value<String?> gameStateJson = const Value.absent(),
                Value<String> gameMode = const Value.absent(),
                Value<int?> limitRounds = const Value.absent(),
                Value<int?> limitMinutes = const Value.absent(),
                Value<String?> summaryJson = const Value.absent(),
                Value<int> startingSeat = const Value.absent(),
                Value<bool> isFinal = const Value.absent(),
                Value<String?> seatColors = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchesCompanion(
                id: id,
                tournamentId: tournamentId,
                matchNumber: matchNumber,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                playersCount: playersCount,
                gameStateJson: gameStateJson,
                gameMode: gameMode,
                limitRounds: limitRounds,
                limitMinutes: limitMinutes,
                summaryJson: summaryJson,
                startingSeat: startingSeat,
                isFinal: isFinal,
                seatColors: seatColors,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String tournamentId,
                required int matchNumber,
                required String status,
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> playersCount = const Value.absent(),
                Value<String?> gameStateJson = const Value.absent(),
                Value<String> gameMode = const Value.absent(),
                Value<int?> limitRounds = const Value.absent(),
                Value<int?> limitMinutes = const Value.absent(),
                Value<String?> summaryJson = const Value.absent(),
                Value<int> startingSeat = const Value.absent(),
                Value<bool> isFinal = const Value.absent(),
                Value<String?> seatColors = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchesCompanion.insert(
                id: id,
                tournamentId: tournamentId,
                matchNumber: matchNumber,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                playersCount: playersCount,
                gameStateJson: gameStateJson,
                gameMode: gameMode,
                limitRounds: limitRounds,
                limitMinutes: limitMinutes,
                summaryJson: summaryJson,
                startingSeat: startingSeat,
                isFinal: isFinal,
                seatColors: seatColors,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MatchesTable, MatchData>(table),
                  $$MatchesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                tournamentId = false,
                matchPlayersRefs = false,
                matchPlayerStatsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (matchPlayersRefs) db.matchPlayers,
                    if (matchPlayerStatsRefs) db.matchPlayerStats,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (tournamentId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.tournamentId,
                                    referencedTable: $$MatchesTableReferences
                                        ._tournamentIdTable(db),
                                    referencedColumn: $$MatchesTableReferences
                                        ._tournamentIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (matchPlayersRefs)
                        await $_getPrefetchedDataByColumns<
                          MatchData,
                          $MatchesTable,
                          MatchPlayer,
                          $MatchPlayersTable
                        >(
                          currentTable: table,
                          referencedTable: $$MatchesTableReferences
                              ._matchPlayersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MatchesTableReferences(
                                db,
                                table,
                                p0,
                              ).matchPlayersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'match_id',
                          typedResults: items,
                        ),
                      if (matchPlayerStatsRefs)
                        await $_getPrefetchedDataByColumns<
                          MatchData,
                          $MatchesTable,
                          MatchPlayerStatsData,
                          $MatchPlayerStatsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MatchesTableReferences
                              ._matchPlayerStatsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MatchesTableReferences(
                                db,
                                table,
                                p0,
                              ).matchPlayerStatsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'match_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MatchesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MatchesTable,
      MatchData,
      $$MatchesTableFilterComposer,
      $$MatchesTableOrderingComposer,
      $$MatchesTableAnnotationComposer,
      $$MatchesTableCreateCompanionBuilder,
      $$MatchesTableUpdateCompanionBuilder,
      (MatchData, $$MatchesTableReferences),
      MatchData,
      PrefetchHooks Function({
        bool tournamentId,
        bool matchPlayersRefs,
        bool matchPlayerStatsRefs,
      })
    >;
typedef $$MatchPlayersTableCreateCompanionBuilder =
    MatchPlayersCompanion Function({
      required String id,
      required String matchId,
      required String playerId,
      required int seat,
      Value<int?> rank,
      Value<int> points,
      Value<bool> finished,
      Value<bool> withdrawn,
      Value<int> rowid,
    });
typedef $$MatchPlayersTableUpdateCompanionBuilder =
    MatchPlayersCompanion Function({
      Value<String> id,
      Value<String> matchId,
      Value<String> playerId,
      Value<int> seat,
      Value<int?> rank,
      Value<int> points,
      Value<bool> finished,
      Value<bool> withdrawn,
      Value<int> rowid,
    });

final class $$MatchPlayersTableReferences
    extends BaseReferences<_$AppDatabase, $MatchPlayersTable, MatchPlayer> {
  $$MatchPlayersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MatchesTable _matchIdTable(_$AppDatabase db) =>
      db.matches.createAlias('match_players__match_id__matches__id');

  $$MatchesTableProcessedTableManager get matchId {
    final $_column = $_itemColumn<String>('match_id')!;

    final manager = $$MatchesTableTableManager(
      $_db,
      $_db.matches,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_matchIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PlayersTable _playerIdTable(_$AppDatabase db) =>
      db.players.createAlias('match_players__player_id__players__id');

  $$PlayersTableProcessedTableManager get playerId {
    final $_column = $_itemColumn<String>('player_id')!;

    final manager = $$PlayersTableTableManager(
      $_db,
      $_db.players,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playerIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MatchPlayersTableFilterComposer
    extends Composer<_$AppDatabase, $MatchPlayersTable> {
  $$MatchPlayersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seat => $composableBuilder(
    column: $table.seat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rank => $composableBuilder(
    column: $table.rank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get finished => $composableBuilder(
    column: $table.finished,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get withdrawn => $composableBuilder(
    column: $table.withdrawn,
    builder: (column) => ColumnFilters(column),
  );

  $$MatchesTableFilterComposer get matchId {
    final $$MatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableFilterComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableFilterComposer get playerId {
    final $$PlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableFilterComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayersTableOrderingComposer
    extends Composer<_$AppDatabase, $MatchPlayersTable> {
  $$MatchPlayersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seat => $composableBuilder(
    column: $table.seat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rank => $composableBuilder(
    column: $table.rank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get finished => $composableBuilder(
    column: $table.finished,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get withdrawn => $composableBuilder(
    column: $table.withdrawn,
    builder: (column) => ColumnOrderings(column),
  );

  $$MatchesTableOrderingComposer get matchId {
    final $$MatchesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableOrderingComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableOrderingComposer get playerId {
    final $$PlayersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableOrderingComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayersTableAnnotationComposer
    extends Composer<_$AppDatabase, $MatchPlayersTable> {
  $$MatchPlayersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get seat =>
      $composableBuilder(column: $table.seat, builder: (column) => column);

  GeneratedColumn<int> get rank =>
      $composableBuilder(column: $table.rank, builder: (column) => column);

  GeneratedColumn<int> get points =>
      $composableBuilder(column: $table.points, builder: (column) => column);

  GeneratedColumn<bool> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => column);

  GeneratedColumn<bool> get withdrawn =>
      $composableBuilder(column: $table.withdrawn, builder: (column) => column);

  $$MatchesTableAnnotationComposer get matchId {
    final $$MatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableAnnotationComposer get playerId {
    final $$PlayersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableAnnotationComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MatchPlayersTable,
          MatchPlayer,
          $$MatchPlayersTableFilterComposer,
          $$MatchPlayersTableOrderingComposer,
          $$MatchPlayersTableAnnotationComposer,
          $$MatchPlayersTableCreateCompanionBuilder,
          $$MatchPlayersTableUpdateCompanionBuilder,
          (MatchPlayer, $$MatchPlayersTableReferences),
          MatchPlayer,
          PrefetchHooks Function({bool matchId, bool playerId})
        > {
  $$MatchPlayersTableTableManager(_$AppDatabase db, $MatchPlayersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MatchPlayersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MatchPlayersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MatchPlayersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> matchId = const Value.absent(),
                Value<String> playerId = const Value.absent(),
                Value<int> seat = const Value.absent(),
                Value<int?> rank = const Value.absent(),
                Value<int> points = const Value.absent(),
                Value<bool> finished = const Value.absent(),
                Value<bool> withdrawn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchPlayersCompanion(
                id: id,
                matchId: matchId,
                playerId: playerId,
                seat: seat,
                rank: rank,
                points: points,
                finished: finished,
                withdrawn: withdrawn,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String matchId,
                required String playerId,
                required int seat,
                Value<int?> rank = const Value.absent(),
                Value<int> points = const Value.absent(),
                Value<bool> finished = const Value.absent(),
                Value<bool> withdrawn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchPlayersCompanion.insert(
                id: id,
                matchId: matchId,
                playerId: playerId,
                seat: seat,
                rank: rank,
                points: points,
                finished: finished,
                withdrawn: withdrawn,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MatchPlayersTable, MatchPlayer>(table),
                  $$MatchPlayersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({matchId = false, playerId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (matchId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.matchId,
                                referencedTable: $$MatchPlayersTableReferences
                                    ._matchIdTable(db),
                                referencedColumn: $$MatchPlayersTableReferences
                                    ._matchIdTable(db)
                                    .id,
                              )
                              as T;
                    }
                    if (playerId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.playerId,
                                referencedTable: $$MatchPlayersTableReferences
                                    ._playerIdTable(db),
                                referencedColumn: $$MatchPlayersTableReferences
                                    ._playerIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MatchPlayersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MatchPlayersTable,
      MatchPlayer,
      $$MatchPlayersTableFilterComposer,
      $$MatchPlayersTableOrderingComposer,
      $$MatchPlayersTableAnnotationComposer,
      $$MatchPlayersTableCreateCompanionBuilder,
      $$MatchPlayersTableUpdateCompanionBuilder,
      (MatchPlayer, $$MatchPlayersTableReferences),
      MatchPlayer,
      PrefetchHooks Function({bool matchId, bool playerId})
    >;
typedef $$MatchPlayerStatsTableCreateCompanionBuilder =
    MatchPlayerStatsCompanion Function({
      required String matchId,
      required String playerId,
      Value<int> captures,
      Value<int> timesCaptured,
      Value<int> sixes,
      Value<int> rolls,
      Value<int> tokensHome,
      Value<int> rowid,
    });
typedef $$MatchPlayerStatsTableUpdateCompanionBuilder =
    MatchPlayerStatsCompanion Function({
      Value<String> matchId,
      Value<String> playerId,
      Value<int> captures,
      Value<int> timesCaptured,
      Value<int> sixes,
      Value<int> rolls,
      Value<int> tokensHome,
      Value<int> rowid,
    });

final class $$MatchPlayerStatsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $MatchPlayerStatsTable,
          MatchPlayerStatsData
        > {
  $$MatchPlayerStatsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MatchesTable _matchIdTable(_$AppDatabase db) =>
      db.matches.createAlias('match_player_stats__match_id__matches__id');

  $$MatchesTableProcessedTableManager get matchId {
    final $_column = $_itemColumn<String>('match_id')!;

    final manager = $$MatchesTableTableManager(
      $_db,
      $_db.matches,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_matchIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PlayersTable _playerIdTable(_$AppDatabase db) =>
      db.players.createAlias('match_player_stats__player_id__players__id');

  $$PlayersTableProcessedTableManager get playerId {
    final $_column = $_itemColumn<String>('player_id')!;

    final manager = $$PlayersTableTableManager(
      $_db,
      $_db.players,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playerIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MatchPlayerStatsTableFilterComposer
    extends Composer<_$AppDatabase, $MatchPlayerStatsTable> {
  $$MatchPlayerStatsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get captures => $composableBuilder(
    column: $table.captures,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get timesCaptured => $composableBuilder(
    column: $table.timesCaptured,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sixes => $composableBuilder(
    column: $table.sixes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rolls => $composableBuilder(
    column: $table.rolls,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get tokensHome => $composableBuilder(
    column: $table.tokensHome,
    builder: (column) => ColumnFilters(column),
  );

  $$MatchesTableFilterComposer get matchId {
    final $$MatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableFilterComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableFilterComposer get playerId {
    final $$PlayersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableFilterComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayerStatsTableOrderingComposer
    extends Composer<_$AppDatabase, $MatchPlayerStatsTable> {
  $$MatchPlayerStatsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get captures => $composableBuilder(
    column: $table.captures,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timesCaptured => $composableBuilder(
    column: $table.timesCaptured,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sixes => $composableBuilder(
    column: $table.sixes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rolls => $composableBuilder(
    column: $table.rolls,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get tokensHome => $composableBuilder(
    column: $table.tokensHome,
    builder: (column) => ColumnOrderings(column),
  );

  $$MatchesTableOrderingComposer get matchId {
    final $$MatchesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableOrderingComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableOrderingComposer get playerId {
    final $$PlayersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableOrderingComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayerStatsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MatchPlayerStatsTable> {
  $$MatchPlayerStatsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get captures =>
      $composableBuilder(column: $table.captures, builder: (column) => column);

  GeneratedColumn<int> get timesCaptured => $composableBuilder(
    column: $table.timesCaptured,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sixes =>
      $composableBuilder(column: $table.sixes, builder: (column) => column);

  GeneratedColumn<int> get rolls =>
      $composableBuilder(column: $table.rolls, builder: (column) => column);

  GeneratedColumn<int> get tokensHome => $composableBuilder(
    column: $table.tokensHome,
    builder: (column) => column,
  );

  $$MatchesTableAnnotationComposer get matchId {
    final $$MatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.matchId,
      referencedTable: $db.matches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.matches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PlayersTableAnnotationComposer get playerId {
    final $$PlayersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playerId,
      referencedTable: $db.players,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlayersTableAnnotationComposer(
            $db: $db,
            $table: $db.players,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MatchPlayerStatsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MatchPlayerStatsTable,
          MatchPlayerStatsData,
          $$MatchPlayerStatsTableFilterComposer,
          $$MatchPlayerStatsTableOrderingComposer,
          $$MatchPlayerStatsTableAnnotationComposer,
          $$MatchPlayerStatsTableCreateCompanionBuilder,
          $$MatchPlayerStatsTableUpdateCompanionBuilder,
          (MatchPlayerStatsData, $$MatchPlayerStatsTableReferences),
          MatchPlayerStatsData,
          PrefetchHooks Function({bool matchId, bool playerId})
        > {
  $$MatchPlayerStatsTableTableManager(
    _$AppDatabase db,
    $MatchPlayerStatsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MatchPlayerStatsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MatchPlayerStatsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MatchPlayerStatsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> matchId = const Value.absent(),
                Value<String> playerId = const Value.absent(),
                Value<int> captures = const Value.absent(),
                Value<int> timesCaptured = const Value.absent(),
                Value<int> sixes = const Value.absent(),
                Value<int> rolls = const Value.absent(),
                Value<int> tokensHome = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchPlayerStatsCompanion(
                matchId: matchId,
                playerId: playerId,
                captures: captures,
                timesCaptured: timesCaptured,
                sixes: sixes,
                rolls: rolls,
                tokensHome: tokensHome,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String matchId,
                required String playerId,
                Value<int> captures = const Value.absent(),
                Value<int> timesCaptured = const Value.absent(),
                Value<int> sixes = const Value.absent(),
                Value<int> rolls = const Value.absent(),
                Value<int> tokensHome = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MatchPlayerStatsCompanion.insert(
                matchId: matchId,
                playerId: playerId,
                captures: captures,
                timesCaptured: timesCaptured,
                sixes: sixes,
                rolls: rolls,
                tokensHome: tokensHome,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MatchPlayerStatsTable, MatchPlayerStatsData>(
                    table,
                  ),
                  $$MatchPlayerStatsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({matchId = false, playerId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (matchId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.matchId,
                                referencedTable:
                                    $$MatchPlayerStatsTableReferences
                                        ._matchIdTable(db),
                                referencedColumn:
                                    $$MatchPlayerStatsTableReferences
                                        ._matchIdTable(db)
                                        .id,
                              )
                              as T;
                    }
                    if (playerId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.playerId,
                                referencedTable:
                                    $$MatchPlayerStatsTableReferences
                                        ._playerIdTable(db),
                                referencedColumn:
                                    $$MatchPlayerStatsTableReferences
                                        ._playerIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MatchPlayerStatsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MatchPlayerStatsTable,
      MatchPlayerStatsData,
      $$MatchPlayerStatsTableFilterComposer,
      $$MatchPlayerStatsTableOrderingComposer,
      $$MatchPlayerStatsTableAnnotationComposer,
      $$MatchPlayerStatsTableCreateCompanionBuilder,
      $$MatchPlayerStatsTableUpdateCompanionBuilder,
      (MatchPlayerStatsData, $$MatchPlayerStatsTableReferences),
      MatchPlayerStatsData,
      PrefetchHooks Function({bool matchId, bool playerId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$PlayersTableTableManager get players =>
      $$PlayersTableTableManager(_db, _db.players);
  $$TournamentsTableTableManager get tournaments =>
      $$TournamentsTableTableManager(_db, _db.tournaments);
  $$TournamentPlayersTableTableManager get tournamentPlayers =>
      $$TournamentPlayersTableTableManager(_db, _db.tournamentPlayers);
  $$MatchesTableTableManager get matches =>
      $$MatchesTableTableManager(_db, _db.matches);
  $$MatchPlayersTableTableManager get matchPlayers =>
      $$MatchPlayersTableTableManager(_db, _db.matchPlayers);
  $$MatchPlayerStatsTableTableManager get matchPlayerStats =>
      $$MatchPlayerStatsTableTableManager(_db, _db.matchPlayerStats);
}
