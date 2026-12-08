import 'dart:convert';

import 'package:drift/drift.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';

/// Outcome of merging one remote [SyncSnapshot] into the local database.
class DatabaseSyncResult {
  const DatabaseSyncResult({
    this.songsAdded = 0,
    this.songsUpdated = 0,
    this.notesMerged = 0,
    this.profilesMerged = 0,
    this.conflicts = const [],
  });

  /// Songs present only remotely, inserted together with their children.
  final int songsAdded;

  /// Songs present on both sides with identical content but a newer remote
  /// `updatedAt`; refreshed in place.
  final int songsUpdated;

  /// Musician notes written/refreshed by the merge.
  final int notesMerged;

  /// Remote profiles this device did not know yet.
  final int profilesMerged;

  /// Songs edited on both devices with different content.
  final List<SyncConflict> conflicts;

  String describe() {
    final parts = <String>[];
    if (songsAdded > 0) parts.add('dodano $songsAdded utworów');
    if (songsUpdated > 0) parts.add('zaktualizowano $songsUpdated');
    if (notesMerged > 0) parts.add('notatki: $notesMerged');
    if (profilesMerged > 0) parts.add('profile: $profilesMerged');
    if (conflicts.isNotEmpty) parts.add('konflikty: ${conflicts.length}');
    if (parts.isEmpty) return 'Bazy są zgodne';
    return parts.join(', ');
  }
}

/// Service that exports the local Drift database as a [SyncSnapshot] and
/// merges a remote snapshot into it.
///
/// Merge rules (all applied inside a single `db.transaction`):
/// - songs known only on one side are inserted with their `alt_titles`,
///   `chord_sets` and `song_tags`;
/// - musician notes merge per `(songId, profileId)` — the newer `updatedAt`
///   wins, so notes of e.g. Guitar 1 never overwrite Pianino's notes;
/// - musician profiles merge per `profileId` — the table has no `updatedAt`
///   column, so the version already present locally keeps priority and
///   unknown remote profiles are inserted;
/// - songs present on both sides: identical content is not a conflict (and
///   refreshes `updatedAt` when the remote is newer), differing content
///   creates a [SyncConflict] resolved later by the user.
class DatabaseSyncService {
  DatabaseSyncService(this._database);

  final AppDatabase _database;

  /// Builds a snapshot of the whole local database.
  Future<SyncSnapshot> buildSnapshot() async {
    final songs = await _database.select(_database.songs).get();
    final altTitles = await _database.select(_database.altTitles).get();
    final chordSets = await _database.select(_database.chordSets).get();
    final songTags = await _database.select(_database.songTags).get();
    final profiles = await _database.select(_database.musicianProfiles).get();
    final notes = await _database.select(_database.musicianNotes).get();

    final altTitlesBySong = <String, List<String>>{};
    for (final row in altTitles) {
      altTitlesBySong.putIfAbsent(row.songId, () => []).add(row.altTitle);
    }
    final chordSetsBySong = <String, List<SyncChordSet>>{};
    for (final row in chordSets) {
      chordSetsBySong.putIfAbsent(row.songId, () => []).add(
        SyncChordSet(
          key: row.key,
          capo: row.capo,
          chords: row.chords,
          isDefault: row.isDefault,
          defaultProfileIds: SyncSongBundle.decodeDefaultProfileIds(
            row.defaultProfileIds,
          ),
        ),
      );
    }
    final tagsBySong = <String, List<String>>{};
    for (final row in songTags) {
      tagsBySong.putIfAbsent(row.songId, () => []).add(row.tag);
    }

    return SyncSnapshot(
      sentAt: DateTime.now(),
      songs: songs
          .map(
            (song) => SyncSongBundle(
              id: song.id,
              title: song.title,
              lyrics: song.lyrics,
              createdAt: song.createdAt,
              updatedAt: song.updatedAt,
              bpm: song.bpm,
              timeSignature: song.timeSignature ?? '4/4',
              altTitles: altTitlesBySong[song.id] ?? const [],
              chordSets: chordSetsBySong[song.id] ?? const [],
              tags: tagsBySong[song.id] ?? const [],
            ),
          )
          .toList(),
      profiles: profiles
          .map(
            (profile) => SyncProfileBundle(
              profileId: profile.profileId,
              role: profile.role,
              name: profile.name,
              createdAt: profile.createdAt,
            ),
          )
          .toList(),
      notes: notes
          .map(
            (note) => SyncNoteBundle(
              songId: note.songId,
              profileId: note.profileId,
              note: note.note,
              updatedAt: note.updatedAt,
            ),
          )
          .toList(),
    );
  }

