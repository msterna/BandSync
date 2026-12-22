import 'dart:convert';

/// Complete representation of one song with every row that belongs to it:
/// the song itself plus alt titles, chord sets and tags.
///
/// The same bundle is used to export the local database (as a `sync_payload`
/// snapshot), to merge a remote snapshot into the local database and to
/// render the sync conflict diff screen.
class SyncSongBundle {
  const SyncSongBundle({
    required this.id,
    required this.title,
    required this.lyrics,
    required this.createdAt,
    required this.updatedAt,
    this.bpm,
    this.timeSignature = '4/4',
    this.altTitles = const [],
    this.chordSets = const [],
    this.tags = const [],
  });

  final String id;
  final String title;
  final String lyrics;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? bpm;
  final String timeSignature;

  final List<String> altTitles;
  final List<SyncChordSet> chordSets;
  final List<String> tags;

  /// Builds a bundle from raw JSON decoded from a sync payload.
  static SyncSongBundle fromJson(Map<String, dynamic> json) {
    final chordSets = (json['chordSets'] as List? ?? const [])
        .whereType<Map>()
        .map((set) => SyncChordSet.fromMap(Map<String, dynamic>.from(set)))
        .toList();
    return SyncSongBundle(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      lyrics: json['lyrics'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      bpm: (json['bpm'] as num?)?.toInt(),
      timeSignature: json['timeSignature'] as String? ?? '4/4',
      altTitles:
          (json['altTitles'] as List? ?? const []).whereType<String>().toList(),
      chordSets: chordSets,
      tags: (json['tags'] as List? ?? const []).whereType<String>().toList(),
    );
  }

  /// Decodes `defaultProfileIds` from either shape it appears in: the
  /// database column (a JSON-encoded array string) or an already-decoded
  /// snapshot map (a plain list, the form `SyncChordSet.fromMap` receives
  /// from the wire payload). Anything else decodes to an empty list.
  static List<String> decodeDefaultProfileIds(Object? raw) {
    if (raw is List) return raw.whereType<String>().toList();
    if (raw is! String || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toList();
      return const [];
    } on FormatException {
      return const [];
    }
  }

  /// Normalized identity of the song used for cross-UUID matching: the
  /// trimmed, lowercased main title plus every alternative title (also
  /// trimmed and lowercased). Two songs whose title sets intersect are
  /// candidates for the same song even under different UUIDs.
  Set<String> titleSet() {
    final normalized = <String>{};
    for (final candidate in [title, ...altTitles]) {
      final value = candidate.trim().toLowerCase();
      if (value.isNotEmpty) normalized.add(value);
    }
    return normalized;
  }

  /// Canonical textual form of the song content, used to decide whether two
  /// versions of the same song differ. `updatedAt` and timestamps are not
  /// part of the content.
  String contentSignature() {
    final normalizedChordSets =
        chordSets.map((set) => set.toCanonicalMap()).toList()
          ..sort((a, b) => '$a'.compareTo('$b'));
    final normalizedAltTitles = [...altTitles]..sort();
    final normalizedTags = [...tags]..sort();
    return jsonEncode({
      'title': title,
      'lyrics': lyrics,
      'bpm': bpm,
      'timeSignature': timeSignature,
      'altTitles': normalizedAltTitles,
      'chordSets': normalizedChordSets,
      'tags': normalizedTags,
    });
  }

  bool sameContentAs(SyncSongBundle other) =>
      contentSignature() == other.contentSignature();

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'lyrics': lyrics,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'bpm': bpm,
    'timeSignature': timeSignature,
    'altTitles': altTitles,
    'chordSets': chordSets.map((set) => set.toStorageMap()).toList(),
    'tags': tags,
  };
}

/// One chord set (key, capo and its chord diagram text) inside a song bundle.
class SyncChordSet {
  const SyncChordSet({
    required this.key,
    required this.capo,
    required this.chords,
    required this.isDefault,
    this.defaultProfileIds = const [],
    this.visibleProfileIds = const [],
  });

  final String key;
  final int capo;
  final String chords;
  final bool isDefault;
  final List<String> defaultProfileIds;

  /// Musician profile ids on whose screens this chord set is visible at all.
  final List<String> visibleProfileIds;

