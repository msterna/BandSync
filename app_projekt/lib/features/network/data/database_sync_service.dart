import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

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

  /// Songs edited on both devices with different content, each carrying the
  /// per-layer (tekst / akordy / notatki) conflicts awaiting a decision.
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
/// Songs are identified across devices with the 3-priority rule
/// ([matchSyncSongs]): exact UUID first, then the normalized title set
/// (main title + alternative titles), and a song with no match at all is a
/// new song inserted without asking.
///
/// Merge rules for a matched pair of songs (all applied inside a single
/// `db.transaction`), checked independently per layer:
/// - Warstwa A (tekst + metadane): identical lyrics merge alt titles, tags
///   and tempo as set unions and refresh `updatedAt` when the remote copy is
///   newer; differing lyrics create a [SyncConflict] the user resolves with
///   "Wersja A / Wersja B / Utwórz nowy" — nothing is written until then;
/// - Warstwa B (zestawy akordów): sets with identical `(key, capo, chords)`
///   merge automatically as the union of `visibleProfileIds` and
///   `defaultProfileIds`; every remaining remote set becomes a decision item
///   ("Dodaj jako nowy / Zamień z zachowaniem przypisań / Pomiń");
/// - Warstwa C (notatki): notes of other profiles always win by `updatedAt`
///   automatically (Master -> Klient); the active profile's own note
///   ([protectedProfileId]) conflicts resolve as "Zachowaj A / Użyj B /
///   Połącz".
///
/// Musician profiles merge per `profileId` — the table has no `updatedAt`
/// column, so the version already present locally keeps priority and
/// unknown remote profiles are inserted.
class DatabaseSyncService {
  DatabaseSyncService(this._database);

  final AppDatabase _database;
  final Uuid _uuid = const Uuid();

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
  /// the summary, including the per-layer unresolved song conflicts.
  ///
  /// [protectedProfileId] marks this device's active profile: notes of other
  /// profiles merge automatically (newer `updatedAt` wins), while a differing
  /// note of the protected profile becomes a Warstwa C conflict instead of
  /// silently overwriting the local text.
  Future<DatabaseSyncResult> mergeRemoteSnapshot(
    SyncSnapshot remote, {
    String? protectedProfileId,
  }) async {
    final local = await buildSnapshot();
    // Remote notes grouped by their song id: the layer helpers read them
    // instead of re-querying the snapshot.
    final remoteNotesBySong = <String, List<SyncNoteBundle>>{};
    for (final note in remote.notes) {
      remoteNotesBySong.putIfAbsent(note.songId, () => []).add(note);
    }
    // Remote song id -> local song id it matched (UUID or title set). Notes
    // of a title-matched song are re-pointed to the local row so no note is
    // ever orphaned under the remote UUID.
    final songIdRemap = <String, String>{};
    // Local song ids that produced a Warstwa A conflict: their musician
    // notes must not be auto-merged (the songs may still diverge into two
    // separate songs when the user picks "Utwórz nowy").
    final textConflictSongIds = <String>{};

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

      // 2. Songs: 3-priority matching, then the independent layer checks.
      final matches = matchSyncSongs(local.songs, remote.songs);
      for (final match in matches) {
        final remoteSong = match.remote;
        final localSong = match.local;

        if (localSong == null) {
          // Priorytet 3: brand-new song — inserted without asking.
          await _writeSongBundle(remoteSong);
          songsAdded++;
          continue;
        }

        songIdRemap[remoteSong.id] = localSong.id;

        // Warstwa A: lyrics + metadata (title, altTitles, tags, BPM, metrum).
        final lyricsIdentical =
            _normalizeText(remoteSong.lyrics) == _normalizeText(localSong.lyrics);
        final metadataIdentical = _metadataSignature(remoteSong) ==
            _metadataSignature(localSong);
        if (!lyricsIdentical || !metadataIdentical) {
          // Both sides edited the song: nothing is written yet — the user
          // decides on the conflict screen (Wersja A / Wersja B / Utwórz
          // nowy). Layers B and C are collected on the same conflict object.
          textConflictSongIds.add(localSong.id);
          final localIsNewer =
              localSong.updatedAt.isAfter(remoteSong.updatedAt);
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
              chordSetConflicts: await _collectChordSetConflicts(
                localSong,
                remoteSong,
              ),
              noteConflict: await _collectNoteConflict(
                localSongId: localSong.id,
                remoteNotes: remoteNotesBySong[remoteSong.id] ?? const [],
                protectedProfileId: protectedProfileId,
              ),
              remoteNotes: remoteNotesBySong[remoteSong.id] ?? const [],
            ),
          );
          continue;
        }

