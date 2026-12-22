import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

/// SharedPreferences key holding the ordered list of recently opened song
/// ids (most recent first).
const String recentlyOpenedSongIdsKey = 'recently_opened_song_ids';

// Repository interface for songs
abstract class SongRepository {
  Future<List<SongModel>> getAllSongs();
  Future<List<SongModel>> getSongsByTag(String tag);
  Future<SearchResults> searchSongs(String query);
  Future<SongModel?> getSongById(String id);
  Future<List<AltTitleModel>> getAltTitlesBySongId(String songId);
  Future<List<ChordSetModel>> getChordSetsBySongId(String songId);
  Future<List<SongTagModel>> getTagsBySongId(String songId);
  Future<void> insertSong(SongModel song, List<AltTitleModel> altTitles, List<ChordSetModel> chordSets, List<SongTagModel> tags);
  Future<void> updateSong(SongModel song, List<AltTitleModel> altTitles, List<ChordSetModel> chordSets, List<SongTagModel> tags);
  Future<void> deleteSong(String songId);
  Future<void> deleteSongsByIds(List<String> songIds);
  Future<void> deleteAllSongs();
  Future<List<String>> getAllTags();
  Future<List<SongModel>> getRecentlyOpenedSongs(int limit);
  Future<void> markSongAsOpened(String songId);
  Future<bool> isDatabaseEmpty();
  Future<void> seedDatabaseWithSampleSongs();
}

// Implementation of the song repository using Drift database
class SongRepositoryImpl implements SongRepository {
  final AppDatabase database;

  SongRepositoryImpl(this.database);

  @override
  Future<List<SongModel>> getAllSongs() async {
    final songs = await database.select(database.songs).get();
    return songs.map(_toModel).toList();
  }

  @override
  Future<List<SongModel>> getSongsByTag(String tag) async {
    final query = (database.select(database.songTags)..where((t) => t.tag.equals(tag)));
    final songIds = await query.get();
    final songIdList = songIds.map((s) => s.songId).toList();

    if (songIdList.isEmpty) return [];

    final songs = await (database.select(database.songs)..where((s) => s.id.isIn(songIdList))).get();
    return songs.map(_toModel).toList();
  }

  @override
  Future<SearchResults> searchSongs(String query) async {
    // All filtering happens in Dart: SQLite's LIKE is not reliably
    // case-insensitive for non-ASCII characters, so we lowercase every
    // field on both sides of the comparison. Dart's toLowerCase()/contains()
    // handle the full Unicode range, including Polish diacritics
    // (Ą, Ć, Ę, Ł, Ń, Ó, Ś, Ź, Ż).
    final needle = query.trim().toLowerCase();

    final songs = await database.select(database.songs).get();
    final altTitles = await database.select(database.altTitles).get();
    final tagRows = await database.select(database.songTags).get();

    // Stage 1: songs whose main title, alternative title or assigned tag
    // contains the query.
    final mainTitleHits =
        songs.where((s) => s.title.toLowerCase().contains(needle)).toList();
    final altTitleHits = altTitles
        .where((t) => t.altTitle.toLowerCase().contains(needle))
        .toList();
    final tagHits =
        tagRows.where((t) => t.tag.toLowerCase().contains(needle)).toList();

    // First matching tag per song, used for the "Tag: ..." subtitle.
    final tagMatchesBySongId = <String, String>{};
    for (final hit in tagHits) {
      tagMatchesBySongId.putIfAbsent(hit.songId, () => hit.tag);
    }

    // Songs matched via an alternative title (but not also by the main
    // title) get a "→ Tytuł główny" subtitle pointing at the main title.
    final mainTitleSongIds = mainTitleHits.map((s) => s.id).toSet();
    final altTitleMatchIds = altTitleHits
        .map((t) => t.songId)
        .where((id) => !mainTitleSongIds.contains(id))
        .toSet();

    final titleSongIds = <String>{
      ...mainTitleSongIds,
      ...altTitleHits.map((t) => t.songId),
      ...tagHits.map((t) => t.songId),
    };

    // Tag-matched songs are listed first: a tag match is a stronger intent
    // than a title match, so their "Tag: ..." subtitle is what the user
    // sees first. The list layer groups them by first letter anyway.
    final songsById = {for (final song in songs) song.id: song};
    final orderedSongIds = <String>{
      ...tagHits.map((t) => t.songId),
      ...altTitleHits.map((t) => t.songId),
      ...mainTitleHits.map((s) => s.id),
    };
    final titleMatches = orderedSongIds
        .map((id) => songsById[id])
        .nonNulls
        .map(_toModel)
        .toList();

    // Stage 2: songs containing the query in the lyrics (but not already
    // matched by a title above).
    final lyricsMatches = songs
        .where((s) =>
            !titleSongIds.contains(s.id) &&
            s.lyrics.toLowerCase().contains(needle))
        .map(_toModel)
        .toList();

    return SearchResults(
      titleMatches: titleMatches,
      lyricsMatches: lyricsMatches,
      tagMatchesBySongId: tagMatchesBySongId,
      altTitleMatchIds: altTitleMatchIds,
    );
  }

