import 'dart:convert';

import 'package:uuid/uuid.dart';

/// Element-wise equality for two string lists (replaces `ListEquality`).
bool _stringListEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class SongModel {
  final String id;
  final String title;
  final String lyrics;

  /// Tempo in beats per minute; `null` when not set for the song.
  final int? bpm;

  /// Time signature (e.g. `4/4`); the repository falls back to `4/4`
  /// for legacy rows without a value.
  final String timeSignature;

  final DateTime createdAt;
  final DateTime updatedAt;

  SongModel({
    required this.id,
    required this.title,
    required this.lyrics,
    this.bpm,
    this.timeSignature = '4/4',
    required this.createdAt,
    required this.updatedAt,
  });

  factory SongModel.create({
    required String title,
    required String lyrics,
    int? bpm,
    String timeSignature = '4/4',
  }) {
    return SongModel(
      id: const Uuid().v4(),
      title: title,
      lyrics: lyrics,
      bpm: bpm,
      timeSignature: timeSignature,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  SongModel copyWith({
    String? id,
    String? title,
    String? lyrics,
    int? bpm,
    String? timeSignature,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SongModel(
      id: id ?? this.id,
      title: title ?? this.title,
      lyrics: lyrics ?? this.lyrics,
      // `bpm` is nullable: null always keeps the current value; use the
      // primary constructor explicitly to reset it.
      bpm: bpm ?? this.bpm,
      timeSignature: timeSignature ?? this.timeSignature,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is SongModel &&
        other.id == id &&
        other.title == title &&
        other.lyrics == lyrics &&
        other.bpm == bpm &&
        other.timeSignature == timeSignature &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode {
    return Object.hash(id, title, lyrics, bpm, timeSignature, createdAt, updatedAt);
  }

  @override
  String toString() {
    return 'SongModel(id: $id, title: $title, lyrics: $lyrics, '
        'bpm: $bpm, timeSignature: $timeSignature, '
        'createdAt: $createdAt, updatedAt: $updatedAt)';
  }
}

/// Two-tier search results: songs matched by their main/alternative titles
/// or assigned tags first, then songs matched only in the lyrics.
class SearchResults {
  final List<SongModel> titleMatches;
  final List<SongModel> lyricsMatches;

  /// Song id -> first tag that matched the query (only songs matched by a
  /// tag rather than a title are included). Rendered as a "Tag: ..."
  /// subtitle under the song title.
  final Map<String, String> tagMatchesBySongId;

  /// Song ids matched through an alternative title only (the main title did
  /// not match). Rendered as a "→ Tytuł główny" subtitle under the main title.
  final Set<String> altTitleMatchIds;

  const SearchResults({
    required this.titleMatches,
    required this.lyricsMatches,
    this.tagMatchesBySongId = const {},
    this.altTitleMatchIds = const {},
  });

  bool get isEmpty => titleMatches.isEmpty && lyricsMatches.isEmpty;
}

class AltTitleModel {
  final String songId;
  final String altTitle;

  AltTitleModel({
    required this.songId,
    required this.altTitle,
  });

  AltTitleModel copyWith({
    String? songId,
    String? altTitle,
  }) {
    return AltTitleModel(
      songId: songId ?? this.songId,
      altTitle: altTitle ?? this.altTitle,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is AltTitleModel &&
        other.songId == songId &&
        other.altTitle == altTitle;
  }

  @override
  int get hashCode {
    return Object.hash(songId, altTitle);
  }

  @override
  String toString() {
    return 'AltTitleModel(songId: $songId, altTitle: $altTitle)';
  }
}

class ChordSetModel {
  final String songId;
  final String key;
  final int capo;
  final String chords;
  final bool isDefault;

  /// Musician profile ids for which this chord set opens as the default.
  final List<String> defaultProfileIds;

  /// Musician profile ids on whose screens this chord set is visible at all.
  final List<String> visibleProfileIds;

  ChordSetModel({
    required this.songId,
    required this.key,
    required this.capo,
    required this.chords,
    required this.isDefault,
    List<String>? defaultProfileIds,
    List<String>? visibleProfileIds,
  })  : defaultProfileIds = defaultProfileIds ?? const [],
        visibleProfileIds = visibleProfileIds ?? const [];

  /// Decodes a JSON array of profile ids from one of the `chord_sets` list
  /// columns; anything malformed decodes to an empty list.
  static List<String> _decodeProfileIds(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.whereType<String>().toList();
    } on FormatException {
      return const [];
    }
  }

  /// Decodes the JSON array stored in `chord_sets.default_profile_ids`.
  static List<String> decodeDefaultProfileIds(String? raw) =>
      _decodeProfileIds(raw);

  /// Decodes the JSON array stored in `chord_sets.visible_profile_ids`.
  static List<String> decodeVisibleProfileIds(String? raw) =>
      _decodeProfileIds(raw);

  /// Resolves the effective visibility list from a raw `visible_profile_ids`
  /// column value. A `null` value marks a legacy row that predates the
  /// column and falls back to [defaultProfileIds], so existing profile
  /// assignments are not lost; any other value is decoded as a JSON list
  /// (an explicit `'[]'` means "no restriction" and is kept as-is).
  static List<String> resolveVisibleProfileIds(
    String? raw,
    List<String> defaultProfileIds,
  ) =>
      raw == null ? List.of(defaultProfileIds) : decodeVisibleProfileIds(raw);

  ChordSetModel copyWith({
    String? songId,
    String? key,
    int? capo,
    String? chords,
    bool? isDefault,
    List<String>? defaultProfileIds,
    List<String>? visibleProfileIds,
  }) {
    return ChordSetModel(
      songId: songId ?? this.songId,
      key: key ?? this.key,
      capo: capo ?? this.capo,
      chords: chords ?? this.chords,
      isDefault: isDefault ?? this.isDefault,
      defaultProfileIds: defaultProfileIds ?? this.defaultProfileIds,
      visibleProfileIds: visibleProfileIds ?? this.visibleProfileIds,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is ChordSetModel &&
        other.songId == songId &&
        other.key == key &&
        other.capo == capo &&
        other.chords == chords &&
        other.isDefault == isDefault &&
        _stringListEquals(other.defaultProfileIds, defaultProfileIds) &&
        _stringListEquals(other.visibleProfileIds, visibleProfileIds);
  }

  @override
  int get hashCode {
    return Object.hash(
      songId,
      key,
      capo,
      chords,
      isDefault,
      Object.hashAll(defaultProfileIds),
      Object.hashAll(visibleProfileIds),
    );
  }

  @override
  String toString() {
    return 'ChordSetModel(songId: $songId, key: $key, capo: $capo, '
        'chords: $chords, isDefault: $isDefault, '
        'defaultProfileIds: $defaultProfileIds, '
        'visibleProfileIds: $visibleProfileIds)';
  }
}

class SongTagModel {
  final String songId;
  final String tag;

  SongTagModel({
    required this.songId,
    required this.tag,
  });

  SongTagModel copyWith({
    String? songId,
    String? tag,
  }) {
    return SongTagModel(
      songId: songId ?? this.songId,
      tag: tag ?? this.tag,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is SongTagModel &&
        other.songId == songId &&
        other.tag == tag;
  }

  @override
  int get hashCode {
    return Object.hash(songId, tag);
  }

  @override
  String toString() {
    return 'SongTagModel(songId: $songId, tag: $tag)';
  }
}