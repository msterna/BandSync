import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

final songEditorRepositoryProvider = Provider<SongEditorRepository>(
  (ref) => SongEditorRepositoryImpl(ref.watch(appDatabaseProvider)),
);

/// Everything the song editor loads for one song in a single read.
class SongEditData {
  final SongModel song;
  final List<String> altTitles;
  final List<String> tags;
  final List<ChordSetModel> chordSets;

  const SongEditData({
    required this.song,
    required this.altTitles,
    required this.tags,
    required this.chordSets,
  });
}

abstract class SongEditorRepository {
  /// Song with its alternative titles, tags and chord sets; `null` when the
  /// song does not exist.
  Future<SongEditData?> getSongEditData(String songId);

  /// Loads an existing song (or creates a new one when [songId] is null) and
  /// replaces its title, lyrics, tempo, time signature, alternative titles,
  /// tags and chord sets in a single transaction. Returns the song id.
  Future<String> saveSong({
    String? songId,
    required String title,
    required String lyrics,
    int? bpm,
    String? timeSignature,
    required List<String> altTitles,
    required List<String> tags,
    required List<ChordSetModel> chordSets,
  });
}

class SongEditorRepositoryImpl implements SongEditorRepository {
  final AppDatabase database;

  SongEditorRepositoryImpl(this.database);

  @override
  Future<SongEditData?> getSongEditData(String songId) async {
    return database.transaction(() async {
      final songs = await (database.select(
        database.songs,
      )..where((s) => s.id.equals(songId))).get();
      if (songs.isEmpty) return null;

      final altTitles = await (database.select(
        database.altTitles,
      )..where((t) => t.songId.equals(songId))).get();
      final tags = await (database.select(
        database.songTags,
      )..where((t) => t.songId.equals(songId))).get();
      final chordSets = await (database.select(
        database.chordSets,
      )..where((c) => c.songId.equals(songId))).get();

      final song = songs.first;
      return SongEditData(
        song: SongModel(
          id: song.id,
          title: song.title,
          lyrics: song.lyrics,
          bpm: song.bpm,
          timeSignature: song.timeSignature ?? '4/4',
          createdAt: song.createdAt,
          updatedAt: song.updatedAt,
        ),
        altTitles: altTitles.map((t) => t.altTitle).toList(),
        tags: tags.map((t) => t.tag).toList(),
        chordSets: chordSets
            .map(
              (c) {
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
              },
            )
            .toList(),
      );
    });
  }

  @override
  Future<String> saveSong({
    String? songId,
    required String title,
    required String lyrics,
    int? bpm,
    String? timeSignature,
    required List<String> altTitles,
    required List<String> tags,
    required List<ChordSetModel> chordSets,
  }) async {
    final now = DateTime.now();
    final isNew = songId == null;
    final id = songId ?? const Uuid().v4();

    final createdAt = isNew
        ? now
        : await (database.select(database.songs)..where((s) => s.id.equals(id)))
              .map((s) => s.createdAt)
              .getSingleOrNull();

    await database.transaction(() async {
      await database.songs.insertOnConflictUpdate(
        SongsCompanion(
          id: Value(id),
          title: Value(title),
          lyrics: Value(lyrics),
          bpm: Value(bpm),
          timeSignature: Value(timeSignature ?? '4/4'),
          createdAt: Value(createdAt ?? now),
          updatedAt: Value(now),
        ),
      );

      // Replace every dependent row of this song.
      await (database.delete(
        database.altTitles,
      )..where((t) => t.songId.equals(id))).go();
      await (database.delete(
        database.songTags,
      )..where((t) => t.songId.equals(id))).go();
      await (database.delete(
        database.chordSets,
      )..where((c) => c.songId.equals(id))).go();

      for (final altTitle in altTitles) {
        await database.into(database.altTitles).insert(
              AltTitlesCompanion(songId: Value(id), altTitle: Value(altTitle)),
            );
      }

      for (final tag in tags) {
        await database.into(database.songTags).insert(
              SongTagsCompanion(songId: Value(id), tag: Value(tag)),
            );
      }

      for (final chordSet in chordSets) {
        await database.into(database.chordSets).insert(
              ChordSetsCompanion(
              songId: Value(id),
              key: Value(chordSet.key),
              capo: Value(chordSet.capo),
              chords: Value(chordSet.chords),
              isDefault: Value(chordSet.isDefault),
              defaultProfileIds: Value(
                jsonEncode(chordSet.defaultProfileIds),
              ),
              visibleProfileIds: Value(
                jsonEncode(chordSet.visibleProfileIds),
              ),
            ),
          );
      }
    });

    return id;
  }
}