  SongModel _toModel(Song song) {
    return SongModel(
      id: song.id,
      title: song.title,
      lyrics: song.lyrics,
      bpm: song.bpm,
      // Legacy rows may have a NULL value before the v2 migration.
      timeSignature: song.timeSignature ?? '4/4',
      createdAt: song.createdAt,
      updatedAt: song.updatedAt,
    );
  }

  @override
  Future<SongModel?> getSongById(String id) async {
    final songs = await (database.select(database.songs)..where((s) => s.id.equals(id))).get();
    if (songs.isEmpty) return null;

    return _toModel(songs.first);
  }

  @override
  Future<List<AltTitleModel>> getAltTitlesBySongId(String songId) async {
    final altTitles = await (database.select(database.altTitles)..where((t) => t.songId.equals(songId))).get();
    return altTitles.map((t) => AltTitleModel(
      songId: t.songId,
      altTitle: t.altTitle,
    )).toList();
  }

  @override
  Future<List<ChordSetModel>> getChordSetsBySongId(String songId) async {
    final chordSets = await (database.select(database.chordSets)..where((c) => c.songId.equals(songId))).get();
    return chordSets.map((c) {
      final defaultIds = ChordSetModel.decodeDefaultProfileIds(
        c.defaultProfileIds,
      );
      return ChordSetModel(
        songId: c.songId,
        key: c.key,
        capo: c.capo,
        chords: c.chords,
        isDefault: c.isDefault,
        defaultProfileIds: defaultIds,
        visibleProfileIds: ChordSetModel.resolveVisibleProfileIds(
          c.visibleProfileIds,
          defaultIds,
        ),
      );
    }).toList();
  }

  @override
  Future<List<SongTagModel>> getTagsBySongId(String songId) async {
    final tags = await (database.select(database.songTags)..where((t) => t.songId.equals(songId))).get();
    return tags.map((t) => SongTagModel(
      songId: t.songId,
      tag: t.tag,
    )).toList();
  }

  @override
  Future<void> insertSong(SongModel song, List<AltTitleModel> altTitles, List<ChordSetModel> chordSets, List<SongTagModel> tags) async {
    await database.transaction(() async {
      // Insert main song
      await database.songs.insertOnConflictUpdate(SongsCompanion(
        id: Value(song.id),
        title: Value(song.title),
        lyrics: Value(song.lyrics),
        bpm: Value(song.bpm),
        timeSignature: Value(song.timeSignature),
        createdAt: Value(song.createdAt),
        updatedAt: Value(song.updatedAt),
      ));

      // Insert alternative titles
      for (final altTitle in altTitles) {
        await database.altTitles.insertOnConflictUpdate(AltTitlesCompanion(
          songId: Value(altTitle.songId),
          altTitle: Value(altTitle.altTitle),
        ));
      }

      // Insert chord sets
      for (final chordSet in chordSets) {
        await database.chordSets.insertOnConflictUpdate(ChordSetsCompanion(
          songId: Value(chordSet.songId),
          key: Value(chordSet.key),
          capo: Value(chordSet.capo),
          chords: Value(chordSet.chords),
          isDefault: Value(chordSet.isDefault),
          defaultProfileIds: Value(jsonEncode(chordSet.defaultProfileIds)),
          visibleProfileIds: Value(jsonEncode(chordSet.visibleProfileIds)),
        ));
      }

      // Insert tags
      for (final tag in tags) {
        await database.songTags.insertOnConflictUpdate(SongTagsCompanion(
          songId: Value(tag.songId),
          tag: Value(tag.tag),
        ));
      }
    });
  }