        // Identical Warstwa A: merge the metadata children as set unions
        // (alt titles / tags), refresh the timestamp and merge the layers
        // that never need a decision.
        await _mergeIdenticalTextChildren(localSong.id, remoteSong);
        if (remoteSong.updatedAt.isAfter(localSong.updatedAt)) {
          await (_database.update(
            _database.songs,
          )..where((row) => row.id.equals(localSong.id))).write(
            SongsCompanion(updatedAt: Value(remoteSong.updatedAt)),
          );
          songsUpdated++;
        }
        songsUpdated += await _mergeChordSetsAuto(localSong, remoteSong);
        notesMerged += await _mergeOtherProfileNotes(
          localSongId: localSong.id,
          remoteNotes: remoteNotesBySong[remoteSong.id] ?? const [],
          protectedProfileId: protectedProfileId,
        );
      }

      // 3. Musician notes of songs that did not produce a Warstwa A conflict
      //    this round: other profiles merge automatically (newest wins); the
      //    protected profile's own note is skipped here — its conflicts were
      //    collected per matched pair above (a note whose song matched
      //    nothing is still auto-merged for other profiles only).
      final conflicted = textConflictSongIds;
      final localNotes = await _database.select(_database.musicianNotes).get();
      final localNotesByKey = {
        for (final note in localNotes) _noteKey(note.songId, note.profileId): note,
      };
      for (final remoteNote in remote.notes) {
        final targetSongId = songIdRemap[remoteNote.songId] ?? remoteNote.songId;
        if (conflicted.contains(targetSongId)) continue;
        if (remoteNote.profileId == protectedProfileId) continue;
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

  // -- Warstwa A helpers ------------------------------------------------------

  /// Normalized signature of the song metadata compared by Warstwa A (the
  /// main title is compared separately through the title set, so it is not
  /// part of this signature — a renamed song keeps matching by its titles).
  static String _metadataSignature(SyncSongBundle song) => jsonEncode({
        'bpm': song.bpm,
        'timeSignature': song.timeSignature,
        'altTitles': ([...song.altTitles]..sort()),
        'tags': ([...song.tags]..sort()),
      });

  /// Merges the alt titles and tags of a song whose Warstwa A text is
  /// identical on both sides: the union of both lists, without touching the
  /// main title, lyrics or chord sets.
  Future<void> _mergeIdenticalTextChildren(
    String localSongId,
    SyncSongBundle remoteSong,
  ) async {
    final existingAltTitles = await (
      _database.select(
        _database.altTitles,
      )..where((row) => row.songId.equals(localSongId))
    ).get();
    final altTitleValues = {for (final row in existingAltTitles) row.altTitle};
    for (final altTitle in remoteSong.altTitles) {
      if (altTitleValues.contains(altTitle)) continue;
      await _database
          .into(_database.altTitles)
          .insert(
            AltTitlesCompanion(
              songId: Value(localSongId),
              altTitle: Value(altTitle),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    final existingTags = await (
      _database.select(
        _database.songTags,
      )..where((row) => row.songId.equals(localSongId))
    ).get();
    final tagValues = {for (final row in existingTags) row.tag};
    for (final tag in remoteSong.tags) {
      if (tagValues.contains(tag)) continue;
      await _database
          .into(_database.songTags)
          .insert(
            SongTagsCompanion(songId: Value(localSongId), tag: Value(tag)),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  // -- Warstwa B helpers ------------------------------------------------------

  /// Identity of a chord set inside one song: the table primary key is
  /// `(songId, key, capo)`, so `(key, capo)` alone identifies the set.
  static String _chordSetIdentity(SyncChordSet set) => '${set.key}|${set.capo}';

  static String _chordSetContent(SyncChordSet set) =>
      '${set.key}|${set.capo}|${set.chords}';

  /// Compares the chord sets of a matched pair: remote sets whose content
  /// `(key, capo, chords)` already exists locally merge their profile
  /// assignments automatically (returns the number of sets written), and
  /// every remaining remote set becomes a [SyncChordSetConflict] decision
  /// item carrying the local sets available as replacement targets.
  Future<List<SyncChordSetConflict>> _collectChordSetConflicts(
    SyncSongBundle localSong,
    SyncSongBundle remoteSong,
  ) async {
    final localRows = await (_database.select(
      _database.chordSets,
    )..where((row) => row.songId.equals(localSong.id))).get();
    final localByIdentity = {
      for (final row in localRows) '${row.key}|${row.capo}': row,
    };
    final localContentKeys = {
      for (final row in localRows) '${row.key}|${row.capo}|${row.chords}',
    };

    // Local option list for the replacement targets (stable order).
    final localOptions = localRows
        .map(
          (row) => SyncChordSet(
            key: row.key,
            capo: row.capo,
            chords: row.chords,
            isDefault: row.isDefault,
            defaultProfileIds: SyncSongBundle.decodeDefaultProfileIds(
              row.defaultProfileIds,
            ),
            visibleProfileIds: row.visibleProfileIds == null
                ? SyncSongBundle.decodeDefaultProfileIds(row.defaultProfileIds)
                : SyncSongBundle.decodeDefaultProfileIds(row.visibleProfileIds),
          ),
        )
        .toList();

    final decisions = <SyncChordSetConflict>[];
    for (final remoteSet in remoteSong.chordSets) {
      if (localContentKeys.contains(_chordSetContent(remoteSet))) {
        // Identical content: merge the profile assignments as a union so no
        // profile loses visibility or default-set status.
        final localRow = localByIdentity[_chordSetIdentity(remoteSet)];
        if (localRow != null) {
          await _mergeChordSetAssignments(localRow, remoteSet);
        }
        continue;
      }
      decisions.add(
        SyncChordSetConflict(
          remoteSet: remoteSet,
          localOptions: List.of(localOptions),
        ),
      );
    }
    return decisions;
  }

  /// Merges one identical-content chord set: the local row keeps its content
  /// and gains the union of both sides' `defaultProfileIds` and
  /// `visibleProfileIds`.
  Future<void> _mergeChordSetAssignments(
    ChordSet localRow,
    SyncChordSet remoteSet,
  ) async {
    final localDefaults = SyncSongBundle.decodeDefaultProfileIds(
      localRow.defaultProfileIds,
    );
    final localVisible = localRow.visibleProfileIds == null
        ? localDefaults
        : SyncSongBundle.decodeDefaultProfileIds(localRow.visibleProfileIds);

    final mergedDefaults = {...localDefaults, ...remoteSet.defaultProfileIds}.toList();
    final mergedVisible = {...localVisible, ...remoteSet.visibleProfileIds}.toList();

    // A legacy NULL visibility keeps its NULL semantics only while the union
    // adds nothing; an explicit union is stored as a real list.
    final defaultJson = jsonEncode(mergedDefaults);
    final visibleJson = jsonEncode(mergedVisible);
    if (defaultJson == localRow.defaultProfileIds &&
        (localRow.visibleProfileIds == null
            ? visibleJson == jsonEncode(localDefaults)
            : visibleJson == localRow.visibleProfileIds)) {
      return; // nothing changed
    }
    await (_database.update(
      _database.chordSets,
    )..where(
      (row) =>
          row.songId.equals(localRow.songId) &
          row.key.equals(localRow.key) &
          row.capo.equals(localRow.capo),
    )).write(
      ChordSetsCompanion(
        defaultProfileIds: Value(defaultJson),
        visibleProfileIds: Value(visibleJson),
      ),
    );
  }

  /// Auto-merges the chord sets of a song whose Warstwa A text is identical
  /// on both sides: identical-content sets merge their assignments, sets that
  /// exist only remotely are added (the song is in agreement, so no decision
  /// is needed). Returns the number of written sets.
  Future<int> _mergeChordSetsAuto(
    SyncSongBundle localSong,
    SyncSongBundle remoteSong,
  ) async {
    final localRows = await (_database.select(
      _database.chordSets,
    )..where((row) => row.songId.equals(localSong.id))).get();
    final localByIdentity = {
      for (final row in localRows) '${row.key}|${row.capo}': row,
    };
    final localContentKeys = {
      for (final row in localRows) '${row.key}|${row.capo}|${row.chords}',
    };

    var written = 0;
    for (final remoteSet in remoteSong.chordSets) {
      if (localContentKeys.contains(_chordSetContent(remoteSet))) {
        final localRow = localByIdentity[_chordSetIdentity(remoteSet)];
        if (localRow != null) {
          await _mergeChordSetAssignments(localRow, remoteSet);
          written++;
        }
        continue;
      }
      await _database
          .into(_database.chordSets)
          .insert(
            ChordSetsCompanion(
              songId: Value(localSong.id),
              key: Value(remoteSet.key),
              capo: Value(remoteSet.capo),
              chords: Value(remoteSet.chords),
              isDefault: Value(remoteSet.isDefault),
              defaultProfileIds: Value(jsonEncode(remoteSet.defaultProfileIds)),
              visibleProfileIds: Value(jsonEncode(remoteSet.visibleProfileIds)),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      written++;
    }
    return written;
  }

  // -- Warstwa C helpers ------------------------------------------------------

  /// Builds the Warstwa C conflict of a matched pair: only the protected
  /// (active) profile's own note can conflict — notes of other profiles never
  /// reach this decision. Returns null when the notes match, when only one
  /// side has a note, or when no profile is protected.
  Future<SyncNoteConflict?> _collectNoteConflict({
    required String localSongId,
    required List<SyncNoteBundle> remoteNotes,
    String? protectedProfileId,
  }) async {
    if (protectedProfileId == null) return null;
    final localNote = await (_database.select(
      _database.musicianNotes,
    )
          ..where(
            (row) =>
                row.songId.equals(localSongId) &
                row.profileId.equals(protectedProfileId),
          ))
        .getSingleOrNull();
    SyncNoteBundle? remoteNote;
    for (final note in remoteNotes) {
      if (note.profileId == protectedProfileId) {
        remoteNote = note;
        break;
      }
    }
    final localText = localNote?.note ?? '';
    final remoteText = remoteNote?.note ?? '';
    if (localText == remoteText) return null;
    if (localText.trim().isEmpty && remoteText.trim().isEmpty) return null;
    return SyncNoteConflict(localNote: localText, remoteNote: remoteText);
  }

  /// Auto-merges the notes of profiles other than [protectedProfileId] for
  /// one matched song: newest `updatedAt` wins per profile. Returns the
  /// number of notes written.
  Future<int> _mergeOtherProfileNotes({
    required String localSongId,
    required List<SyncNoteBundle> remoteNotes,
    String? protectedProfileId,
  }) async {
    var written = 0;
    for (final remoteNote in remoteNotes) {
      if (remoteNote.profileId == protectedProfileId) continue;
      final localNote = await (_database.select(
        _database.musicianNotes,
      )
            ..where(
              (row) =>
                  row.songId.equals(localSongId) &
                  row.profileId.equals(remoteNote.profileId),
            ))
          .getSingleOrNull();
      if (localNote != null &&
          !remoteNote.updatedAt.isAfter(localNote.updatedAt)) {
        continue;
      }
      await _database
          .into(_database.musicianNotes)
          .insert(
            MusicianNotesCompanion(
              songId: Value(localSongId),
              profileId: Value(remoteNote.profileId),
              note: Value(remoteNote.note),
              updatedAt: Value(remoteNote.updatedAt),
            ),
            mode: InsertMode.insertOrReplace,
          );
      written++;
    }
    return written;
  }

  /// Writes one song bundle (replacing its children), used when a conflict is
  /// resolved by overwriting the local version with the remote one.
  Future<void> applyRemoteSong(SyncSongBundle song) async {
    await _database.transaction(() => _writeSongBundle(song));
  }

  /// Applies the user's per-layer decisions of one [conflict] atomically in
  /// a single transaction:
  ///
  /// - Warstwa A: `local` keeps the local version untouched, `remote`
  ///   overwrites the song with the remote bundle, `createNew` keeps both
  ///   versions as separate songs — a UUID-matched pair stores the local
  ///   version under a new UUID before the remote bundle takes over the row,
  ///   a title-matched pair (different UUIDs) only adds the remote bundle
  ///   (layers B and C are then skipped in both cases);
  /// - Warstwa B: per decision item, `addNew` inserts the remote set as it
  ///   arrived, `replace` deletes the chosen local set (matched by
  ///   `(key, capo)`) when its identity differs from the incoming one and
  ///   writes the remote content in its place, merging the replaced set's
  ///   `visibleProfileIds` / `defaultProfileIds` into the result,
  ///   `skip` changes nothing;
  /// - Warstwa C: `keepLocal` / `useRemote` write the chosen note text,
  ///   `mergeBoth` joins both versions with a dashed separator;
  /// - afterwards the notes of the other profiles carried by the conflict
  ///   merge automatically (newest `updatedAt` wins) for the surviving song.
  ///
  /// [protectedProfileId] marks the active profile whose own note is the
  /// Warstwa C decision (other profiles never need a decision).
  Future<void> applyConflictDecisions(
    SyncConflict conflict, {
    String? protectedProfileId,
  }) async {
    final textDecision = conflict.textDecision;
    if (textDecision == null) return;

    await _database.transaction(() async {
      var survivingSongId = conflict.songId;

      // Warstwa A.
      switch (textDecision) {
        case SyncTextDecision.local:
          break; // the local version already is the database state
        case SyncTextDecision.remote:
          await _writeSongBundle(conflict.remote);
        case SyncTextDecision.createNew:
          // Both versions coexist as separate songs; layers B and C are
          // skipped for this pair. A UUID-matched pair duplicates the local
          // version under a fresh UUID first, so the remote bundle can take
          // over the matched row. A title-matched pair already carries
          // different UUIDs: the local row keeps its own id untouched and
          // only the remote bundle is added under remote.id — duplicating
          // the local song here would leave a third copy in the database.
          if (conflict.remote.id == conflict.local.id) {
            await _duplicateSongInTransaction(conflict.local);
          }
          await _writeSongBundle(conflict.remote);
          return;
      }

      // Warstwa B: one decision per differing remote chord set.
      for (final item in conflict.chordSetConflicts) {
        switch (item.decision) {
          case null:
            break; // no decision picked: the remote set changes nothing
          case SyncChordSetDecision.addNew:
            await _insertChordSet(
              songId: survivingSongId,
              set: item.remoteSet,
              mode: InsertMode.insertOrIgnore,
            );
          case SyncChordSetDecision.replace:
            final target = item.target == null ||
                    item.target! < 0 ||
                    item.target! >= item.localOptions.length
                ? null
                : item.localOptions[item.target!];
            if (target == null) continue;
            // A local set already sitting at the incoming (key, capo) is
            // overwritten by the insert below: its assignments join the
            // merge so no profile loses visibility or default status.
            final overwritten = item.localOptions
                .where(
                  (option) =>
                      option.key == item.remoteSet.key &&
                      option.capo == item.remoteSet.capo &&
                      !identical(option, target),
                )
                .toList();
            // The replaced set leaves the song when its identity differs
            // from the incoming one — delete it first so "replace" never
            // leaves two sets behind.
            if (target.key != item.remoteSet.key ||
                target.capo != item.remoteSet.capo) {
              await (_database.delete(
                _database.chordSets,
              )..where(
                (row) =>
                    row.songId.equals(survivingSongId) &
                    row.key.equals(target.key) &
                    row.capo.equals(target.capo),
              ))
                  .go();
            }
            // The replaced set's profile assignments are merged into the
            // incoming content, so no profile loses visibility or default
            // status.
            await _insertChordSet(
              songId: survivingSongId,
              set: SyncChordSet(
                key: item.remoteSet.key,
                capo: item.remoteSet.capo,
                chords: item.remoteSet.chords,
                isDefault: item.remoteSet.isDefault,
                defaultProfileIds: {
                  ...target.defaultProfileIds,
                  for (final option in overwritten)
                    ...option.defaultProfileIds,
                  ...item.remoteSet.defaultProfileIds,
                }.toList(),
                visibleProfileIds: {
                  ...target.visibleProfileIds,
                  for (final option in overwritten)
                    ...option.visibleProfileIds,
                  ...item.remoteSet.visibleProfileIds,
                }.toList(),
              ),
              mode: InsertMode.replace,
            );
          case SyncChordSetDecision.skip:
            break;
        }
      }

      // Warstwa C: the active profile's own note.
      final noteConflict = conflict.noteConflict;
      if (noteConflict != null && noteConflict.decision != null) {
        final String mergedNote;
        switch (noteConflict.decision!) {
          case SyncNoteDecision.keepLocal:
            mergedNote = noteConflict.localNote;
          case SyncNoteDecision.useRemote:
            mergedNote = noteConflict.remoteNote;
          case SyncNoteDecision.mergeBoth:
            final local = noteConflict.localNote.trim();
            final remote = noteConflict.remoteNote.trim();
            mergedNote = (local.isEmpty || remote == local)
                ? (remote.isEmpty ? local : remote)
                : '$local\n---\n$remote';
        }
        if (protectedProfileId != null && mergedNote.isNotEmpty) {
          await _database
              .into(_database.musicianNotes)
              .insert(
                MusicianNotesCompanion(
                  songId: Value(survivingSongId),
                  profileId: Value(protectedProfileId),
                  note: Value(mergedNote),
                  updatedAt: Value(DateTime.now()),
                ),
                mode: InsertMode.insertOrReplace,
              );
        }
      }

      // Deferred Warstwa C auto-merge: the notes of the other profiles that
      // waited for the Warstwa A decision, newest `updatedAt` wins.
      for (final remoteNote in conflict.remoteNotes) {
        if (remoteNote.profileId == protectedProfileId) continue;
        final localNote = await (_database.select(
          _database.musicianNotes,
        )
              ..where(
                (row) =>
                    row.songId.equals(survivingSongId) &
                    row.profileId.equals(remoteNote.profileId),
              ))
            .getSingleOrNull();
        if (localNote != null &&
            !remoteNote.updatedAt.isAfter(localNote.updatedAt)) {
          continue;
        }
        await _database
            .into(_database.musicianNotes)
            .insert(
              MusicianNotesCompanion(
                songId: Value(survivingSongId),
                profileId: Value(remoteNote.profileId),
                note: Value(remoteNote.note),
                updatedAt: Value(remoteNote.updatedAt),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    });
  }

  /// Applies the conflict decisions a CLIENT sent with `sync_ack` to the
  /// conflicts the master's own merge produced for the client's snapshot.
  ///
  /// The wire decisions carry the client's perspective ('local' = the
  /// client's device, 'remote' = the master), while every [SyncConflict]
  /// here is the master's mirror image (local = the master's row, remote =
  /// the client's uploaded bundle) — so each decision is inverted:
  ///
  /// - Warstwa A: 'local' overwrites the master's song with the client's
  ///   bundle (the master's id is kept), 'remote' keeps the master's row,
  ///   'create_new' inserts the client's bundle as a separate song under
  ///   its own id (both songs coexist, layers B and C are skipped);
  /// - Warstwa B: 'add_new' inserts the client's chord set under the
  ///   master's song, 'replace' deletes the master's set matched by
  ///   `(targetKey, targetCapo)` when its identity differs from the incoming
  ///   one and writes the client's content in its place, merging the profile
  ///   assignments of both sets (falls back to 'add_new' when no master set
  ///   matches), 'skip' changes nothing;
  /// - Warstwa C: 'keep_local' writes the client's note over the master's,
  ///   'use_remote' keeps the master's note, 'merge_both' joins both texts
  ///   with a dashed separator;
  /// - afterwards the deferred notes of the other profiles carried by the
  ///   conflict merge automatically (newest `updatedAt` wins), except for
  ///   the 'create_new' text decision.
  ///
  /// All decisions of one round run in a single transaction.
  Future<void> applyClientResolutions(
    List<SyncConflict> conflicts,
    List<dynamic> resolutions, {
    String? protectedProfileId,
  }) async {
    final bySongId = <String, Map<String, dynamic>>{};
    for (final entry in resolutions) {
      if (entry is! Map) continue;
      final songId = entry['songId'] as String?;
      if (songId == null || songId.isEmpty) continue;
      bySongId[songId] = Map<String, dynamic>.from(entry);
    }
    if (bySongId.isEmpty) return;

    await _database.transaction(() async {
      for (final conflict in conflicts) {
        final resolution = bySongId[conflict.songId];
        if (resolution == null) continue;
        // The master's own song keeps its id; the client's bundle is only
        // written under it — 'create_new' splits the pair into two songs
        // instead (the master's version may move to a fresh UUID).
        final masterSongId = conflict.local.id;

        final textDecision = switch (resolution['text'] as String?) {
          'local' => _ClientTextOutcome.overwriteWithRemote,
          'remote' => _ClientTextOutcome.keepMaster,
          'create_new' => _ClientTextOutcome.splitIntoTwo,
          _ => null,
        };
        if (textDecision == null) continue;

        if (textDecision == _ClientTextOutcome.splitIntoTwo) {
          // The client's version becomes a separate song on the master too;
          // layers B and C are skipped for this pair. Symmetric with the
          // client's applyConflictDecisions: a UUID-matched pair duplicates
          // the master's own version under a fresh UUID first, so the
          // client's bundle can take over the matched row. A title-matched
          // pair already carries different UUIDs: the master's row keeps its
          // id untouched and only the client's bundle is added under
          // remote.id — duplicating here would leave a third copy in the
          // database.
          if (conflict.remote.id == conflict.local.id) {
            await _duplicateSongInTransaction(conflict.local);
          }
          await _writeSongBundle(conflict.remote);
          continue;
        }
        if (textDecision == _ClientTextOutcome.overwriteWithRemote) {
          await _writeSongBundle(
            SyncSongBundle(
              id: masterSongId,
              title: conflict.remote.title,
              lyrics: conflict.remote.lyrics,
              createdAt: conflict.remote.createdAt,
              updatedAt: conflict.remote.updatedAt,
              bpm: conflict.remote.bpm,
              timeSignature: conflict.remote.timeSignature,
              altTitles: conflict.remote.altTitles,
              chordSets: conflict.remote.chordSets,
              tags: conflict.remote.tags,
            ),
          );
        }

        // Warstwa B: one decision per differing client chord set.
        final wireSets = resolution['chordSets'];
        final wireSetsByIdentity = <String, Map<String, dynamic>>{};
        if (wireSets is List) {
          for (final entry in wireSets) {
            if (entry is! Map) continue;
            final key = entry['key'] as String?;
            final capo = entry['capo'];
            if (key == null || capo is! int) continue;
            wireSetsByIdentity['$key|$capo'] = Map<String, dynamic>.from(entry);
          }
        }
        for (final item in conflict.chordSetConflicts) {
          final wire = wireSetsByIdentity[_chordSetIdentity(item.remoteSet)];
          final decision = wire?['decision'] as String?;
          switch (decision) {
            case 'add_new':
              await _insertChordSet(
                songId: masterSongId,
                set: item.remoteSet,
                mode: InsertMode.insertOrIgnore,
              );
            case 'replace':
              final targetKey = wire?['targetKey'] as String?;
              final targetCapo = wire?['targetCapo'];
              final target = targetKey == null || targetCapo is! int
                  ? null
                  : item.localOptions.where(
                      (option) =>
                          option.key == targetKey && option.capo == targetCapo,
                    ).firstOrNull;
              if (target == null) {
                // No master set matches the client's target: add the set
                // instead of losing it.
                await _insertChordSet(
                  songId: masterSongId,
                  set: item.remoteSet,
                  mode: InsertMode.insertOrIgnore,
                );
                break;
              }
              // A master set already sitting at the incoming (key, capo) is
              // overwritten by the insert below: its assignments join the
              // merge so no profile loses visibility or default status.
              final overwritten = item.localOptions
                  .where(
                    (option) =>
                        option.key == item.remoteSet.key &&
                        option.capo == item.remoteSet.capo &&
                        !identical(option, target),
                  )
                  .toList();
              // The replaced set leaves the song when its identity differs
              // from the incoming one — delete it first so "replace" never
              // leaves two sets behind.
              if (target.key != item.remoteSet.key ||
                  target.capo != item.remoteSet.capo) {
                await (_database.delete(
                  _database.chordSets,
                )..where(
                  (row) =>
                      row.songId.equals(masterSongId) &
                      row.key.equals(target.key) &
                      row.capo.equals(target.capo),
                ))
                    .go();
              }
              await _insertChordSet(
                songId: masterSongId,
                set: SyncChordSet(
                  key: item.remoteSet.key,
                  capo: item.remoteSet.capo,
                  chords: item.remoteSet.chords,
                  isDefault: item.remoteSet.isDefault,
                  defaultProfileIds: {
                    ...target.defaultProfileIds,
                    for (final option in overwritten)
                      ...option.defaultProfileIds,
                    ...item.remoteSet.defaultProfileIds,
                  }.toList(),
                  visibleProfileIds: {
                    ...target.visibleProfileIds,
                    for (final option in overwritten)
                      ...option.visibleProfileIds,
                    ...item.remoteSet.visibleProfileIds,
                  }.toList(),
                ),
                mode: InsertMode.replace,
              );
            default:
              break; // 'skip' or a missing decision changes nothing
          }
        }

        // Warstwa C: the client's active profile note.
        final noteConflict = conflict.noteConflict;
        final wireNote = resolution['note'] as String?;
        if (noteConflict != null && protectedProfileId != null) {
          String? mergedNote;
          switch (wireNote) {
            case 'keep_local':
              // The client kept its own note: it wins over the master's.
              mergedNote = noteConflict.remoteNote;
            case 'use_remote':
              break; // the master's note is already the database state
            case 'merge_both':
              final masterNote = noteConflict.localNote.trim();
              final clientNote = noteConflict.remoteNote.trim();
              mergedNote = (masterNote.isEmpty || clientNote == masterNote)
                  ? (clientNote.isEmpty ? masterNote : clientNote)
                  : '$masterNote\n---\n$clientNote';
            default:
              break;
          }
          if (mergedNote != null && mergedNote.isNotEmpty) {
            await _database
                .into(_database.musicianNotes)
                .insert(
                  MusicianNotesCompanion(
                    songId: Value(masterSongId),
                    profileId: Value(protectedProfileId),
                    note: Value(mergedNote),
                    updatedAt: Value(DateTime.now()),
                  ),
                  mode: InsertMode.insertOrReplace,
                );
          }
        }

        // Deferred Warstwa C auto-merge for the other profiles.
        for (final remoteNote in conflict.remoteNotes) {
          if (remoteNote.profileId == protectedProfileId) continue;
          final localNote = await (_database.select(
            _database.musicianNotes,
          )
                ..where(
                  (row) =>
                      row.songId.equals(masterSongId) &
                      row.profileId.equals(remoteNote.profileId),
                ))
              .getSingleOrNull();
          if (localNote != null &&
              !remoteNote.updatedAt.isAfter(localNote.updatedAt)) {
            continue;
          }
          await _database
              .into(_database.musicianNotes)
              .insert(
                MusicianNotesCompanion(
                  songId: Value(masterSongId),
                  profileId: Value(remoteNote.profileId),
                  note: Value(remoteNote.note),
                  updatedAt: Value(remoteNote.updatedAt),
                ),
                mode: InsertMode.insertOrReplace,
              );
        }
      }
    });
  }

  // -- Live-session changes (applied without conflicts) -----------------------

  /// Applies one song edit made while the session was already active and
  /// synced (a `live_song_upsert`), inside a single transaction and without
  /// generating conflicts: the song and its children (`songs`, `alt_titles`,
  /// `chord_sets`, `song_tags`) are written exactly as the package carries
  /// them, then the carried musician notes merge (newest `updatedAt` wins
  /// per profile).
  ///
  /// [protectedProfileId] marks this device's active profile. When the
  /// package comes from another profile (`originProfileId !=
  /// protectedProfileId`), the receiving device keeps its own note of the
  /// protected profile: another musician editing the song must never wipe
  /// the local user's note with a stale copy from the package.
  Future<void> applyLiveSongUpsert(
    SyncSongBundle song, {
    List<SyncNoteBundle> notes = const [],
    String? originProfileId,
    String? protectedProfileId,
  }) async {
    await _database.transaction(() async {
      await _writeSongBundle(song);
      for (final note in notes) {
        final isOwnProtectedNote = note.profileId == protectedProfileId;
        final fromOtherProfile = originProfileId != protectedProfileId;
        if (isOwnProtectedNote && fromOtherProfile) continue;
        final localNote = await (_database.select(
          _database.musicianNotes,
        )
              ..where(
                (row) =>
                    row.songId.equals(song.id) &
                    row.profileId.equals(note.profileId),
              ))
            .getSingleOrNull();
        if (localNote != null && !note.updatedAt.isAfter(localNote.updatedAt)) {
          continue;
        }
        await _database
            .into(_database.musicianNotes)
            .insert(
              MusicianNotesCompanion(
                songId: Value(song.id),
                profileId: Value(note.profileId),
                note: Value(note.note),
                updatedAt: Value(note.updatedAt),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
    });
  }

  /// Applies song deletions made while the session was already active and
  /// synced (a `live_song_delete`): the songs are removed cascade-style in a
  /// single transaction — dependent rows first, then the songs, the same
  /// shape `SongRepositoryImpl.deleteSongsByIds` leaves behind — and their
  /// ids are pruned from the recently-opened list (SharedPreferences).
  Future<void> applyLiveSongDelete(List<String> songIds) async {
    if (songIds.isEmpty) return;
    await _database.transaction(() async {
      await (_database.delete(
        _database.musicianNotes,
      )..where((row) => row.songId.isIn(songIds))).go();
      await (_database.delete(
        _database.songTags,
      )..where((row) => row.songId.isIn(songIds))).go();
      await (_database.delete(
        _database.chordSets,
      )..where((row) => row.songId.isIn(songIds))).go();
      await (_database.delete(
        _database.altTitles,
      )..where((row) => row.songId.isIn(songIds))).go();
      await (_database.delete(
        _database.songs,
      )..where((row) => row.id.isIn(songIds))).go();
    });
    // Drop the deleted ids from the recently-opened list. The Drift
    // table-update stream bumps the songbook revision automatically, so
    // every songbook view refreshes.
    final prefs = await SharedPreferences.getInstance();
    final stored =
        prefs.getStringList(recentlyOpenedSongIdsKey) ?? const <String>[];
    final remaining = stored.where((id) => !songIds.contains(id)).toList();
    if (remaining.length != stored.length) {
      await prefs.setStringList(recentlyOpenedSongIdsKey, remaining);
    }
  }

  /// Builds the live-update package of one song for a `live_song_upsert`:
  /// the `SyncSongBundle` exactly as `buildSnapshot` would export it, plus
  /// every musician note stored for that song. Throws a [StateError] when
  /// the song does not exist.
  Future<({SyncSongBundle song, List<SyncNoteBundle> notes})>
      buildLiveSongPackage(String songId) async {
    final songRow = await (_database.select(
      _database.songs,
    )..where((row) => row.id.equals(songId))).getSingle();
    final altTitleRows = await (_database.select(
      _database.altTitles,
    )..where((row) => row.songId.equals(songId))).get();
    final chordSetRows = await (_database.select(
      _database.chordSets,
    )..where((row) => row.songId.equals(songId))).get();
    final tagRows = await (_database.select(
      _database.songTags,
    )..where((row) => row.songId.equals(songId))).get();
    final noteRows = await (_database.select(
      _database.musicianNotes,
    )..where((row) => row.songId.equals(songId))).get();

    return (
      song: SyncSongBundle(
        id: songRow.id,
        title: songRow.title,
        lyrics: songRow.lyrics,
        createdAt: songRow.createdAt,
        updatedAt: songRow.updatedAt,
        bpm: songRow.bpm,
        timeSignature: songRow.timeSignature ?? '4/4',
        altTitles: altTitleRows.map((row) => row.altTitle).toList(),
        chordSets: chordSetRows
            .map(
              (row) => SyncChordSet(
                key: row.key,
                capo: row.capo,
                chords: row.chords,
                isDefault: row.isDefault,
                defaultProfileIds: SyncSongBundle.decodeDefaultProfileIds(
                  row.defaultProfileIds,
                ),
                // A null visible_profile_ids marks a legacy row: ship its
                // default assignments as the visibility so no profile
                // association is lost.
                visibleProfileIds: row.visibleProfileIds == null
                    ? SyncSongBundle.decodeDefaultProfileIds(
                        row.defaultProfileIds,
                      )
                    : SyncSongBundle.decodeDefaultProfileIds(
                        row.visibleProfileIds,
                      ),
              ),
            )
            .toList(),
        tags: tagRows.map((row) => row.tag).toList(),
      ),
      notes: noteRows
          .map(
            (row) => SyncNoteBundle(
              songId: row.songId,
              profileId: row.profileId,
              note: row.note,
              updatedAt: row.updatedAt,
            ),
          )
          .toList(),
    );
  }

  /// Inserts one chord set row under [songId] with the given insert mode.
  Future<void> _insertChordSet({
    required String songId,
    required SyncChordSet set,
    required InsertMode mode,
  }) async {
    await _database
        .into(_database.chordSets)
        .insert(
          ChordSetsCompanion(
            songId: Value(songId),
            key: Value(set.key),
            capo: Value(set.capo),
            chords: Value(set.chords),
            isDefault: Value(set.isDefault),
            defaultProfileIds: Value(jsonEncode(set.defaultProfileIds)),
            visibleProfileIds: Value(jsonEncode(set.visibleProfileIds)),
          ),
          mode: mode,
        );
  }

  /// Writes [song] inside the caller's transaction under a new UUID.
  Future<String> _duplicateSongInTransaction(SyncSongBundle song) async {
    final newId = _uuid.v4();
    await _writeSongBundle(
      SyncSongBundle(
        id: newId,
        title: song.title,
        lyrics: song.lyrics,
        createdAt: song.createdAt,
        updatedAt: DateTime.now(),
        bpm: song.bpm,
        timeSignature: song.timeSignature,
        altTitles: song.altTitles,
        chordSets: song.chordSets,
        tags: song.tags,
      ),
    );
    return newId;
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

/// Outcome of the Warstwa A decision a client sent with `sync_ack`, seen from
/// the master's database.
enum _ClientTextOutcome {
  /// The client kept its own version: overwrite the master's song content.
  overwriteWithRemote,

  /// The client accepted the master's version: keep the master's row.
  keepMaster,

  /// "Utwórz nowy": the client's version becomes a separate song, both
  /// coexist and layers B/C are skipped.
  splitIntoTwo,
}