  Map<String, dynamic> toStorageMap() => {
    'key': key,
    'capo': capo,
    'chords': chords,
    'isDefault': isDefault,
    'defaultProfileIds': defaultProfileIds,
    'visibleProfileIds': visibleProfileIds,
  };

  /// Map with the profile-id lists already decoded and sorted, used for
  /// content comparisons.
  Map<String, dynamic> toCanonicalMap() => {
    'key': key,
    'capo': capo,
    'chords': chords,
    'isDefault': isDefault,
    'defaultProfileIds': [...defaultProfileIds]..sort(),
    'visibleProfileIds': [...visibleProfileIds]..sort(),
  };

  static SyncChordSet fromMap(Map<String, dynamic> map) {
    final defaultIds = SyncSongBundle.decodeDefaultProfileIds(
      map['defaultProfileIds'],
    );
    // A missing key marks a payload from an older app version (the field did
    // not exist yet): fall back to the default profile assignments, mirroring
    // the database's NULL-legacy semantics. A present-but-empty list is an
    // explicit "no restriction" and is kept as-is.
    final visibleIds = map.containsKey('visibleProfileIds')
        ? SyncSongBundle.decodeDefaultProfileIds(map['visibleProfileIds'])
        : List.of(defaultIds);
    return SyncChordSet(
      key: map['key'] as String? ?? '',
      capo: (map['capo'] as num?)?.toInt() ?? 0,
      chords: map['chords'] as String? ?? '',
      isDefault: map['isDefault'] == true,
      defaultProfileIds: defaultIds,
      visibleProfileIds: visibleIds,
    );
  }
}

/// One musician profile as exchanged during database sync.
class SyncProfileBundle {
  const SyncProfileBundle({
    required this.profileId,
    required this.role,
    required this.name,
    required this.createdAt,
  });

  final String profileId;
  final String role;
  final String name;
  final DateTime createdAt;

  static SyncProfileBundle fromJson(Map<String, dynamic> json) =>
      SyncProfileBundle(
        profileId: json['profileId'] as String,
        role: json['role'] as String? ?? '',
        name: json['name'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
    'profileId': profileId,
    'role': role,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
  };
}

/// One musician note (`songId` + `profileId` pair) as exchanged during sync.
class SyncNoteBundle {
  const SyncNoteBundle({
    required this.songId,
    required this.profileId,
    required this.note,
    required this.updatedAt,
  });

  final String songId;
  final String profileId;
  final String note;
  final DateTime updatedAt;

  static SyncNoteBundle fromJson(Map<String, dynamic> json) => SyncNoteBundle(
    songId: json['songId'] as String,
    profileId: json['profileId'] as String,
    note: json['note'] as String? ?? '',
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'songId': songId,
    'profileId': profileId,
    'note': note,
    'updatedAt': updatedAt.toIso8601String(),
  };
}

/// Full database snapshot shipped inside a `sync_payload` message.
class SyncSnapshot {
  const SyncSnapshot({
    required this.sentAt,
    this.songs = const [],
    this.profiles = const [],
    this.notes = const [],
  });

  final DateTime sentAt;
  final List<SyncSongBundle> songs;
  final List<SyncProfileBundle> profiles;
  final List<SyncNoteBundle> notes;

  SyncSongBundle? songById(String id) {
    for (final song in songs) {
      if (song.id == id) return song;
    }
    return null;
  }

  /// Returns a copy of this snapshot without the profile [profileId] and all
  /// of its notes — used to keep a local profile that is awaiting a merge
  /// decision from being auto-inserted into the master's database as a
  /// duplicate row.
  SyncSnapshot withoutProfile(String profileId) => SyncSnapshot(
        sentAt: sentAt,
        songs: songs,
        profiles: profiles.where((p) => p.profileId != profileId).toList(),
        notes: notes.where((n) => n.profileId != profileId).toList(),
      );

  static SyncSnapshot fromJson(Map<String, dynamic> json) {
    List<T> parseAll<T>(
      Object? raw,
      T Function(Map<String, dynamic>) fromJson,
    ) => (raw as List? ?? const [])
        .whereType<Map>()
        .map((row) => fromJson(Map<String, dynamic>.from(row)))
        .toList();

    return SyncSnapshot(
      sentAt:
          DateTime.tryParse(json['sentAt'] as String? ?? '') ?? DateTime.now(),
      songs: parseAll(json['songs'], SyncSongBundle.fromJson),
      profiles: parseAll(json['profiles'], SyncProfileBundle.fromJson),
      notes: parseAll(json['notes'], SyncNoteBundle.fromJson),
    );
  }