  @override
  Future<void> updateSong(SongModel song, List<AltTitleModel> altTitles, List<ChordSetModel> chordSets, List<SongTagModel> tags) async {
    await database.transaction(() async {
      // Update main song
      await database.update(database.songs).replace(SongsCompanion(
        id: Value(song.id),
        title: Value(song.title),
        lyrics: Value(song.lyrics),
        bpm: Value(song.bpm),
        timeSignature: Value(song.timeSignature),
        createdAt: Value(song.createdAt),
        updatedAt: Value(song.updatedAt),
      ));

      // Delete existing alt titles
      await (database.delete(database.altTitles)..where((t) => t.songId.equals(song.id))).go();

      // Insert alternative titles
      for (final altTitle in altTitles) {
        await database.altTitles.insertOnConflictUpdate(AltTitlesCompanion(
          songId: Value(altTitle.songId),
          altTitle: Value(altTitle.altTitle),
        ));
      }

      // Delete existing chord sets
      await (database.delete(database.chordSets)..where((c) => c.songId.equals(song.id))).go();

      // Insert chord sets
      for (final chordSet in chordSets) {
        await database.chordSets.insertOnConflictUpdate(ChordSetsCompanion(
          songId: Value(chordSet.songId),
          key: Value(chordSet.key),
          capo: Value(chordSet.capo),
          chords: Value(chordSet.chords),
          isDefault: Value(chordSet.isDefault),
          defaultProfileIds: Value(jsonEncode(chordSet.defaultProfileIds)),
          visibleProfileIds: Value(jsonEncode(chordSet.visibleProfileIds)),
        ));
      }

      // Delete existing tags
      await (database.delete(database.songTags)..where((t) => t.songId.equals(song.id))).go();

      // Insert tags
      for (final tag in tags) {
        await database.songTags.insertOnConflictUpdate(SongTagsCompanion(
          songId: Value(tag.songId),
          tag: Value(tag.tag),
        ));
      }
    });
  }

  @override
  Future<void> deleteSong(String songId) async {
    await database.transaction(() async {
      await (database.delete(database.songs)..where((s) => s.id.equals(songId))).go();
      await (database.delete(database.altTitles)..where((t) => t.songId.equals(songId))).go();
      await (database.delete(database.chordSets)..where((c) => c.songId.equals(songId))).go();
      await (database.delete(database.songTags)..where((t) => t.songId.equals(songId))).go();
    });
  }

  @override
  Future<void> deleteSongsByIds(List<String> songIds) async {
    if (songIds.isEmpty) return;
    // One transaction: remove dependent rows first (foreign keys), then
    // the songs themselves.
    await database.transaction(() async {
      await (database.delete(database.musicianNotes)..where((n) => n.songId.isIn(songIds))).go();
      await (database.delete(database.songTags)..where((t) => t.songId.isIn(songIds))).go();
      await (database.delete(database.chordSets)..where((c) => c.songId.isIn(songIds))).go();
      await (database.delete(database.altTitles)..where((t) => t.songId.isIn(songIds))).go();
      await (database.delete(database.songs)..where((s) => s.id.isIn(songIds))).go();
    });
    // Drop the deleted ids from the recently-opened list (SharedPreferences).
    // The Drift table-update stream bumps `songDatabaseRevisionProvider`
    // automatically on the deletions above, so every songbook view refreshes.
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(recentlyOpenedSongIdsKey) ?? const <String>[];
    final remaining = stored.where((id) => !songIds.contains(id)).toList();
    if (remaining.length != stored.length) {
      await prefs.setStringList(recentlyOpenedSongIdsKey, remaining);
    }
  }

