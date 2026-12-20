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
/// - an incoming song with an unknown `id` whose normalized title and lyrics
///   already exist locally under another `id` never creates a duplicate
///   `songs` row: its children (alt titles, chord sets matched by
///   key/capo/chords, tags) are merged into the existing local song and
///   musician notes are re-pointed to it;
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
      final defaultIds = SyncSongBundle.decodeDefaultProfileIds(
        row.defaultProfileIds,
      );
      // A null visible_profile_ids marks a legacy row: ship its default
      // assignments as the visibility so no profile association is lost.
      chordSetsBySong.putIfAbsent(row.songId, () => []).add(
        SyncChordSet(
          key: row.key,
          capo: row.capo,
          chords: row.chords,
          isDefault: row.isDefault,
          defaultProfileIds: defaultIds,
          visibleProfileIds: row.visibleProfileIds == null
              ? defaultIds
              : SyncSongBundle.decodeDefaultProfileIds(row.visibleProfileIds),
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
    // Content-based index used to detect songs that exist locally under a
    // different UUID (same normalized title + lyrics).
    final localSongsByContentKey = <String, SyncSongBundle>{};
    for (final song in local.songs) {
      localSongsByContentKey.putIfAbsent(
        _contentKey(song.title, song.lyrics),
        () => song,
      );
    }
    // Remote song id -> local song id its content was merged into. Musician
    // notes arriving for a deduplicated song are re-pointed to the local row.
    final songIdRemap = <String, String>{};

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
          // Unknown id: check whether the same song already exists locally
          // under a different UUID (identical normalized title + lyrics).
          final existing = localSongsByContentKey[
              _contentKey(remoteSong.title, remoteSong.lyrics)];
          if (existing != null) {
            // Never create a duplicate `songs` row: merge the incoming
            // children into the existing local song instead.
            songIdRemap[remoteSong.id] = existing.id;
            await _mergeSongIntoExistingSong(existing.id, remoteSong);
            continue;
          }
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
        // A note for a song merged into an existing local row must follow
        // that row's id, otherwise it would point at a nonexistent song.
        final targetSongId =
            songIdRemap[remoteNote.songId] ?? remoteNote.songId;
        final localNote = localNotesByKey[
            _noteKey(targetSongId, remoteNote.profileId)];
        if (localNote != null &&
            !remoteNote.updatedAt.isAfter(localNote.updatedAt)) {
          continue;
        }
        await _database
            .into(_database.musicianNotes)
            .insert(
              MusicianNotesCompanion(
                songId: Value(targetSongId),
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

  /// Merges the local musician profile [sourceProfileId] into the profile
  /// identified by [targetProfileId] — used when a connecting client decides
  /// to join an existing master profile with the same name and role:
  /// - musician notes are re-pointed to the target profile, the newer
  ///   `updatedAt` winning per song, so neither side's notes are lost;
  /// - when the target profile row already exists locally, the source row is
  ///   removed (the master's version is canonical);
  /// - when it does not exist yet, the local row is swapped in place to the
  ///   target `profileId`, keeping the active profile valid.
  /// The SharedPreferences active-profile pointer is the caller's job.
  Future<void> mergeProfileInto(
    String sourceProfileId,
    String targetProfileId,
  ) async {
    if (sourceProfileId == targetProfileId) return;
    await _database.transaction(() async {
      final targetExists =
          await (_database.select(
            _database.musicianProfiles,
          )..where((p) => p.profileId.equals(targetProfileId))).getSingleOrNull() !=
          null;

      // Re-point every note of the source profile to the target profile;
      // per song the newer updatedAt wins.
      final sourceNotes = await (_database.select(
        _database.musicianNotes,
      )..where((n) => n.profileId.equals(sourceProfileId))).get();
      for (final note in sourceNotes) {
        final targetNote = await (_database.select(
          _database.musicianNotes,
        )
              ..where(
                (n) =>
                    n.songId.equals(note.songId) &
                    n.profileId.equals(targetProfileId),
              ))
            .getSingleOrNull();
        if (targetNote != null && !note.updatedAt.isAfter(targetNote.updatedAt)) {
          continue;
        }
        await _database
            .into(_database.musicianNotes)
            .insert(
              MusicianNotesCompanion(
                songId: Value(note.songId),
                profileId: Value(targetProfileId),
                note: Value(note.note),
                updatedAt: Value(note.updatedAt),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }

      // Re-point chord-set profile associations (both the per-profile
      // defaults and the visibility lists) that reference the retired
      // profile id, so the merged profile keeps the local chord sets (and
      // the next sync no longer sees divergent id lists as a content
      // conflict).
      final chordSets = await (_database.select(
        _database.chordSets,
      )).get();
      for (final set in chordSets) {
        final defaultIds = SyncSongBundle.decodeDefaultProfileIds(
          set.defaultProfileIds,
        );
        // A null visible_profile_ids marks a legacy row whose effective
        // visibility follows its default assignments.
        final visibleIds = set.visibleProfileIds == null
            ? defaultIds
            : SyncSongBundle.decodeDefaultProfileIds(set.visibleProfileIds);

        final updatedDefaults = defaultIds.contains(sourceProfileId)
            ? _repointProfileIds(defaultIds, sourceProfileId, targetProfileId)
            : null;
        final updatedVisible = visibleIds.contains(sourceProfileId)
            ? _repointProfileIds(visibleIds, sourceProfileId, targetProfileId)
            : null;
        if (updatedDefaults == null && updatedVisible == null) continue;

        var companion = const ChordSetsCompanion();
        if (updatedDefaults != null) {
          companion = companion.copyWith(
            defaultProfileIds: Value(jsonEncode(updatedDefaults)),
          );
        }
        if (updatedVisible != null) {
          companion = companion.copyWith(
            visibleProfileIds: Value(jsonEncode(updatedVisible)),
          );
        }
        await (_database.update(
          _database.chordSets,
        )..where(
          (c) =>
              c.songId.equals(set.songId) &
              c.key.equals(set.key) &
              c.capo.equals(set.capo),
        )).write(companion);
      }

      if (targetExists) {
        // The master's profile row is already present locally: drop the
        // duplicate source row instead.
        await (_database.delete(
          _database.musicianProfiles,
        )..where((p) => p.profileId.equals(sourceProfileId))).go();
      } else {
        // No local row for the matched id yet: swap the source entry to it,
        // so the active profile keeps pointing at an existing row until the
        // next sync brings the master's version.
        await (_database.update(
          _database.musicianProfiles,
        )..where((p) => p.profileId.equals(sourceProfileId))).write(
          MusicianProfilesCompanion(profileId: Value(targetProfileId)),
        );
      }

      // Every source note has been re-pointed (or deliberately skipped as
      // older) above; remove the leftovers so no note is orphaned under the
      // retired profile id.
      await (_database.delete(
        _database.musicianNotes,
      )..where((n) => n.profileId.equals(sourceProfileId))).go();
    });
  }

  /// Merges a remote song whose content already exists locally under a
  /// different UUID into [existingSongId], without creating a duplicate
  /// `songs` row: alt titles, chord sets and tags missing on the existing
  /// song are added, and its `updatedAt` is refreshed when the remote copy
  /// is newer.
  Future<void> _mergeSongIntoExistingSong(
    String existingSongId,
    SyncSongBundle remoteSong,
  ) async {
    final existingSong = await (_database.select(
      _database.songs,
    )..where((row) => row.id.equals(existingSongId))).getSingle();

    // Refresh the timestamp when the incoming copy is the newer edit.
    if (remoteSong.updatedAt.isAfter(existingSong.updatedAt)) {
      await (_database.update(
        _database.songs,
      )..where((row) => row.id.equals(existingSongId))).write(
        SongsCompanion(updatedAt: Value(remoteSong.updatedAt)),
      );
    }

    // Alt titles: keep the ones the existing song already has, add the rest.
    final existingAltTitles = await (
      _database.select(
        _database.altTitles,
      )..where((row) => row.songId.equals(existingSongId))
    ).get();
    final existingAltTitleValues = {
      for (final row in existingAltTitles) row.altTitle,
    };
    for (final altTitle in remoteSong.altTitles) {
      if (existingAltTitleValues.contains(altTitle)) continue;
      await _database
          .into(_database.altTitles)
          .insert(
            AltTitlesCompanion(
              songId: Value(existingSongId),
              altTitle: Value(altTitle),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    // Chord sets: skip duplicates matched by (key, capo, chords). The table
    // primary key is (songId, key, capo), so a set with the same key and capo
    // but different chords can never be stored twice either.
    final existingChordSets = await (
      _database.select(
        _database.chordSets,
      )..where((row) => row.songId.equals(existingSongId))
    ).get();
    final existingChordSetKeys = {
      for (final row in existingChordSets)
        '${row.key}|${row.capo}|${row.chords}',
    };
    for (final set in remoteSong.chordSets) {
      final chordSetKey = '${set.key}|${set.capo}|${set.chords}';
      if (existingChordSetKeys.contains(chordSetKey)) continue;
      await _database
          .into(_database.chordSets)
          .insert(
            ChordSetsCompanion(
              songId: Value(existingSongId),
              key: Value(set.key),
              capo: Value(set.capo),
              chords: Value(set.chords),
              isDefault: Value(set.isDefault),
              defaultProfileIds: Value(jsonEncode(set.defaultProfileIds)),
              visibleProfileIds: Value(jsonEncode(set.visibleProfileIds)),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    // Tags: add only the ones missing on the existing song.
    final existingTags = await (
      _database.select(
        _database.songTags,
      )..where((row) => row.songId.equals(existingSongId))
    ).get();
    final existingTagValues = {for (final row in existingTags) row.tag};
    for (final tag in remoteSong.tags) {
      if (existingTagValues.contains(tag)) continue;
      await _database
          .into(_database.songTags)
          .insert(
            SongTagsCompanion(
              songId: Value(existingSongId),
              tag: Value(tag),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  /// Maps [sourceProfileId] to [targetProfileId] in a list of profile ids,
  /// de-duplicating the result (used when two profiles are merged).
  static List<String> _repointProfileIds(
    List<String> ids,
    String sourceProfileId,
    String targetProfileId,
  ) {
    final updated = <String>[];
    for (final id in ids) {
      final mapped = id == sourceProfileId ? targetProfileId : id;
      if (!updated.contains(mapped)) updated.add(mapped);
    }
    return updated;
  }

  /// Normalizes text for content comparison: unifies `\r\n` to `\n`, trims
  /// surrounding whitespace and lowercases.
  static String _normalizeText(String text) =>
      text.replaceAll('\r\n', '\n').trim().toLowerCase();

  /// Separator that cannot appear in normalized text, so content keys of two
  /// different songs never collide.
  static final String _contentKeySeparator = String.fromCharCode(0);

  /// Content identity of a song: normalized main title plus normalized lyrics.
  /// Two songs sharing this key are the same song even under different UUIDs.
  static String _contentKey(String title, String lyrics) =>
      '${_normalizeText(title)}$_contentKeySeparator${_normalizeText(lyrics)}';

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
              visibleProfileIds: Value(jsonEncode(set.visibleProfileIds)),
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