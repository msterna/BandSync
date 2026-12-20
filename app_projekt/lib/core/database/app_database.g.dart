// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $SongsTable extends Songs with TableInfo<$SongsTable, Song> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SongsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lyricsMeta = const VerificationMeta('lyrics');
  @override
  late final GeneratedColumn<String> lyrics = GeneratedColumn<String>(
    'lyrics',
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
  static const VerificationMeta _bpmMeta = const VerificationMeta('bpm');
  @override
  late final GeneratedColumn<int> bpm = GeneratedColumn<int>(
    'bpm',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _timeSignatureMeta = const VerificationMeta(
    'timeSignature',
  );
  @override
  late final GeneratedColumn<String> timeSignature = GeneratedColumn<String>(
    'time_signature',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('4/4'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    lyrics,
    createdAt,
    updatedAt,
    bpm,
    timeSignature,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'songs';
  @override
  VerificationContext validateIntegrity(
    Insertable<Song> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('lyrics')) {
      context.handle(
        _lyricsMeta,
        lyrics.isAcceptableOrUnknown(data['lyrics']!, _lyricsMeta),
      );
    } else if (isInserting) {
      context.missing(_lyricsMeta);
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
    if (data.containsKey('bpm')) {
      context.handle(
        _bpmMeta,
        bpm.isAcceptableOrUnknown(data['bpm']!, _bpmMeta),
      );
    }
    if (data.containsKey('time_signature')) {
      context.handle(
        _timeSignatureMeta,
        timeSignature.isAcceptableOrUnknown(
          data['time_signature']!,
          _timeSignatureMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Song map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Song(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      lyrics: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lyrics'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      bpm: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}bpm'],
      ),
      timeSignature: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}time_signature'],
      ),
    );
  }

  @override
  $SongsTable createAlias(String alias) {
    return $SongsTable(attachedDatabase, alias);
  }
}

class Song extends DataClass implements Insertable<Song> {
  final String id;
  final String title;
  final String lyrics;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? bpm;
  final String? timeSignature;
  const Song({
    required this.id,
    required this.title,
    required this.lyrics,
    required this.createdAt,
    required this.updatedAt,
    this.bpm,
    this.timeSignature,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['lyrics'] = Variable<String>(lyrics);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || bpm != null) {
      map['bpm'] = Variable<int>(bpm);
    }
    if (!nullToAbsent || timeSignature != null) {
      map['time_signature'] = Variable<String>(timeSignature);
    }
    return map;
  }

  SongsCompanion toCompanion(bool nullToAbsent) {
    return SongsCompanion(
      id: Value(id),
      title: Value(title),
      lyrics: Value(lyrics),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      bpm: bpm == null && nullToAbsent ? const Value.absent() : Value(bpm),
      timeSignature: timeSignature == null && nullToAbsent
          ? const Value.absent()
          : Value(timeSignature),
    );
  }

  factory Song.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Song(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      lyrics: serializer.fromJson<String>(json['lyrics']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      bpm: serializer.fromJson<int?>(json['bpm']),
      timeSignature: serializer.fromJson<String?>(json['timeSignature']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'lyrics': serializer.toJson<String>(lyrics),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'bpm': serializer.toJson<int?>(bpm),
      'timeSignature': serializer.toJson<String?>(timeSignature),
    };
  }

  Song copyWith({
    String? id,
    String? title,
    String? lyrics,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<int?> bpm = const Value.absent(),
    Value<String?> timeSignature = const Value.absent(),
  }) => Song(
    id: id ?? this.id,
    title: title ?? this.title,
    lyrics: lyrics ?? this.lyrics,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    bpm: bpm.present ? bpm.value : this.bpm,
    timeSignature: timeSignature.present
        ? timeSignature.value
        : this.timeSignature,
  );
  Song copyWithCompanion(SongsCompanion data) {
    return Song(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      lyrics: data.lyrics.present ? data.lyrics.value : this.lyrics,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      bpm: data.bpm.present ? data.bpm.value : this.bpm,
      timeSignature: data.timeSignature.present
          ? data.timeSignature.value
          : this.timeSignature,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Song(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('lyrics: $lyrics, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('bpm: $bpm, ')
          ..write('timeSignature: $timeSignature')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, lyrics, createdAt, updatedAt, bpm, timeSignature);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Song &&
          other.id == this.id &&
          other.title == this.title &&
          other.lyrics == this.lyrics &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.bpm == this.bpm &&
          other.timeSignature == this.timeSignature);
}

class SongsCompanion extends UpdateCompanion<Song> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> lyrics;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int?> bpm;
  final Value<String?> timeSignature;
  final Value<int> rowid;
  const SongsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.lyrics = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.bpm = const Value.absent(),
    this.timeSignature = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SongsCompanion.insert({
    required String id,
    required String title,
    required String lyrics,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.bpm = const Value.absent(),
    this.timeSignature = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       lyrics = Value(lyrics),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Song> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? lyrics,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? bpm,
    Expression<String>? timeSignature,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (lyrics != null) 'lyrics': lyrics,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (bpm != null) 'bpm': bpm,
      if (timeSignature != null) 'time_signature': timeSignature,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SongsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? lyrics,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int?>? bpm,
    Value<String?>? timeSignature,
    Value<int>? rowid,
  }) {
    return SongsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      lyrics: lyrics ?? this.lyrics,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      bpm: bpm ?? this.bpm,
      timeSignature: timeSignature ?? this.timeSignature,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (lyrics.present) {
      map['lyrics'] = Variable<String>(lyrics.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (bpm.present) {
      map['bpm'] = Variable<int>(bpm.value);
    }
    if (timeSignature.present) {
      map['time_signature'] = Variable<String>(timeSignature.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SongsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('lyrics: $lyrics, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('bpm: $bpm, ')
          ..write('timeSignature: $timeSignature, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AltTitlesTable extends AltTitles
    with TableInfo<$AltTitlesTable, AltTitle> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AltTitlesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<String> songId = GeneratedColumn<String>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _altTitleMeta = const VerificationMeta(
    'altTitle',
  );
  @override
  late final GeneratedColumn<String> altTitle = GeneratedColumn<String>(
    'alt_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [songId, altTitle];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'alt_titles';
  @override
  VerificationContext validateIntegrity(
    Insertable<AltTitle> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('alt_title')) {
      context.handle(
        _altTitleMeta,
        altTitle.isAcceptableOrUnknown(data['alt_title']!, _altTitleMeta),
      );
    } else if (isInserting) {
      context.missing(_altTitleMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {songId, altTitle};
  @override
  AltTitle map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AltTitle(
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}song_id'],
      )!,
      altTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}alt_title'],
      )!,
    );
  }

  @override
  $AltTitlesTable createAlias(String alias) {
    return $AltTitlesTable(attachedDatabase, alias);
  }
}

class AltTitle extends DataClass implements Insertable<AltTitle> {
  final String songId;
  final String altTitle;
  const AltTitle({required this.songId, required this.altTitle});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['song_id'] = Variable<String>(songId);
    map['alt_title'] = Variable<String>(altTitle);
    return map;
  }

  AltTitlesCompanion toCompanion(bool nullToAbsent) {
    return AltTitlesCompanion(songId: Value(songId), altTitle: Value(altTitle));
  }

  factory AltTitle.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AltTitle(
      songId: serializer.fromJson<String>(json['songId']),
      altTitle: serializer.fromJson<String>(json['altTitle']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'songId': serializer.toJson<String>(songId),
      'altTitle': serializer.toJson<String>(altTitle),
    };
  }

  AltTitle copyWith({String? songId, String? altTitle}) => AltTitle(
    songId: songId ?? this.songId,
    altTitle: altTitle ?? this.altTitle,
  );
  AltTitle copyWithCompanion(AltTitlesCompanion data) {
    return AltTitle(
      songId: data.songId.present ? data.songId.value : this.songId,
      altTitle: data.altTitle.present ? data.altTitle.value : this.altTitle,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AltTitle(')
          ..write('songId: $songId, ')
          ..write('altTitle: $altTitle')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(songId, altTitle);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AltTitle &&
          other.songId == this.songId &&
          other.altTitle == this.altTitle);
}

class AltTitlesCompanion extends UpdateCompanion<AltTitle> {
  final Value<String> songId;
  final Value<String> altTitle;
  final Value<int> rowid;
  const AltTitlesCompanion({
    this.songId = const Value.absent(),
    this.altTitle = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AltTitlesCompanion.insert({
    required String songId,
    required String altTitle,
    this.rowid = const Value.absent(),
  }) : songId = Value(songId),
       altTitle = Value(altTitle);
  static Insertable<AltTitle> custom({
    Expression<String>? songId,
    Expression<String>? altTitle,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (songId != null) 'song_id': songId,
      if (altTitle != null) 'alt_title': altTitle,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AltTitlesCompanion copyWith({
    Value<String>? songId,
    Value<String>? altTitle,
    Value<int>? rowid,
  }) {
    return AltTitlesCompanion(
      songId: songId ?? this.songId,
      altTitle: altTitle ?? this.altTitle,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (songId.present) {
      map['song_id'] = Variable<String>(songId.value);
    }
    if (altTitle.present) {
      map['alt_title'] = Variable<String>(altTitle.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AltTitlesCompanion(')
          ..write('songId: $songId, ')
          ..write('altTitle: $altTitle, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChordSetsTable extends ChordSets
    with TableInfo<$ChordSetsTable, ChordSet> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChordSetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<String> songId = GeneratedColumn<String>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _capoMeta = const VerificationMeta('capo');
  @override
  late final GeneratedColumn<int> capo = GeneratedColumn<int>(
    'capo',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chordsMeta = const VerificationMeta('chords');
  @override
  late final GeneratedColumn<String> chords = GeneratedColumn<String>(
    'chords',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDefaultMeta = const VerificationMeta(
    'isDefault',
  );
  @override
  late final GeneratedColumn<bool> isDefault = GeneratedColumn<bool>(
    'is_default',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_default" IN (0, 1))',
    ),
  );
  static const VerificationMeta _defaultProfileIdsMeta = const VerificationMeta(
    'defaultProfileIds',
  );
  @override
  late final GeneratedColumn<String> defaultProfileIds =
      GeneratedColumn<String>(
        'default_profile_ids',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _visibleProfileIdsMeta = const VerificationMeta(
    'visibleProfileIds',
  );
  @override
  late final GeneratedColumn<String> visibleProfileIds =
      GeneratedColumn<String>(
        'visible_profile_ids',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    songId,
    key,
    capo,
    chords,
    isDefault,
    defaultProfileIds,
    visibleProfileIds,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chord_sets';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChordSet> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('capo')) {
      context.handle(
        _capoMeta,
        capo.isAcceptableOrUnknown(data['capo']!, _capoMeta),
      );
    } else if (isInserting) {
      context.missing(_capoMeta);
    }
    if (data.containsKey('chords')) {
      context.handle(
        _chordsMeta,
        chords.isAcceptableOrUnknown(data['chords']!, _chordsMeta),
      );
    } else if (isInserting) {
      context.missing(_chordsMeta);
    }
    if (data.containsKey('is_default')) {
      context.handle(
        _isDefaultMeta,
        isDefault.isAcceptableOrUnknown(data['is_default']!, _isDefaultMeta),
      );
    } else if (isInserting) {
      context.missing(_isDefaultMeta);
    }
    if (data.containsKey('default_profile_ids')) {
      context.handle(
        _defaultProfileIdsMeta,
        defaultProfileIds.isAcceptableOrUnknown(
          data['default_profile_ids']!,
          _defaultProfileIdsMeta,
        ),
      );
    }
    if (data.containsKey('visible_profile_ids')) {
      context.handle(
        _visibleProfileIdsMeta,
        visibleProfileIds.isAcceptableOrUnknown(
          data['visible_profile_ids']!,
          _visibleProfileIdsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {songId, key, capo};
  @override
  ChordSet map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChordSet(
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}song_id'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      capo: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}capo'],
      )!,
      chords: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chords'],
      )!,
      isDefault: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_default'],
      )!,
      defaultProfileIds: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_profile_ids'],
      )!,
      visibleProfileIds: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visible_profile_ids'],
      ),
    );
  }

  @override
  $ChordSetsTable createAlias(String alias) {
    return $ChordSetsTable(attachedDatabase, alias);
  }
}

class ChordSet extends DataClass implements Insertable<ChordSet> {
  final String songId;
  final String key;
  final int capo;
  final String chords;
  final bool isDefault;
  final String defaultProfileIds;
  final String? visibleProfileIds;
  const ChordSet({
    required this.songId,
    required this.key,
    required this.capo,
    required this.chords,
    required this.isDefault,
    required this.defaultProfileIds,
    this.visibleProfileIds,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['song_id'] = Variable<String>(songId);
    map['key'] = Variable<String>(key);
    map['capo'] = Variable<int>(capo);
    map['chords'] = Variable<String>(chords);
    map['is_default'] = Variable<bool>(isDefault);
    map['default_profile_ids'] = Variable<String>(defaultProfileIds);
    if (!nullToAbsent || visibleProfileIds != null) {
      map['visible_profile_ids'] = Variable<String>(visibleProfileIds);
    }
    return map;
  }

  ChordSetsCompanion toCompanion(bool nullToAbsent) {
    return ChordSetsCompanion(
      songId: Value(songId),
      key: Value(key),
      capo: Value(capo),
      chords: Value(chords),
      isDefault: Value(isDefault),
      defaultProfileIds: Value(defaultProfileIds),
      visibleProfileIds: visibleProfileIds == null && nullToAbsent
          ? const Value.absent()
          : Value(visibleProfileIds),
    );
  }

  factory ChordSet.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChordSet(
      songId: serializer.fromJson<String>(json['songId']),
      key: serializer.fromJson<String>(json['key']),
      capo: serializer.fromJson<int>(json['capo']),
      chords: serializer.fromJson<String>(json['chords']),
      isDefault: serializer.fromJson<bool>(json['isDefault']),
      defaultProfileIds: serializer.fromJson<String>(json['defaultProfileIds']),
      visibleProfileIds: serializer.fromJson<String?>(
        json['visibleProfileIds'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'songId': serializer.toJson<String>(songId),
      'key': serializer.toJson<String>(key),
      'capo': serializer.toJson<int>(capo),
      'chords': serializer.toJson<String>(chords),
      'isDefault': serializer.toJson<bool>(isDefault),
      'defaultProfileIds': serializer.toJson<String>(defaultProfileIds),
      'visibleProfileIds': serializer.toJson<String?>(visibleProfileIds),
    };
  }

  ChordSet copyWith({
    String? songId,
    String? key,
    int? capo,
    String? chords,
    bool? isDefault,
    String? defaultProfileIds,
    Value<String?> visibleProfileIds = const Value.absent(),
  }) => ChordSet(
    songId: songId ?? this.songId,
    key: key ?? this.key,
    capo: capo ?? this.capo,
    chords: chords ?? this.chords,
    isDefault: isDefault ?? this.isDefault,
    defaultProfileIds: defaultProfileIds ?? this.defaultProfileIds,
    visibleProfileIds: visibleProfileIds.present
        ? visibleProfileIds.value
        : this.visibleProfileIds,
  );
  ChordSet copyWithCompanion(ChordSetsCompanion data) {
    return ChordSet(
      songId: data.songId.present ? data.songId.value : this.songId,
      key: data.key.present ? data.key.value : this.key,
      capo: data.capo.present ? data.capo.value : this.capo,
      chords: data.chords.present ? data.chords.value : this.chords,
      isDefault: data.isDefault.present ? data.isDefault.value : this.isDefault,
      defaultProfileIds: data.defaultProfileIds.present
          ? data.defaultProfileIds.value
          : this.defaultProfileIds,
      visibleProfileIds: data.visibleProfileIds.present
          ? data.visibleProfileIds.value
          : this.visibleProfileIds,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChordSet(')
          ..write('songId: $songId, ')
          ..write('key: $key, ')
          ..write('capo: $capo, ')
          ..write('chords: $chords, ')
          ..write('isDefault: $isDefault, ')
          ..write('defaultProfileIds: $defaultProfileIds, ')
          ..write('visibleProfileIds: $visibleProfileIds')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    songId,
    key,
    capo,
    chords,
    isDefault,
    defaultProfileIds,
    visibleProfileIds,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChordSet &&
          other.songId == this.songId &&
          other.key == this.key &&
          other.capo == this.capo &&
          other.chords == this.chords &&
          other.isDefault == this.isDefault &&
          other.defaultProfileIds == this.defaultProfileIds &&
          other.visibleProfileIds == this.visibleProfileIds);
}

class ChordSetsCompanion extends UpdateCompanion<ChordSet> {
  final Value<String> songId;
  final Value<String> key;
  final Value<int> capo;
  final Value<String> chords;
  final Value<bool> isDefault;
  final Value<String> defaultProfileIds;
  final Value<String?> visibleProfileIds;
  final Value<int> rowid;
  const ChordSetsCompanion({
    this.songId = const Value.absent(),
    this.key = const Value.absent(),
    this.capo = const Value.absent(),
    this.chords = const Value.absent(),
    this.isDefault = const Value.absent(),
    this.defaultProfileIds = const Value.absent(),
    this.visibleProfileIds = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChordSetsCompanion.insert({
    required String songId,
    required String key,
    required int capo,
    required String chords,
    required bool isDefault,
    this.defaultProfileIds = const Value.absent(),
    this.visibleProfileIds = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : songId = Value(songId),
       key = Value(key),
       capo = Value(capo),
       chords = Value(chords),
       isDefault = Value(isDefault);
  static Insertable<ChordSet> custom({
    Expression<String>? songId,
    Expression<String>? key,
    Expression<int>? capo,
    Expression<String>? chords,
    Expression<bool>? isDefault,
    Expression<String>? defaultProfileIds,
    Expression<String>? visibleProfileIds,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (songId != null) 'song_id': songId,
      if (key != null) 'key': key,
      if (capo != null) 'capo': capo,
      if (chords != null) 'chords': chords,
      if (isDefault != null) 'is_default': isDefault,
      if (defaultProfileIds != null) 'default_profile_ids': defaultProfileIds,
      if (visibleProfileIds != null) 'visible_profile_ids': visibleProfileIds,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChordSetsCompanion copyWith({
    Value<String>? songId,
    Value<String>? key,
    Value<int>? capo,
    Value<String>? chords,
    Value<bool>? isDefault,
    Value<String>? defaultProfileIds,
    Value<String?>? visibleProfileIds,
    Value<int>? rowid,
  }) {
    return ChordSetsCompanion(
      songId: songId ?? this.songId,
      key: key ?? this.key,
      capo: capo ?? this.capo,
      chords: chords ?? this.chords,
      isDefault: isDefault ?? this.isDefault,
      defaultProfileIds: defaultProfileIds ?? this.defaultProfileIds,
      visibleProfileIds: visibleProfileIds ?? this.visibleProfileIds,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (songId.present) {
      map['song_id'] = Variable<String>(songId.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (capo.present) {
      map['capo'] = Variable<int>(capo.value);
    }
    if (chords.present) {
      map['chords'] = Variable<String>(chords.value);
    }
    if (isDefault.present) {
      map['is_default'] = Variable<bool>(isDefault.value);
    }
    if (defaultProfileIds.present) {
      map['default_profile_ids'] = Variable<String>(defaultProfileIds.value);
    }
    if (visibleProfileIds.present) {
      map['visible_profile_ids'] = Variable<String>(visibleProfileIds.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChordSetsCompanion(')
          ..write('songId: $songId, ')
          ..write('key: $key, ')
          ..write('capo: $capo, ')
          ..write('chords: $chords, ')
          ..write('isDefault: $isDefault, ')
          ..write('defaultProfileIds: $defaultProfileIds, ')
          ..write('visibleProfileIds: $visibleProfileIds, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SongTagsTable extends SongTags with TableInfo<$SongTagsTable, SongTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SongTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<String> songId = GeneratedColumn<String>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _tagMeta = const VerificationMeta('tag');
  @override
  late final GeneratedColumn<String> tag = GeneratedColumn<String>(
    'tag',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [songId, tag];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'song_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<SongTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('tag')) {
      context.handle(
        _tagMeta,
        tag.isAcceptableOrUnknown(data['tag']!, _tagMeta),
      );
    } else if (isInserting) {
      context.missing(_tagMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {songId, tag};
  @override
  SongTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SongTag(
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}song_id'],
      )!,
      tag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag'],
      )!,
    );
  }

  @override
  $SongTagsTable createAlias(String alias) {
    return $SongTagsTable(attachedDatabase, alias);
  }
}

class SongTag extends DataClass implements Insertable<SongTag> {
  final String songId;
  final String tag;
  const SongTag({required this.songId, required this.tag});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['song_id'] = Variable<String>(songId);
    map['tag'] = Variable<String>(tag);
    return map;
  }

  SongTagsCompanion toCompanion(bool nullToAbsent) {
    return SongTagsCompanion(songId: Value(songId), tag: Value(tag));
  }

  factory SongTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SongTag(
      songId: serializer.fromJson<String>(json['songId']),
      tag: serializer.fromJson<String>(json['tag']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'songId': serializer.toJson<String>(songId),
      'tag': serializer.toJson<String>(tag),
    };
  }

  SongTag copyWith({String? songId, String? tag}) =>
      SongTag(songId: songId ?? this.songId, tag: tag ?? this.tag);
  SongTag copyWithCompanion(SongTagsCompanion data) {
    return SongTag(
      songId: data.songId.present ? data.songId.value : this.songId,
      tag: data.tag.present ? data.tag.value : this.tag,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SongTag(')
          ..write('songId: $songId, ')
          ..write('tag: $tag')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(songId, tag);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SongTag &&
          other.songId == this.songId &&
          other.tag == this.tag);
}

class SongTagsCompanion extends UpdateCompanion<SongTag> {
  final Value<String> songId;
  final Value<String> tag;
  final Value<int> rowid;
  const SongTagsCompanion({
    this.songId = const Value.absent(),
    this.tag = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SongTagsCompanion.insert({
    required String songId,
    required String tag,
    this.rowid = const Value.absent(),
  }) : songId = Value(songId),
       tag = Value(tag);
  static Insertable<SongTag> custom({
    Expression<String>? songId,
    Expression<String>? tag,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (songId != null) 'song_id': songId,
      if (tag != null) 'tag': tag,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SongTagsCompanion copyWith({
    Value<String>? songId,
    Value<String>? tag,
    Value<int>? rowid,
  }) {
    return SongTagsCompanion(
      songId: songId ?? this.songId,
      tag: tag ?? this.tag,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (songId.present) {
      map['song_id'] = Variable<String>(songId.value);
    }
    if (tag.present) {
      map['tag'] = Variable<String>(tag.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SongTagsCompanion(')
          ..write('songId: $songId, ')
          ..write('tag: $tag, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MusicianProfilesTable extends MusicianProfiles
    with TableInfo<$MusicianProfilesTable, MusicianProfile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MusicianProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _profileIdMeta = const VerificationMeta(
    'profileId',
  );
  @override
  late final GeneratedColumn<String> profileId = GeneratedColumn<String>(
    'profile_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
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
  @override
  List<GeneratedColumn> get $columns => [profileId, role, name, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'musician_profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<MusicianProfile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('profile_id')) {
      context.handle(
        _profileIdMeta,
        profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta),
      );
    } else if (isInserting) {
      context.missing(_profileIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {profileId};
  @override
  MusicianProfile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MusicianProfile(
      profileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}profile_id'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $MusicianProfilesTable createAlias(String alias) {
    return $MusicianProfilesTable(attachedDatabase, alias);
  }
}

class MusicianProfile extends DataClass implements Insertable<MusicianProfile> {
  final String profileId;
  final String role;
  final String name;
  final DateTime createdAt;
  const MusicianProfile({
    required this.profileId,
    required this.role,
    required this.name,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['profile_id'] = Variable<String>(profileId);
    map['role'] = Variable<String>(role);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  MusicianProfilesCompanion toCompanion(bool nullToAbsent) {
    return MusicianProfilesCompanion(
      profileId: Value(profileId),
      role: Value(role),
      name: Value(name),
      createdAt: Value(createdAt),
    );
  }

  factory MusicianProfile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MusicianProfile(
      profileId: serializer.fromJson<String>(json['profileId']),
      role: serializer.fromJson<String>(json['role']),
      name: serializer.fromJson<String>(json['name']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'profileId': serializer.toJson<String>(profileId),
      'role': serializer.toJson<String>(role),
      'name': serializer.toJson<String>(name),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  MusicianProfile copyWith({
    String? profileId,
    String? role,
    String? name,
    DateTime? createdAt,
  }) => MusicianProfile(
    profileId: profileId ?? this.profileId,
    role: role ?? this.role,
    name: name ?? this.name,
    createdAt: createdAt ?? this.createdAt,
  );
  MusicianProfile copyWithCompanion(MusicianProfilesCompanion data) {
    return MusicianProfile(
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      role: data.role.present ? data.role.value : this.role,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MusicianProfile(')
          ..write('profileId: $profileId, ')
          ..write('role: $role, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(profileId, role, name, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MusicianProfile &&
          other.profileId == this.profileId &&
          other.role == this.role &&
          other.name == this.name &&
          other.createdAt == this.createdAt);
}

class MusicianProfilesCompanion extends UpdateCompanion<MusicianProfile> {
  final Value<String> profileId;
  final Value<String> role;
  final Value<String> name;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const MusicianProfilesCompanion({
    this.profileId = const Value.absent(),
    this.role = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MusicianProfilesCompanion.insert({
    required String profileId,
    required String role,
    required String name,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : profileId = Value(profileId),
       role = Value(role),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<MusicianProfile> custom({
    Expression<String>? profileId,
    Expression<String>? role,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (profileId != null) 'profile_id': profileId,
      if (role != null) 'role': role,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MusicianProfilesCompanion copyWith({
    Value<String>? profileId,
    Value<String>? role,
    Value<String>? name,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return MusicianProfilesCompanion(
      profileId: profileId ?? this.profileId,
      role: role ?? this.role,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (profileId.present) {
      map['profile_id'] = Variable<String>(profileId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MusicianProfilesCompanion(')
          ..write('profileId: $profileId, ')
          ..write('role: $role, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MusicianNotesTable extends MusicianNotes
    with TableInfo<$MusicianNotesTable, MusicianNote> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MusicianNotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<String> songId = GeneratedColumn<String>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _profileIdMeta = const VerificationMeta(
    'profileId',
  );
  @override
  late final GeneratedColumn<String> profileId = GeneratedColumn<String>(
    'profile_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES musician_profiles (profile_id)',
    ),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
  List<GeneratedColumn> get $columns => [songId, profileId, note, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'musician_notes';
  @override
  VerificationContext validateIntegrity(
    Insertable<MusicianNote> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('profile_id')) {
      context.handle(
        _profileIdMeta,
        profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta),
      );
    } else if (isInserting) {
      context.missing(_profileIdMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    } else if (isInserting) {
      context.missing(_noteMeta);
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
  Set<GeneratedColumn> get $primaryKey => {songId, profileId};
  @override
  MusicianNote map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MusicianNote(
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}song_id'],
      )!,
      profileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}profile_id'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $MusicianNotesTable createAlias(String alias) {
    return $MusicianNotesTable(attachedDatabase, alias);
  }
}

class MusicianNote extends DataClass implements Insertable<MusicianNote> {
  final String songId;
  final String profileId;
  final String note;
  final DateTime updatedAt;
  const MusicianNote({
    required this.songId,
    required this.profileId,
    required this.note,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['song_id'] = Variable<String>(songId);
    map['profile_id'] = Variable<String>(profileId);
    map['note'] = Variable<String>(note);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  MusicianNotesCompanion toCompanion(bool nullToAbsent) {
    return MusicianNotesCompanion(
      songId: Value(songId),
      profileId: Value(profileId),
      note: Value(note),
      updatedAt: Value(updatedAt),
    );
  }

  factory MusicianNote.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MusicianNote(
      songId: serializer.fromJson<String>(json['songId']),
      profileId: serializer.fromJson<String>(json['profileId']),
      note: serializer.fromJson<String>(json['note']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'songId': serializer.toJson<String>(songId),
      'profileId': serializer.toJson<String>(profileId),
      'note': serializer.toJson<String>(note),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  MusicianNote copyWith({
    String? songId,
    String? profileId,
    String? note,
    DateTime? updatedAt,
  }) => MusicianNote(
    songId: songId ?? this.songId,
    profileId: profileId ?? this.profileId,
    note: note ?? this.note,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  MusicianNote copyWithCompanion(MusicianNotesCompanion data) {
    return MusicianNote(
      songId: data.songId.present ? data.songId.value : this.songId,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      note: data.note.present ? data.note.value : this.note,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MusicianNote(')
          ..write('songId: $songId, ')
          ..write('profileId: $profileId, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(songId, profileId, note, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MusicianNote &&
          other.songId == this.songId &&
          other.profileId == this.profileId &&
          other.note == this.note &&
          other.updatedAt == this.updatedAt);
}

class MusicianNotesCompanion extends UpdateCompanion<MusicianNote> {
  final Value<String> songId;
  final Value<String> profileId;
  final Value<String> note;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const MusicianNotesCompanion({
    this.songId = const Value.absent(),
    this.profileId = const Value.absent(),
    this.note = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MusicianNotesCompanion.insert({
    required String songId,
    required String profileId,
    required String note,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : songId = Value(songId),
       profileId = Value(profileId),
       note = Value(note),
       updatedAt = Value(updatedAt);
  static Insertable<MusicianNote> custom({
    Expression<String>? songId,
    Expression<String>? profileId,
    Expression<String>? note,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (songId != null) 'song_id': songId,
      if (profileId != null) 'profile_id': profileId,
      if (note != null) 'note': note,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MusicianNotesCompanion copyWith({
    Value<String>? songId,
    Value<String>? profileId,
    Value<String>? note,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return MusicianNotesCompanion(
      songId: songId ?? this.songId,
      profileId: profileId ?? this.profileId,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (songId.present) {
      map['song_id'] = Variable<String>(songId.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<String>(profileId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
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
    return (StringBuffer('MusicianNotesCompanion(')
          ..write('songId: $songId, ')
          ..write('profileId: $profileId, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SongsTable songs = $SongsTable(this);
  late final $AltTitlesTable altTitles = $AltTitlesTable(this);
  late final $ChordSetsTable chordSets = $ChordSetsTable(this);
  late final $SongTagsTable songTags = $SongTagsTable(this);
  late final $MusicianProfilesTable musicianProfiles = $MusicianProfilesTable(
    this,
  );
  late final $MusicianNotesTable musicianNotes = $MusicianNotesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    songs,
    altTitles,
    chordSets,
    songTags,
    musicianProfiles,
    musicianNotes,
  ];
}

typedef $$SongsTableCreateCompanionBuilder = SongsCompanion Function({
  required String id,
  required String title,
  required String lyrics,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int?> bpm,
  Value<String?> timeSignature,
  Value<int> rowid,
});
typedef $$SongsTableUpdateCompanionBuilder = SongsCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String> lyrics,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int?> bpm,
  Value<String?> timeSignature,
  Value<int> rowid,
});

final class $$SongsTableReferences
    extends BaseReferences<_$AppDatabase, $SongsTable, Song> {
  $$SongsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AltTitlesTable, List<AltTitle>>
  _altTitlesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.altTitles,
    aliasName: 'songs__id__alt_titles__song_id',
  );

  $$AltTitlesTableProcessedTableManager get altTitlesRefs {
    final manager = $$AltTitlesTableTableManager(
      $_db,
      $_db.altTitles,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_altTitlesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ChordSetsTable, List<ChordSet>>
  _chordSetsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.chordSets,
    aliasName: 'songs__id__chord_sets__song_id',
  );

  $$ChordSetsTableProcessedTableManager get chordSetsRefs {
    final manager = $$ChordSetsTableTableManager(
      $_db,
      $_db.chordSets,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_chordSetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SongTagsTable, List<SongTag>> _songTagsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.songTags,
    aliasName: 'songs__id__song_tags__song_id',
  );

  $$SongTagsTableProcessedTableManager get songTagsRefs {
    final manager = $$SongTagsTableTableManager(
      $_db,
      $_db.songTags,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_songTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MusicianNotesTable, List<MusicianNote>>
  _musicianNotesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.musicianNotes,
    aliasName: 'songs__id__musician_notes__song_id',
  );

  $$MusicianNotesTableProcessedTableManager get musicianNotesRefs {
    final manager = $$MusicianNotesTableTableManager(
      $_db,
      $_db.musicianNotes,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_musicianNotesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SongsTableFilterComposer extends Composer<_$AppDatabase, $SongsTable> {
  $$SongsTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lyrics => $composableBuilder(
    column: $table.lyrics,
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

  ColumnFilters<int> get bpm => $composableBuilder(
    column: $table.bpm,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timeSignature => $composableBuilder(
    column: $table.timeSignature,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> altTitlesRefs(
    Expression<bool> Function($$AltTitlesTableFilterComposer f) f,
  ) {
    final $$AltTitlesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.altTitles,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AltTitlesTableFilterComposer(
            $db: $db,
            $table: $db.altTitles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> chordSetsRefs(
    Expression<bool> Function($$ChordSetsTableFilterComposer f) f,
  ) {
    final $$ChordSetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chordSets,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChordSetsTableFilterComposer(
            $db: $db,
            $table: $db.chordSets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> songTagsRefs(
    Expression<bool> Function($$SongTagsTableFilterComposer f) f,
  ) {
    final $$SongTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.songTags,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongTagsTableFilterComposer(
            $db: $db,
            $table: $db.songTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> musicianNotesRefs(
    Expression<bool> Function($$MusicianNotesTableFilterComposer f) f,
  ) {
    final $$MusicianNotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.musicianNotes,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianNotesTableFilterComposer(
            $db: $db,
            $table: $db.musicianNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SongsTableOrderingComposer
    extends Composer<_$AppDatabase, $SongsTable> {
  $$SongsTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lyrics => $composableBuilder(
    column: $table.lyrics,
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

  ColumnOrderings<int> get bpm => $composableBuilder(
    column: $table.bpm,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timeSignature => $composableBuilder(
    column: $table.timeSignature,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SongsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SongsTable> {
  $$SongsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get lyrics =>
      $composableBuilder(column: $table.lyrics, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get bpm =>
      $composableBuilder(column: $table.bpm, builder: (column) => column);

  GeneratedColumn<String> get timeSignature => $composableBuilder(
    column: $table.timeSignature,
    builder: (column) => column,
  );

  Expression<T> altTitlesRefs<T extends Object>(
    Expression<T> Function($$AltTitlesTableAnnotationComposer a) f,
  ) {
    final $$AltTitlesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.altTitles,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AltTitlesTableAnnotationComposer(
            $db: $db,
            $table: $db.altTitles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> chordSetsRefs<T extends Object>(
    Expression<T> Function($$ChordSetsTableAnnotationComposer a) f,
  ) {
    final $$ChordSetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chordSets,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChordSetsTableAnnotationComposer(
            $db: $db,
            $table: $db.chordSets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> songTagsRefs<T extends Object>(
    Expression<T> Function($$SongTagsTableAnnotationComposer a) f,
  ) {
    final $$SongTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.songTags,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongTagsTableAnnotationComposer(
            $db: $db,
            $table: $db.songTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> musicianNotesRefs<T extends Object>(
    Expression<T> Function($$MusicianNotesTableAnnotationComposer a) f,
  ) {
    final $$MusicianNotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.musicianNotes,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianNotesTableAnnotationComposer(
            $db: $db,
            $table: $db.musicianNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SongsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SongsTable,
          Song,
          $$SongsTableFilterComposer,
          $$SongsTableOrderingComposer,
          $$SongsTableAnnotationComposer,
          $$SongsTableCreateCompanionBuilder,
          $$SongsTableUpdateCompanionBuilder,
          (Song, $$SongsTableReferences),
          Song,
          PrefetchHooks Function({
            bool altTitlesRefs,
            bool chordSetsRefs,
            bool songTagsRefs,
            bool musicianNotesRefs,
          })
        > {
  $$SongsTableTableManager(_$AppDatabase db, $SongsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SongsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SongsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SongsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> lyrics = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int?> bpm = const Value.absent(),
                Value<String?> timeSignature = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SongsCompanion(
                id: id,
                title: title,
                lyrics: lyrics,
                createdAt: createdAt,
                updatedAt: updatedAt,
                bpm: bpm,
                timeSignature: timeSignature,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String lyrics,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int?> bpm = const Value.absent(),
                Value<String?> timeSignature = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SongsCompanion.insert(
                id: id,
                title: title,
                lyrics: lyrics,
                createdAt: createdAt,
                updatedAt: updatedAt,
                bpm: bpm,
                timeSignature: timeSignature,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SongsTable, Song>(table),
                  $$SongsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                altTitlesRefs = false,
                chordSetsRefs = false,
                songTagsRefs = false,
                musicianNotesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (altTitlesRefs) db.altTitles,
                    if (chordSetsRefs) db.chordSets,
                    if (songTagsRefs) db.songTags,
                    if (musicianNotesRefs) db.musicianNotes,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (altTitlesRefs)
                        await $_getPrefetchedDataByColumns<
                          Song,
                          $SongsTable,
                          AltTitle,
                          $AltTitlesTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._altTitlesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).altTitlesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (chordSetsRefs)
                        await $_getPrefetchedDataByColumns<
                          Song,
                          $SongsTable,
                          ChordSet,
                          $ChordSetsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._chordSetsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).chordSetsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (songTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          Song,
                          $SongsTable,
                          SongTag,
                          $SongTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._songTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).songTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (musicianNotesRefs)
                        await $_getPrefetchedDataByColumns<
                          Song,
                          $SongsTable,
                          MusicianNote,
                          $MusicianNotesTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._musicianNotesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).musicianNotesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SongsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SongsTable,
      Song,
      $$SongsTableFilterComposer,
      $$SongsTableOrderingComposer,
      $$SongsTableAnnotationComposer,
      $$SongsTableCreateCompanionBuilder,
      $$SongsTableUpdateCompanionBuilder,
      (Song, $$SongsTableReferences),
      Song,
      PrefetchHooks Function({
        bool altTitlesRefs,
        bool chordSetsRefs,
        bool songTagsRefs,
        bool musicianNotesRefs,
      })
    >;
typedef $$AltTitlesTableCreateCompanionBuilder = AltTitlesCompanion Function({
  required String songId,
  required String altTitle,
  Value<int> rowid,
});
typedef $$AltTitlesTableUpdateCompanionBuilder = AltTitlesCompanion Function({
  Value<String> songId,
  Value<String> altTitle,
  Value<int> rowid,
});

final class $$AltTitlesTableReferences
    extends BaseReferences<_$AppDatabase, $AltTitlesTable, AltTitle> {
  $$AltTitlesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$AppDatabase db) =>
      db.songs.createAlias('alt_titles__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<String>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AltTitlesTableFilterComposer
    extends Composer<_$AppDatabase, $AltTitlesTable> {
  $$AltTitlesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get altTitle => $composableBuilder(
    column: $table.altTitle,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AltTitlesTableOrderingComposer
    extends Composer<_$AppDatabase, $AltTitlesTable> {
  $$AltTitlesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get altTitle => $composableBuilder(
    column: $table.altTitle,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AltTitlesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AltTitlesTable> {
  $$AltTitlesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get altTitle =>
      $composableBuilder(column: $table.altTitle, builder: (column) => column);

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AltTitlesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AltTitlesTable,
          AltTitle,
          $$AltTitlesTableFilterComposer,
          $$AltTitlesTableOrderingComposer,
          $$AltTitlesTableAnnotationComposer,
          $$AltTitlesTableCreateCompanionBuilder,
          $$AltTitlesTableUpdateCompanionBuilder,
          (AltTitle, $$AltTitlesTableReferences),
          AltTitle,
          PrefetchHooks Function({bool songId})
        > {
  $$AltTitlesTableTableManager(_$AppDatabase db, $AltTitlesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AltTitlesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AltTitlesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AltTitlesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> songId = const Value.absent(),
                Value<String> altTitle = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AltTitlesCompanion(
                songId: songId,
                altTitle: altTitle,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String songId,
                required String altTitle,
                Value<int> rowid = const Value.absent(),
              }) => AltTitlesCompanion.insert(
                songId: songId,
                altTitle: altTitle,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AltTitlesTable, AltTitle>(table),
                  $$AltTitlesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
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
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$AltTitlesTableReferences
                            ._songIdTable(db),
                        referencedColumn: $$AltTitlesTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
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

typedef $$AltTitlesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AltTitlesTable,
      AltTitle,
      $$AltTitlesTableFilterComposer,
      $$AltTitlesTableOrderingComposer,
      $$AltTitlesTableAnnotationComposer,
      $$AltTitlesTableCreateCompanionBuilder,
      $$AltTitlesTableUpdateCompanionBuilder,
      (AltTitle, $$AltTitlesTableReferences),
      AltTitle,
      PrefetchHooks Function({bool songId})
    >;
typedef $$ChordSetsTableCreateCompanionBuilder = ChordSetsCompanion Function({
  required String songId,
  required String key,
  required int capo,
  required String chords,
  required bool isDefault,
  Value<String> defaultProfileIds,
  Value<String?> visibleProfileIds,
  Value<int> rowid,
});
typedef $$ChordSetsTableUpdateCompanionBuilder = ChordSetsCompanion Function({
  Value<String> songId,
  Value<String> key,
  Value<int> capo,
  Value<String> chords,
  Value<bool> isDefault,
  Value<String> defaultProfileIds,
  Value<String?> visibleProfileIds,
  Value<int> rowid,
});

final class $$ChordSetsTableReferences
    extends BaseReferences<_$AppDatabase, $ChordSetsTable, ChordSet> {
  $$ChordSetsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$AppDatabase db) =>
      db.songs.createAlias('chord_sets__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<String>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ChordSetsTableFilterComposer
    extends Composer<_$AppDatabase, $ChordSetsTable> {
  $$ChordSetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get capo => $composableBuilder(
    column: $table.capo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chords => $composableBuilder(
    column: $table.chords,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get defaultProfileIds => $composableBuilder(
    column: $table.defaultProfileIds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibleProfileIds => $composableBuilder(
    column: $table.visibleProfileIds,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChordSetsTableOrderingComposer
    extends Composer<_$AppDatabase, $ChordSetsTable> {
  $$ChordSetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get capo => $composableBuilder(
    column: $table.capo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chords => $composableBuilder(
    column: $table.chords,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get defaultProfileIds => $composableBuilder(
    column: $table.defaultProfileIds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibleProfileIds => $composableBuilder(
    column: $table.visibleProfileIds,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChordSetsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChordSetsTable> {
  $$ChordSetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<int> get capo =>
      $composableBuilder(column: $table.capo, builder: (column) => column);

  GeneratedColumn<String> get chords =>
      $composableBuilder(column: $table.chords, builder: (column) => column);

  GeneratedColumn<bool> get isDefault =>
      $composableBuilder(column: $table.isDefault, builder: (column) => column);

  GeneratedColumn<String> get defaultProfileIds => $composableBuilder(
    column: $table.defaultProfileIds,
    builder: (column) => column,
  );

  GeneratedColumn<String> get visibleProfileIds => $composableBuilder(
    column: $table.visibleProfileIds,
    builder: (column) => column,
  );

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChordSetsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ChordSetsTable,
          ChordSet,
          $$ChordSetsTableFilterComposer,
          $$ChordSetsTableOrderingComposer,
          $$ChordSetsTableAnnotationComposer,
          $$ChordSetsTableCreateCompanionBuilder,
          $$ChordSetsTableUpdateCompanionBuilder,
          (ChordSet, $$ChordSetsTableReferences),
          ChordSet,
          PrefetchHooks Function({bool songId})
        > {
  $$ChordSetsTableTableManager(_$AppDatabase db, $ChordSetsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChordSetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChordSetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChordSetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> songId = const Value.absent(),
                Value<String> key = const Value.absent(),
                Value<int> capo = const Value.absent(),
                Value<String> chords = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
                Value<String> defaultProfileIds = const Value.absent(),
                Value<String?> visibleProfileIds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChordSetsCompanion(
                songId: songId,
                key: key,
                capo: capo,
                chords: chords,
                isDefault: isDefault,
                defaultProfileIds: defaultProfileIds,
                visibleProfileIds: visibleProfileIds,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String songId,
                required String key,
                required int capo,
                required String chords,
                required bool isDefault,
                Value<String> defaultProfileIds = const Value.absent(),
                Value<String?> visibleProfileIds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChordSetsCompanion.insert(
                songId: songId,
                key: key,
                capo: capo,
                chords: chords,
                isDefault: isDefault,
                defaultProfileIds: defaultProfileIds,
                visibleProfileIds: visibleProfileIds,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChordSetsTable, ChordSet>(table),
                  $$ChordSetsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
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
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$ChordSetsTableReferences
                            ._songIdTable(db),
                        referencedColumn: $$ChordSetsTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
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

typedef $$ChordSetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ChordSetsTable,
      ChordSet,
      $$ChordSetsTableFilterComposer,
      $$ChordSetsTableOrderingComposer,
      $$ChordSetsTableAnnotationComposer,
      $$ChordSetsTableCreateCompanionBuilder,
      $$ChordSetsTableUpdateCompanionBuilder,
      (ChordSet, $$ChordSetsTableReferences),
      ChordSet,
      PrefetchHooks Function({bool songId})
    >;
typedef $$SongTagsTableCreateCompanionBuilder = SongTagsCompanion Function({
  required String songId,
  required String tag,
  Value<int> rowid,
});
typedef $$SongTagsTableUpdateCompanionBuilder = SongTagsCompanion Function({
  Value<String> songId,
  Value<String> tag,
  Value<int> rowid,
});

final class $$SongTagsTableReferences
    extends BaseReferences<_$AppDatabase, $SongTagsTable, SongTag> {
  $$SongTagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$AppDatabase db) =>
      db.songs.createAlias('song_tags__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<String>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SongTagsTableFilterComposer
    extends Composer<_$AppDatabase, $SongTagsTable> {
  $$SongTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SongTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $SongTagsTable> {
  $$SongTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SongTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SongTagsTable> {
  $$SongTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get tag =>
      $composableBuilder(column: $table.tag, builder: (column) => column);

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SongTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SongTagsTable,
          SongTag,
          $$SongTagsTableFilterComposer,
          $$SongTagsTableOrderingComposer,
          $$SongTagsTableAnnotationComposer,
          $$SongTagsTableCreateCompanionBuilder,
          $$SongTagsTableUpdateCompanionBuilder,
          (SongTag, $$SongTagsTableReferences),
          SongTag,
          PrefetchHooks Function({bool songId})
        > {
  $$SongTagsTableTableManager(_$AppDatabase db, $SongTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SongTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SongTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SongTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> songId = const Value.absent(),
            Value<String> tag = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SongTagsCompanion(songId: songId, tag: tag, rowid: rowid),
          createCompanionCallback:
              ({
                required String songId,
                required String tag,
                Value<int> rowid = const Value.absent(),
              }) => SongTagsCompanion.insert(
                songId: songId,
                tag: tag,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SongTagsTable, SongTag>(table),
                  $$SongTagsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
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
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$SongTagsTableReferences._songIdTable(
                          db,
                        ),
                        referencedColumn: $$SongTagsTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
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

typedef $$SongTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SongTagsTable,
      SongTag,
      $$SongTagsTableFilterComposer,
      $$SongTagsTableOrderingComposer,
      $$SongTagsTableAnnotationComposer,
      $$SongTagsTableCreateCompanionBuilder,
      $$SongTagsTableUpdateCompanionBuilder,
      (SongTag, $$SongTagsTableReferences),
      SongTag,
      PrefetchHooks Function({bool songId})
    >;
typedef $$MusicianProfilesTableCreateCompanionBuilder =
    MusicianProfilesCompanion Function({
      required String profileId,
      required String role,
      required String name,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$MusicianProfilesTableUpdateCompanionBuilder =
    MusicianProfilesCompanion Function({
      Value<String> profileId,
      Value<String> role,
      Value<String> name,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

final class $$MusicianProfilesTableReferences
    extends
        BaseReferences<_$AppDatabase, $MusicianProfilesTable, MusicianProfile> {
  $$MusicianProfilesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$MusicianNotesTable, List<MusicianNote>>
  _musicianNotesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.musicianNotes,
    aliasName: 'musician_profiles__profile_id__musician_notes__profile_id',
  );

  $$MusicianNotesTableProcessedTableManager get musicianNotesRefs {
    final manager = $$MusicianNotesTableTableManager($_db, $_db.musicianNotes)
        .filter(
          (f) => f.profileId.profileId.sqlEquals(
            $_itemColumn<String>('profile_id')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(_musicianNotesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MusicianProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $MusicianProfilesTable> {
  $$MusicianProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> musicianNotesRefs(
    Expression<bool> Function($$MusicianNotesTableFilterComposer f) f,
  ) {
    final $$MusicianNotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.musicianNotes,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianNotesTableFilterComposer(
            $db: $db,
            $table: $db.musicianNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MusicianProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $MusicianProfilesTable> {
  $$MusicianProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MusicianProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MusicianProfilesTable> {
  $$MusicianProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get profileId =>
      $composableBuilder(column: $table.profileId, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> musicianNotesRefs<T extends Object>(
    Expression<T> Function($$MusicianNotesTableAnnotationComposer a) f,
  ) {
    final $$MusicianNotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.musicianNotes,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianNotesTableAnnotationComposer(
            $db: $db,
            $table: $db.musicianNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MusicianProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MusicianProfilesTable,
          MusicianProfile,
          $$MusicianProfilesTableFilterComposer,
          $$MusicianProfilesTableOrderingComposer,
          $$MusicianProfilesTableAnnotationComposer,
          $$MusicianProfilesTableCreateCompanionBuilder,
          $$MusicianProfilesTableUpdateCompanionBuilder,
          (MusicianProfile, $$MusicianProfilesTableReferences),
          MusicianProfile,
          PrefetchHooks Function({bool musicianNotesRefs})
        > {
  $$MusicianProfilesTableTableManager(
    _$AppDatabase db,
    $MusicianProfilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MusicianProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MusicianProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MusicianProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> profileId = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MusicianProfilesCompanion(
                profileId: profileId,
                role: role,
                name: name,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String profileId,
                required String role,
                required String name,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => MusicianProfilesCompanion.insert(
                profileId: profileId,
                role: role,
                name: name,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MusicianProfilesTable, MusicianProfile>(table),
                  $$MusicianProfilesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({musicianNotesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (musicianNotesRefs) db.musicianNotes,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (musicianNotesRefs)
                    await $_getPrefetchedDataByColumns<
                      MusicianProfile,
                      $MusicianProfilesTable,
                      MusicianNote,
                      $MusicianNotesTable
                    >(
                      currentTable: table,
                      referencedTable: $$MusicianProfilesTableReferences
                          ._musicianNotesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$MusicianProfilesTableReferences(
                            db,
                            table,
                            p0,
                          ).musicianNotesRefs,
                      currentColumn: 'profile_id',
                      referencedColumn: 'profile_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$MusicianProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MusicianProfilesTable,
      MusicianProfile,
      $$MusicianProfilesTableFilterComposer,
      $$MusicianProfilesTableOrderingComposer,
      $$MusicianProfilesTableAnnotationComposer,
      $$MusicianProfilesTableCreateCompanionBuilder,
      $$MusicianProfilesTableUpdateCompanionBuilder,
      (MusicianProfile, $$MusicianProfilesTableReferences),
      MusicianProfile,
      PrefetchHooks Function({bool musicianNotesRefs})
    >;
typedef $$MusicianNotesTableCreateCompanionBuilder =
    MusicianNotesCompanion Function({
      required String songId,
      required String profileId,
      required String note,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$MusicianNotesTableUpdateCompanionBuilder =
    MusicianNotesCompanion Function({
      Value<String> songId,
      Value<String> profileId,
      Value<String> note,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

final class $$MusicianNotesTableReferences
    extends BaseReferences<_$AppDatabase, $MusicianNotesTable, MusicianNote> {
  $$MusicianNotesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SongsTable _songIdTable(_$AppDatabase db) =>
      db.songs.createAlias('musician_notes__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<String>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $MusicianProfilesTable _profileIdTable(_$AppDatabase db) => db
      .musicianProfiles
      .createAlias('musician_notes__profile_id__musician_profiles__profile_id');

  $$MusicianProfilesTableProcessedTableManager get profileId {
    final $_column = $_itemColumn<String>('profile_id')!;

    final manager = $$MusicianProfilesTableTableManager(
      $_db,
      $_db.musicianProfiles,
    ).filter((f) => f.profileId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_profileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MusicianNotesTableFilterComposer
    extends Composer<_$AppDatabase, $MusicianNotesTable> {
  $$MusicianNotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MusicianProfilesTableFilterComposer get profileId {
    final $$MusicianProfilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.musicianProfiles,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianProfilesTableFilterComposer(
            $db: $db,
            $table: $db.musicianProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MusicianNotesTableOrderingComposer
    extends Composer<_$AppDatabase, $MusicianNotesTable> {
  $$MusicianNotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MusicianProfilesTableOrderingComposer get profileId {
    final $$MusicianProfilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.musicianProfiles,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianProfilesTableOrderingComposer(
            $db: $db,
            $table: $db.musicianProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MusicianNotesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MusicianNotesTable> {
  $$MusicianNotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MusicianProfilesTableAnnotationComposer get profileId {
    final $$MusicianProfilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.musicianProfiles,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MusicianProfilesTableAnnotationComposer(
            $db: $db,
            $table: $db.musicianProfiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MusicianNotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MusicianNotesTable,
          MusicianNote,
          $$MusicianNotesTableFilterComposer,
          $$MusicianNotesTableOrderingComposer,
          $$MusicianNotesTableAnnotationComposer,
          $$MusicianNotesTableCreateCompanionBuilder,
          $$MusicianNotesTableUpdateCompanionBuilder,
          (MusicianNote, $$MusicianNotesTableReferences),
          MusicianNote,
          PrefetchHooks Function({bool songId, bool profileId})
        > {
  $$MusicianNotesTableTableManager(_$AppDatabase db, $MusicianNotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MusicianNotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MusicianNotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MusicianNotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> songId = const Value.absent(),
                Value<String> profileId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MusicianNotesCompanion(
                songId: songId,
                profileId: profileId,
                note: note,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String songId,
                required String profileId,
                required String note,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => MusicianNotesCompanion.insert(
                songId: songId,
                profileId: profileId,
                note: note,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MusicianNotesTable, MusicianNote>(table),
                  $$MusicianNotesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false, profileId = false}) {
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
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$MusicianNotesTableReferences
                            ._songIdTable(db),
                        referencedColumn: $$MusicianNotesTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (profileId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.profileId,
                        referencedTable: $$MusicianNotesTableReferences
                            ._profileIdTable(db),
                        referencedColumn: $$MusicianNotesTableReferences
                            ._profileIdTable(db)
                            .profileId,
                      ) as T;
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

typedef $$MusicianNotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MusicianNotesTable,
      MusicianNote,
      $$MusicianNotesTableFilterComposer,
      $$MusicianNotesTableOrderingComposer,
      $$MusicianNotesTableAnnotationComposer,
      $$MusicianNotesTableCreateCompanionBuilder,
      $$MusicianNotesTableUpdateCompanionBuilder,
      (MusicianNote, $$MusicianNotesTableReferences),
      MusicianNote,
      PrefetchHooks Function({bool songId, bool profileId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SongsTableTableManager get songs =>
      $$SongsTableTableManager(_db, _db.songs);
  $$AltTitlesTableTableManager get altTitles =>
      $$AltTitlesTableTableManager(_db, _db.altTitles);
  $$ChordSetsTableTableManager get chordSets =>
      $$ChordSetsTableTableManager(_db, _db.chordSets);
  $$SongTagsTableTableManager get songTags =>
      $$SongTagsTableTableManager(_db, _db.songTags);
  $$MusicianProfilesTableTableManager get musicianProfiles =>
      $$MusicianProfilesTableTableManager(_db, _db.musicianProfiles);
  $$MusicianNotesTableTableManager get musicianNotes =>
      $$MusicianNotesTableTableManager(_db, _db.musicianNotes);
}