  @override
  Future<void> deleteAllSongs() async {
    // One transaction: remove dependent rows first (foreign keys), then
    // the songs themselves.
    await database.transaction(() async {
      await database.delete(database.musicianNotes).go();
      await database.delete(database.songTags).go();
      await database.delete(database.chordSets).go();
      await database.delete(database.altTitles).go();
      await database.delete(database.songs).go();
    });
  }

  @override
  Future<List<String>> getAllTags() async {
    final tags = await database.select(database.songTags).get();
    return tags.map((t) => t.tag).toSet().toList();
  }

  @override
  Future<List<SongModel>> getRecentlyOpenedSongs(int limit) async {
    // The ordered id list lives in SharedPreferences; deleted songs are
    // pruned from it by `deleteSongsByIds`, but a pruned-id row can still
    // linger if the app crashed between the two writes, so ids without a
    // song are skipped here as well.
    final prefs = await SharedPreferences.getInstance();
    final storedIds = prefs.getStringList(recentlyOpenedSongIdsKey) ?? const <String>[];
    if (storedIds.isEmpty) return [];

    final ids = storedIds.take(limit).toList();
    final songs = await (database.select(database.songs)..where((s) => s.id.isIn(ids))).get();
    final songsById = {for (final song in songs) song.id: song};
    // Preserve the recency order from the stored id list.
    return ids
        .map((id) => songsById[id])
        .nonNulls
        .map(_toModel)
        .toList();
  }

  @override
  Future<void> markSongAsOpened(String songId) async {
    // Move the id to the front of the list (deduplicated), capped so the
    // stored list never grows without bound.
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(recentlyOpenedSongIdsKey) ?? const <String>[];
    final updated = [
      songId,
      ...stored.where((id) => id != songId),
    ].take(20).toList();
    await prefs.setStringList(recentlyOpenedSongIdsKey, updated);
  }

  @override
  Future<bool> isDatabaseEmpty() async {
    final count = await database.select(database.songs).map((s) => 1).getSingleOrNull();
    return count == null;
  }