  Map<String, dynamic> toJson() => {
    'sentAt': sentAt.toIso8601String(),
    'songs': songs.map((song) => song.toJson()).toList(),
    'profiles': profiles.map((profile) => profile.toJson()).toList(),
    'notes': notes.map((note) => note.toJson()).toList(),
  };
}
/// Side of a sync conflict the user decided to keep.
enum SyncConflictSide {
  /// Keep the version stored in the local database.
  local,

  /// Overwrite the local version with the one received over the network.
  remote,
}

// ---------------------------------------------------------------------------
// Cross-device song matching (UUID -> title set -> new song)
// ---------------------------------------------------------------------------

/// How a remote song was matched against the local database during sync.
enum SyncSongMatchKind {
  /// Exact `song.id` match (Priorytet 1).
  uuid,

  /// Different UUIDs but the normalized title sets intersect (Priorytet 2:
  /// main title + alternative titles).
  title,

  /// No UUID and no title match: a brand-new song, added without asking
  /// (Priorytet 3).
  newRemote,
}

/// One remote song together with the local song it matched (null when the
/// remote song is new).
class SyncSongMatch {
  const SyncSongMatch({
    required this.remote,
    required this.kind,
    this.local,
  });

  final SyncSongBundle remote;
  final SyncSongBundle? local;
  final SyncSongMatchKind kind;
}

/// Matches every remote song against the local songs with the 3-priority
/// rule:
/// 1. exact `id` (UUID) match;
/// 2. otherwise the first not-yet-matched local song whose normalized title
///    set (`title` + `altTitles`, trimmed + lowercased) intersects the
///    remote song's — device A may hold the main title "Wino" while device B
///    holds "Niech mnie ucałuje" with the alternative title "Wino";
/// 3. no match at all: the remote song is new ([SyncSongMatchKind.newRemote]).
///
/// Matching is 1:1 — a local song is consumed by at most one remote song,
/// so two remote songs sharing a title never merge into the same local row.
List<SyncSongMatch> matchSyncSongs(
  List<SyncSongBundle> localSongs,
  List<SyncSongBundle> remoteSongs,
) {
  final localById = {for (final song in localSongs) song.id: song};
  final consumedLocalIds = <String>{};
  final matches = <SyncSongMatch>[];

  for (final remoteSong in remoteSongs) {
    final byUuid = localById[remoteSong.id];
    if (byUuid != null && !consumedLocalIds.contains(byUuid.id)) {
      consumedLocalIds.add(byUuid.id);
      matches.add(
        SyncSongMatch(remote: remoteSong, kind: SyncSongMatchKind.uuid, local: byUuid),
      );
      continue;
    }
    final remoteTitles = remoteSong.titleSet();
    SyncSongBundle? byTitle;
    if (remoteTitles.isNotEmpty) {
      for (final localSong in localSongs) {
        if (consumedLocalIds.contains(localSong.id)) continue;
        if (localSong.titleSet().intersection(remoteTitles).isNotEmpty) {
          byTitle = localSong;
          break;
        }
      }
    }
    if (byTitle != null) {
      consumedLocalIds.add(byTitle.id);
      matches.add(
        SyncSongMatch(remote: remoteSong, kind: SyncSongMatchKind.title, local: byTitle),
      );
      continue;
    }
    matches.add(SyncSongMatch(remote: remoteSong, kind: SyncSongMatchKind.newRemote));
  }
  return matches;
}

// ---------------------------------------------------------------------------
// 3-layer conflict resolution (Warstwa A: tekst, B: akordy, C: notatki)
// ---------------------------------------------------------------------------

/// Warstwa A — decision for a song whose lyrics (or song metadata) differ
/// between the two devices.
enum SyncTextDecision {
  /// Keep the local version (urządzenie A).
  local,

  /// Use the remote / master version (urządzenie B).
  remote,

  /// Keep both: the local song becomes a separate song with its own UUID
  /// (layers B and C of the pair are then skipped).
  createNew,
}

/// Warstwa B — decision for one chord set that differs between the devices.
enum SyncChordSetDecision {
  /// Add the remote set as a new set of the song (keeps its own
  /// `visibleProfileIds` / `defaultProfileIds`).
  addNew,