  /// Merges the remote [remote] snapshot into the local database and returns
  /// the summary, including unresolved song conflicts.
  Future<DatabaseSyncResult> mergeRemoteSnapshot(SyncSnapshot remote) async {
    final local = await buildSnapshot();
    final localSongsById = {for (final song in local.songs) song.id: song};

    var songsAdded = 0;
    var songsUpdated = 0;
    var notesMerged = 0;
    var profilesMerged = 0;
    final conflicts = <SyncConflict>[];

    await _database.transaction(() async {
      // 1. Musician profiles: insert the ones this device does not know yet.
      final localProfiles = await _database
          .select(_database.musicianProfiles)
          .get();
      final localProfileIds = {
        for (final profile in localProfiles) profile.profileId,
      };
      for (final profile in remote.profiles) {
        if (localProfileIds.contains(profile.profileId)) continue;
        await _database
            .into(_database.musicianProfiles)
            .insert(
              MusicianProfilesCompanion(
                profileId: Value(profile.profileId),
                role: Value(profile.role),
                name: Value(profile.name),
                createdAt: Value(profile.createdAt),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        profilesMerged++;
      }

      // 2. Songs.
      for (final remoteSong in remote.songs) {
        final localSong = localSongsById[remoteSong.id];

        if (localSong == null) {
          // New song: insert it together with alt titles, chord sets and tags.
          await _writeSongBundle(remoteSong);
          songsAdded++;
          continue;
        }

        if (localSong.sameContentAs(remoteSong)) {
          // No content conflict: refresh to the newer timestamp.
          if (remoteSong.updatedAt.isAfter(localSong.updatedAt)) {
            await (_database.update(
              _database.songs,
            )..where((row) => row.id.equals(remoteSong.id))).write(
              SongsCompanion(updatedAt: Value(remoteSong.updatedAt)),
            );
            songsUpdated++;
          }
          continue;
        }

        // Same song edited on both devices with different content.
        final localIsNewer = localSong.updatedAt.isAfter(remoteSong.updatedAt);
        conflicts.add(
          SyncConflict(
            songId: remoteSong.id,
            title: remoteSong.title.isNotEmpty
                ? remoteSong.title
                : localSong.title,
            local: localSong,
            remote: remoteSong,
            // Without a user decision the newer version is the safe default.
            suggestedSide: localIsNewer
                ? SyncConflictSide.local
                : SyncConflictSide.remote,
          ),
        );
      }

      // 3. Musician notes: the newer updatedAt wins per (songId, profileId).
      final localNotes = await _database.select(_database.musicianNotes).get();
      final localNotesByKey = {
        for (final note in localNotes) _noteKey(note.songId, note.profileId): note,
      };
      for (final remoteNote in remote.notes) {
        final localNote = localNotesByKey[
            _noteKey(remoteNote.songId, remoteNote.profileId)];
        if (localNote != null &&
            !remoteNote.updatedAt.isAfter(localNote.updatedAt)) {
          continue;
        }
        await _database
            .into(_database.musicianNotes)
            .insert(
              MusicianNotesCompanion(
                songId: Value(remoteNote.songId),
                profileId: Value(remoteNote.profileId),
                note: Value(remoteNote.note),
                updatedAt: Value(remoteNote.updatedAt),
              ),
              mode: InsertMode.insertOrReplace,
            );
        notesMerged++;
      }
    });

    return DatabaseSyncResult(
      songsAdded: songsAdded,
      songsUpdated: songsUpdated,
      notesMerged: notesMerged,
      profilesMerged: profilesMerged,
      conflicts: conflicts,
    );
  }

  /// Writes one song bundle (replacing its children), used when a conflict is
  /// resolved by overwriting the local version with the remote one.
  Future<void> applyRemoteSong(SyncSongBundle song) async {
    await _database.transaction(() => _writeSongBundle(song));
  }

  Future<void> _writeSongBundle(SyncSongBundle song) async {
    await _database
        .into(_database.songs)
        .insert(
          SongsCompanion(
            id: Value(song.id),
            title: Value(song.title),
            lyrics: Value(song.lyrics),
            bpm: Value(song.bpm),
            timeSignature: Value(song.timeSignature),
            createdAt: Value(song.createdAt),
            updatedAt: Value(song.updatedAt),
          ),
          mode: InsertMode.insertOrReplace,
        );

    // Replace children so rows removed on the remote side are propagated.
    await (_database.delete(
      _database.altTitles,
    )..where((row) => row.songId.equals(song.id))).go();
    for (final altTitle in song.altTitles) {
      await _database
          .into(_database.altTitles)
          .insert(
            AltTitlesCompanion(songId: Value(song.id), altTitle: Value(altTitle)),
            mode: InsertMode.insertOrIgnore,
          );
    }

    await (_database.delete(
      _database.chordSets,
    )..where((row) => row.songId.equals(song.id))).go();
    for (final set in song.chordSets) {
      await _database
          .into(_database.chordSets)
          .insert(
            ChordSetsCompanion(
              songId: Value(song.id),
              key: Value(set.key),
              capo: Value(set.capo),
              chords: Value(set.chords),
              isDefault: Value(set.isDefault),
              defaultProfileIds: Value(jsonEncode(set.defaultProfileIds)),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    await (_database.delete(
      _database.songTags,
    )..where((row) => row.songId.equals(song.id))).go();
    for (final tag in song.tags) {
      await _database
          .into(_database.songTags)
          .insert(
            SongTagsCompanion(songId: Value(song.id), tag: Value(tag)),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  static String _noteKey(String songId, String profileId) =>
      '$songId#$profileId';
}