  @override
  Future<void> seedDatabaseWithSampleSongs() async {
    // Check if database is empty
    if (!await isDatabaseEmpty()) {
      return; // Don't seed if not empty
    }

    // Sample songs data (Polish demo hymns shown on a fresh installation)
    final sampleSongs = [
      {
        'title': 'Amen',
        'bpm': 72,
        'timeSignature': '4/4',
        'altTitles': ['Amen (wariant)', 'Amen (krótka wersja)'],
        'tags': ['Do Ducha', 'Psalmy'],
        'chordSets': [
          {
            'key': 'C',
            'capo': 0,
            'chords': 'C   G   Am  F\nAmen, amen, amen',
            'isDefault': true
          }
        ],
        'lyrics': 'Amen, amen, amen\n---\nAmen, amen, amen'
      },
      {
        'title': 'Błogosławiona łaska',
        'bpm': 60,
        'timeSignature': '3/4',
        'altTitles': ['Błogosławiona łaska (pełna)', 'Łaska Boża'],
        'tags': ['Do Ducha', 'Psalmy'],
        'chordSets': [
          {
            'key': 'G',
            'capo': 0,
            'chords': 'G   C   D   Em\nBłogosławiona łasko, jak słodki dźwięk',
            'isDefault': true
          }
        ],
        'lyrics': 'Błogosławiona łasko, jak słodki dźwięk\nCo ocalił takiego grzesznika jak ja\n---\nByłem zgubiony, lecz teraz jestem odnaleziony'
      },
      {
        'title': 'Niech będzie błogosławione',
        'bpm': 70,
        'timeSignature': '4/4',
        'altTitles': ['Niech będzie błogosławione imię'],
        'tags': ['Do Ducha'],
        'chordSets': [
          {
            'key': 'Dm',
            'capo': 0,
            'chords': 'Dm   G   C   F\nNiech będzie błogosławione imię',
            'isDefault': true
          }
        ],
        'lyrics': 'Niech będzie błogosławione imię\nKtóre jest na ustach Boga\n---\nNiech będzie błogosławione imię\nPana'
      },
      {
        'title': 'Pryszło źródło',
        'bpm': 66,
        'timeSignature': '3/4',
        'altTitles': ['Pryszło źródło wszelkiego błogosławieństwa'],
        'tags': ['Do Ducha', 'Psalmy'],
        'chordSets': [
          {
            'key': 'F',
            'capo': 0,
            'chords': 'F   C   G   Am\nPryszło źródło wszelkiego błogosławieństwa',
            'isDefault': true
          }
        ],
        'lyrics': 'Pryszło źródło wszelkiego błogosławieństwa\nNastrój moje serce do śpiewania o Twojej łasce\n---\nPotoki miłosierdzia, bez przerwy płynące\nWzywają pieśni chwały'
      },
      {
        'title': 'Taniec w ciemności',
        'bpm': 112,
        'timeSignature': '4/4',
        'altTitles': ['Taniec'],
        'tags': ['O krzyżu'],
        'chordSets': [
          {
            'key': 'Am',
            'capo': 0,
            'chords': 'Am   F   C   G\nTaniec w ciemności',
            'isDefault': true
          }
        ],
        'lyrics': 'Taniec w ciemności\n---\nTaniec w ciemności'
      },
      {
        'title': 'Wieczny Ojcze',
        'bpm': 60,
        'timeSignature': '3/4',
        'altTitles': ['Wieczny Ojcze, silny, by ratować'],
        'tags': ['Do Ducha'],
        'chordSets': [
          {
            'key': 'C',
            'capo': 0,
            'chords': 'C   G   Am  F\nWieczny Ojcze, silny, by ratować',
            'isDefault': true
          }
        ],
        'lyrics': 'Wieczny Ojcze, silny, by ratować\nKtóry stoisz nad wściekłymi falami\n---\nTy, który tak umiłował świat\nŻe dał swego jedynego syna'
      },
      {
        'title': 'Dla Jego imienia',
        'bpm': 100,
        'timeSignature': '4/4',
        'altTitles': ['Dla imienia'],
        'tags': ['O krzyżu'],
        'chordSets': [
          {
            'key': 'D',
            'capo': 0,
            'chords': 'D   A   B   G#m\nDla Jego imienia',
            'isDefault': true
          }
        ],
        'lyrics': 'Dla Jego imienia\n---\nDla Jego imienia'
      },
      {
        'title': 'Powiedzcie to na górach',
        'bpm': 76,
        'timeSignature': '4/4',
        'altTitles': ['Na górach i wszędzie'],
        'tags': ['Do Ducha', 'Psalmy'],
        'chordSets': [
          {
            'key': 'G',
            'capo': 0,
            'chords': 'G   C   D   Em\nPowiedzcie to na górach',
            'isDefault': true
          }
        ],
        'lyrics': 'Powiedzcie to na górach\nNad wzgórzami i wszędzie\n---\nPowiedzcie to na górach\nŻe narodził się Jezus Chrystus'
      }
    ];

    for (var index = 0; index < sampleSongs.length; index++) {
      final songData = sampleSongs[index];
      // Deterministic UUID (v5): every fresh installation generates the same
      // ids for the sample songs, so syncing between devices never
      // duplicates them.
      final seedId = const Uuid().v5(
        Namespace.oid.value,
        'bandsync-seed-$index',
      );
      final song = SongModel.create(
        title: songData['title'] as String,
        lyrics: songData['lyrics'] as String,
        bpm: songData['bpm'] as int,
        timeSignature: songData['timeSignature'] as String,
      ).copyWith(id: seedId);

      final altTitles = (songData['altTitles'] as List)
          .map((alt) => AltTitleModel(songId: song.id, altTitle: alt as String))
          .toList();

      final chordSets = (songData['chordSets'] as List)
          .map((chordSet) => ChordSetModel(
                songId: song.id,
                key: chordSet['key'] as String,
                capo: chordSet['capo'] as int,
                chords: chordSet['chords'] as String,
                isDefault: chordSet['isDefault'] as bool,
              ))
          .toList();

      final tags = (songData['tags'] as List)
          .map((tag) => SongTagModel(songId: song.id, tag: tag as String))
          .toList();

      await insertSong(song, altTitles, chordSets, tags);
    }
  }
}