  /// Replace one of the local sets with the remote one (the replaced set's
  /// profile assignments are merged into the result).
  replace,

  /// Skip: keep the local set untouched.
  skip,
}

/// Warstwa C — decision for the active profile's own note when both devices
/// edited it differently. Notes of other profiles never reach this decision:
/// they always sync automatically Master -> Klient.
enum SyncNoteDecision {
  /// Keep the local note (urządzenie A).
  keepLocal,

  /// Use the remote / master note (urządzenie B).
  useRemote,

  /// Join both versions into one note, separated by a line of dashes.
  mergeBoth,
}

/// One chord set of a [SyncConflict] awaiting a Warstwa B decision, together
/// with the local sets the user may pick as the replacement target.
class SyncChordSetConflict {
  SyncChordSetConflict({
    required this.remoteSet,
    required this.localOptions,
    this.decision,
    this.target,
  });

  /// The set received from the other device.
  final SyncChordSet remoteSet;

  /// Local chord sets of the same song the remote set may replace (empty
  /// when the song has no local sets — then only [SyncChordSetDecision.addNew]
  /// and [SyncChordSetDecision.skip] apply).
  final List<SyncChordSet> localOptions;

  /// The user's choice; `null` until picked on the conflict screen.
  SyncChordSetDecision? decision;

  /// Index in [localOptions] of the set chosen as the replacement target
  /// (only meaningful with [SyncChordSetDecision.replace]).
  int? target;
}

/// Warstwa C state of a [SyncConflict]: the active profile's own note differs
/// between the devices.
class SyncNoteConflict {
  SyncNoteConflict({required this.localNote, required this.remoteNote});

  final String localNote;
  final String remoteNote;

  SyncNoteDecision? decision;
}

/// One song edited on both devices during a database sync, waiting for the
/// user's per-layer decisions resolved on the `SyncConflictDiffScreen`.
///
/// A conflict carries up to three independent layers:
/// - Warstwa A (tekst / metadane) — always present when the lyrics differ;
/// - Warstwa B (zestawy akordów) — one [SyncChordSetConflict] per differing
///   remote set;
/// - Warstwa C (własne notatki) — present only when the active profile's own
///   note differs on both devices.
class SyncConflict {
  SyncConflict({
    required this.songId,
    required this.title,
    required this.local,
    required this.remote,
    this.suggestedSide = SyncConflictSide.remote,
    this.textDecision,
    List<SyncChordSetConflict> chordSetConflicts = const [],
    this.noteConflict,
    this.remoteNotes = const [],
  }) : chordSetConflicts = List.of(chordSetConflicts);

  /// Id of the song on the remote side (the master's / the other device's
  /// database row the conflict was detected against).
  final String songId;
  final String title;
  final SyncSongBundle local;
  final SyncSongBundle remote;

  /// Every note of the remote side for the matched pair's song (all
  /// profiles). Kept while the Warstwa A decision is pending: notes of other
  /// profiles are merged automatically once the surviving song is decided
  /// ("Utwórz nowy" skips them), and the master applies the client's
  /// decisions with exactly these notes.
  final List<SyncNoteBundle> remoteNotes;

  /// Which version is newer; offered as the default choice in the UI.
  final SyncConflictSide suggestedSide;

  /// Warstwa A decision; `null` until the user picks one.
  SyncTextDecision? textDecision;

  /// Warstwa B decisions, one per differing remote chord set.
  final List<SyncChordSetConflict> chordSetConflicts;

  /// Warstwa C conflict of the active profile's own note (null when the
  /// notes match or only one side has a note).
  SyncNoteConflict? noteConflict;

  /// `true` when every layer that requires a decision has one. The
  /// `createNew` Warstwa A decision skips layers B and C for this pair
  /// entirely, so no further decision is needed then.
  bool get isResolved {
    final text = textDecision;
    if (text == null) return false;
    if (text == SyncTextDecision.createNew) return true;
    final chordsDecided = chordSetConflicts.every(
      (item) =>
          item.decision != null &&
          (item.decision != SyncChordSetDecision.replace || item.target != null),
    );
    final noteDecided = noteConflict == null || noteConflict!.decision != null;
    return chordsDecided && noteDecided;
  }
}
