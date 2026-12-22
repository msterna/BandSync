import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';

/// Unit tests of the new cross-device song matching and the three-layer
/// (Warstwa A: tekst, B: zestawy akordów, C: notatki) conflict handling of
/// `DatabaseSyncService`.
///
/// Everything runs against a real in-memory Drift database in plain
/// `test(...)` calls — the merge/decision logic needs no widget tree.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late DatabaseSyncService service;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    service = DatabaseSyncService(db);
    addTearDown(() async => db.close());
  });

  // -- Fixtures ---------------------------------------------------------------

  SyncSongBundle bundle(
    String id, {
    String title = 'Utwór',
    String lyrics = 'tekst',
    List<String> altTitles = const [],
    List<SyncChordSet> chordSets = const [],
    DateTime? updatedAt,
  }) => SyncSongBundle(
    id: id,
    title: title,
    lyrics: lyrics,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: updatedAt ?? DateTime(2026, 1, 1),
    altTitles: altTitles,
    chordSets: chordSets,
  );

  SyncChordSet chordSet(
    String key, {
    int capo = 0,
    String chords = 'C|F|G',
    List<String> defaultProfileIds = const [],
    List<String> visibleProfileIds = const [],
  }) => SyncChordSet(
    key: key,
    capo: capo,
    chords: chords,
    isDefault: true,
    defaultProfileIds: defaultProfileIds,
    visibleProfileIds: visibleProfileIds,
  );

  SyncNoteBundle note(
    String songId,
    String profileId,
    String text, {
    DateTime? updatedAt,
  }) => SyncNoteBundle(
    songId: songId,
    profileId: profileId,
    note: text,
    updatedAt: updatedAt ?? DateTime(2026, 2, 1),
  );

  Future<void> seedSong(
    String id, {
    String title = 'Utwór',
    String lyrics = 'tekst',
    List<String> altTitles = const [],
    List<SyncChordSet> chordSets = const [],
    DateTime? updatedAt,
  }) async {
    await db
        .into(db.songs)
        .insert(
          SongsCompanion(
            id: Value(id),
            title: Value(title),
            lyrics: Value(lyrics),
            createdAt: Value(DateTime(2026, 1, 1)),
            updatedAt: Value(updatedAt ?? DateTime(2026, 1, 1)),
          ),
        );
    for (final alt in altTitles) {
      await db
          .into(db.altTitles)
          .insert(AltTitlesCompanion(songId: Value(id), altTitle: Value(alt)));
    }
    for (final set in chordSets) {
      await db
          .into(db.chordSets)
          .insert(
            ChordSetsCompanion(
              songId: Value(id),
              key: Value(set.key),
              capo: Value(set.capo),
              chords: Value(set.chords),
              isDefault: Value(set.isDefault),
              defaultProfileIds: Value(jsonEncode(set.defaultProfileIds)),
              visibleProfileIds: Value(jsonEncode(set.visibleProfileIds)),
            ),
          );
    }
  }

  Future<void> seedNote(
    String songId,
    String profileId,
    String text, {
    DateTime? updatedAt,
  }) async {
    await db
        .into(db.musicianNotes)
        .insert(
          MusicianNotesCompanion(
            songId: Value(songId),
            profileId: Value(profileId),
            note: Value(text),
            updatedAt: Value(updatedAt ?? DateTime(2026, 2, 1)),
          ),
        );
  }

  Future<List<ChordSet>> chordRows(String songId) =>
      (db.select(db.chordSets)..where((row) => row.songId.equals(songId))).get();

  Future<List<String>> notesOf(String songId, String profileId) async {
    final rows = await (db.select(db.musicianNotes)
          ..where(
            (row) =>
                row.songId.equals(songId) & row.profileId.equals(profileId),
          ))
        .get();
    return rows.map((row) => row.note).toList();
  }

  Future<int> songCount() async => (await db.select(db.songs).get()).length;

  Future<String?> lyricsOf(String songId) async {
    final rows =
        await (db.select(db.songs)..where((row) => row.id.equals(songId))).get();
    return rows.isEmpty ? null : rows.single.lyrics;
  }

  /// Konflikt Warstwy A z ustalanymi Warstwami B/C (tak jakby go zbudowało
  /// `_collectChordSetConflicts` / `_collectNoteConflict` merge'u).
  SyncConflict conflictOf({
    required String localSongId,
    required String remoteSongId,
    required String localLyrics,
    required String remoteLyrics,
    List<SyncChordSet> localChordSets = const [],
    List<SyncChordSet> remoteChordSets = const [],
    SyncNoteConflict? noteConflict,
    List<SyncNoteBundle> remoteNotes = const [],
  }) => SyncConflict(
    songId: remoteSongId,
    title: 'Wino',
    local: bundle(
      localSongId,
      title: 'Wino',
      lyrics: localLyrics,
      chordSets: localChordSets,
    ),
    remote: bundle(
      remoteSongId,
      title: 'Wino',
      lyrics: remoteLyrics,
      chordSets: remoteChordSets,
    ),
    chordSetConflicts: [
      for (final remoteSet in remoteChordSets)
        SyncChordSetConflict(
          remoteSet: remoteSet,
          localOptions: List.of(localChordSets),
        ),
    ],
    noteConflict: noteConflict,
    remoteNotes: remoteNotes,
  );

  // -- matchSyncSongs: 3-priority matching ------------------------------------

  group('matchSyncSongs (UUID -> zbiór tytułów -> nowy utwór)', () {
    test('dopasowuje po exact UUID (priorytet 1)', () {
      final matches = matchSyncSongs(
        [bundle('song-1', title: 'A')],
        [bundle('song-1', title: 'B')],
      );
      expect(matches.single.kind, SyncSongMatchKind.uuid);
      expect(matches.single.local?.id, 'song-1');
    });

    test('główny tytuł „Wino” na urządzeniu A vs tytuł główny „Niech mnie '
        'ucałuje” z tytułem alternatywnym „Wino” na urządzeniu B — ten sam '
        'utwór (priorytet 2)', () {
      final matches = matchSyncSongs(
        [
          bundle(
            'uuid-a',
            title: 'Niech mnie ucałuje',
            altTitles: ['Wino'],
          ),
        ],
        [bundle('uuid-b', title: 'Wino')],
      );

      expect(matches.single.kind, SyncSongMatchKind.title);
      expect(matches.single.local?.id, 'uuid-a');
      expect(matches.single.remote.id, 'uuid-b');
    });

    test('normalizuje zbiór tytułów (trim + lowercase) przy dopasowaniu', () {
      final matches = matchSyncSongs(
        [bundle('uuid-a', title: '  Boże, coś Polskę  ')],
        [bundle('uuid-b', title: 'boże, coś polskę')],
      );
      expect(matches.single.kind, SyncSongMatchKind.title);
    });

    test('utwór bez dopasowania to nowy utwór (priorytet 3)', () {
      final matches = matchSyncSongs(
        [bundle('uuid-a', title: 'A')],
        [bundle('uuid-b', title: 'B')],
      );
      expect(matches.single.kind, SyncSongMatchKind.newRemote);
      expect(matches.single.local, isNull);
    });

    test('dopasowanie jest 1:1 — dwa utwory zdalne o wspólnym tytule nie '
        'łapią tego samego wiersza lokalnego', () {
      final matches = matchSyncSongs(
        [bundle('uuid-a', title: 'Wino')],
        [
          bundle('uuid-b', title: 'Wino'),
          bundle('uuid-c', title: 'Wino'),
        ],
      );
      expect(matches[0].kind, SyncSongMatchKind.title);
      expect(matches[1].kind, SyncSongMatchKind.newRemote);
    });
  });

  // -- Dopasowanie utworów po zbiorze tytułów (merge) --------------------------

  group('dopasowanie utworów po zbiorze tytułów (mergeRemoteSnapshot)', () {
    test('różne UUID, tytuł główny „Wino” vs alternatywny „Wino” — ten sam '
        'utwór, bez automatycznego duplikatu', () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'ten sam tekst',
        chordSets: [chordSet('C', chords: 'C|F|G')],
      );
      await seedNote(
        'song-a',
        'other-profile',
        'stara notatka innego',
        updatedAt: DateTime(2026, 1, 1),
      );

      final result = await service.mergeRemoteSnapshot(
        SyncSnapshot(
          sentAt: DateTime(2026, 3, 1),
          songs: [
            bundle(
              'song-b',
              title: 'Niech mnie ucałuje',
              lyrics: 'ten sam tekst',
              altTitles: ['Wino'],
              chordSets: [chordSet('C', chords: 'C|F|G')],
            ),
          ],
          notes: [
            note('song-b', 'other-profile', 'nowa notatka innego',
                updatedAt: DateTime(2026, 2, 1)),
          ],
        ),
      );

      expect(result.songsAdded, 0, reason: 'żaden nowy utwór nie powstał');
      expect(await songCount(), 1, reason: 'utwór nie zduplikował się');

      // Urządzenie B dopisało tytuł alternatywny „Wino”, którego urządzenie A
      // nie ma — Sygnatura metadanych Warstwy A się różni, więc para mimo
      // dopasowania po zbiorze tytułów rodzi konflikt Warstwy A (użytkownik
      // decyduje na ekranie konfliktów), a nie cichy merge.
      expect(result.conflicts, hasLength(1));
      final conflict = result.conflicts.single;
      expect(conflict.songId, 'song-b');
      expect(conflict.local.id, 'song-a');
      expect(conflict.remote.id, 'song-b');

      // Bez decyzji użytkownika nic nie zostało zapisane — stary tekst
      // i stara notatka innego profilu są nietknięte.
      expect(await lyricsOf('song-a'), 'ten sam tekst');
      expect(
        await notesOf('song-a', 'other-profile'),
        ['stara notatka innego'],
      );
      // Notatka innego profilu jest odłożona na konflikcie (remoteNotes),
      // nie osieroca pod zdalnym UUID.
      expect(
        conflict.remoteNotes.map((entry) => entry.note),
        contains('nowa notatka innego'),
      );
      final orphans =
          await (db.select(db.musicianNotes)
                ..where((row) => row.songId.equals('song-b')))
              .get();
      expect(orphans, isEmpty, reason: 'notatki nie osierocą pod zdalnym UUID');
    });

    test('usunięcie jednej linijki tekstu przy zgodnym tytule wywołuje '
        'konflikt Warstwy A zamiast tworzyć nowy utwór', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'linia A\nlinia B');

      final result = await service.mergeRemoteSnapshot(
        SyncSnapshot(
          sentAt: DateTime(2026, 3, 1),
          songs: [
            bundle(
              'song-b',
              title: 'Wino',
              lyrics: 'linia A',
              updatedAt: DateTime(2026, 2, 1),
            ),
          ],
        ),
      );

      expect(await songCount(), 1, reason: 'żaden duplikat nie powstał');
      expect(result.songsAdded, 0);
      expect(result.conflicts, hasLength(1));
      final conflict = result.conflicts.single;
      expect(conflict.songId, 'song-b');
      expect(conflict.local.id, 'song-a');
      expect(conflict.remote.id, 'song-b');
      expect(conflict.local.lyrics, 'linia A\nlinia B');
      expect(conflict.remote.lyrics, 'linia A');
      // Bez decyzji użytkownika nic nie zostało zapisane.
      expect(await lyricsOf('song-a'), 'linia A\nlinia B');
    });
  });

  // -- Warstwa A: decyzje ------------------------------------------------------

  group('Warstwa A (tekst + metadane) — decyzje', () {
    test('„Wersja A (lokalna)” zachowuje lokalną wersję', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'wersja lokalna');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'wersja lokalna',
        remoteLyrics: 'wersja zdalna',
      );

      conflict.textDecision = SyncTextDecision.local;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      expect(await lyricsOf('song-a'), 'wersja lokalna');
      expect(await songCount(), 1);
    });

    test('„Wersja B (zdalna / Master)” nadpisuje utwór wersją zdalną',
        () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'wersja lokalna');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'wersja lokalna',
        remoteLyrics: 'wersja zdalna',
      );

      conflict.textDecision = SyncTextDecision.remote;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      expect(await lyricsOf('song-a'), 'wersja zdalna');
      expect(await songCount(), 1);
    });

    test('„Utwórz nowy” tworzy osobny UUID i pomija Warstwy B i C', () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'wersja lokalna',
        chordSets: [chordSet('C', chords: 'C|F|G')],
      );
      await seedNote('song-a', 'profile-active', 'moja notatka');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'wersja lokalna',
        remoteLyrics: 'wersja zdalna',
        localChordSets: [chordSet('C', chords: 'C|F|G')],
        remoteChordSets: [chordSet('G', chords: 'G|D|Em')],
        noteConflict: SyncNoteConflict(
          localNote: 'moja notatka',
          remoteNote: 'notatka z urządzenia B',
        ),
      );

      conflict.textDecision = SyncTextDecision.createNew;
      // Decyzje Warstw B i C ustawione „na wszelki wypadek” — jeśli createNew
      // ich nie pominie, zostaną zastosowane i asercje poniżej się wywalą.
      conflict.chordSetConflicts.single.decision = SyncChordSetDecision.addNew;
      conflict.noteConflict?.decision = SyncNoteDecision.useRemote;
      await service.applyConflictDecisions(
        conflict,
        protectedProfileId: 'profile-active',
      );

      // Dwa utwory współistnieją: zdalna wersja przejęła dopasowany id,
      // lokalny zapisał się pod nowym UUID.
      expect(await songCount(), 2);
      final ids =
          (await db.select(db.songs).get()).map((row) => row.id).toSet();
      expect(ids, hasLength(2));
      expect(ids, contains('song-a'));
      final newId = ids.firstWhere((id) => id != 'song-a');
      expect(await lyricsOf('song-a'), 'wersja zdalna');
      expect(await lyricsOf(newId), 'wersja lokalna');

      // Warstwa B: utwór dopasowany przejął zestaw ze swojego (zdalnego)
      // pakietu, a lokalny duplikat zachował własny zestaw — decyzja B
      // (addNew) nie została zastosowana jako rozdzielanie konfliktu.
      expect((await chordRows('song-a')).map((row) => row.key), ['G']);
      expect((await chordRows(newId)).map((row) => row.key), ['C']);

      // Warstwa C pominięta: notatka aktywnego profilu nietknięta, mimo
      // ustawionej decyzji „useRemote”.
      expect(await notesOf('song-a', 'profile-active'), ['moja notatka']);
    });

    test('„Utwórz nowy” przy dopasowaniu po tym samym UUID — dokładnie 2 '
        'utwory: lokalny wersja przenosi się pod nowy UUID, zdalna przejmuje '
        'pierwotne id', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'wersja lokalna');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'wersja lokalna',
        remoteLyrics: 'wersja zdalna',
      );

      conflict.textDecision = SyncTextDecision.createNew;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      expect(await songCount(), 2, reason: 'dokładnie 2 utwory, nie potrójny '
          'wpis');
      final ids =
          (await db.select(db.songs).get()).map((row) => row.id).toSet();
      expect(ids, contains('song-a'));
      final newId = ids.firstWhere((id) => id != 'song-a');
      expect(await lyricsOf('song-a'), 'wersja zdalna');
      expect(await lyricsOf(newId), 'wersja lokalna');
    });

    test('„Utwórz nowy” przy dopasowaniu po tytule (różne UUID) — lokalny '
        'utwór NIE duplikuje się, dokładnie 2 utwory', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'wersja lokalna');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-b',
        localLyrics: 'wersja lokalna',
        remoteLyrics: 'wersja zdalna',
      );

      conflict.textDecision = SyncTextDecision.createNew;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      // Utwór lokalny zachowuje własne id (song-a), a wersja zdalna zapisuje
      // się pod song-b — duplikat utworu lokalnego dałby trzeci wpis w bazie.
      expect(await songCount(), 2, reason: 'dokładnie 2 utwory, nie potrójny '
          'wpis');
      final ids =
          (await db.select(db.songs).get()).map((row) => row.id).toSet();
      expect(ids, containsAll({'song-a', 'song-b'}));
      expect(await lyricsOf('song-a'), 'wersja lokalna');
      expect(await lyricsOf('song-b'), 'wersja zdalna');
    });
  });

  // -- Warstwa B: zestawy akordów ----------------------------------------------

  group('Warstwa B (zestawy akordów)', () {
    test('identyczne zestawy scalają się automatycznie Sumą '
        'visibleProfileIds i defaultProfileIds', () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'tekst',
        chordSets: [
          chordSet(
            'C',
            chords: 'C|F|G',
            defaultProfileIds: ['p1'],
            visibleProfileIds: ['p1'],
          ),
        ],
      );

      final result = await service.mergeRemoteSnapshot(
        SyncSnapshot(
          sentAt: DateTime(2026, 3, 1),
          songs: [
            bundle(
              'song-b',
              title: 'Wino',
              lyrics: 'tekst',
              chordSets: [
                chordSet(
                  'C',
                  chords: 'C|F|G',
                  defaultProfileIds: ['p2'],
                  visibleProfileIds: ['p2', 'p3'],
                ),
              ],
              updatedAt: DateTime(2026, 1, 2),
            ),
          ],
        ),
      );

      expect(result.conflicts, isEmpty, reason: 'Warstwa A zgodna — brak konfliktu');
      final rows = await chordRows('song-a');
      expect(rows, hasLength(1));
      expect(
        SyncSongBundle.decodeDefaultProfileIds(rows.single.defaultProfileIds),
        containsAll(['p1', 'p2']),
      );
      expect(
        SyncSongBundle.decodeDefaultProfileIds(rows.single.visibleProfileIds),
        containsAll(['p1', 'p2', 'p3']),
      );
    });

    test('„Dodaj jako nowy zestaw” dokłada zdalny zestaw obok lokalnego',
        () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'tekst',
        chordSets: [chordSet('C', chords: 'C|F|G')],
      );
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        localChordSets: [chordSet('C', chords: 'C|F|G')],
        remoteChordSets: [chordSet('G', chords: 'G|D|Em')],
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.chordSetConflicts.single.decision =
          SyncChordSetDecision.addNew;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      final rows = await chordRows('song-a');
      expect(rows, hasLength(2));
      expect(rows.map((row) => row.key), containsAll(['C', 'G']));
    });

    test('„Zamień z istniejącym” przy zmianie key/capo usuwa stary zestaw '
        'i zachowuje jego przypisania na nowym', () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'tekst',
        chordSets: [
          chordSet(
            'C',
            chords: 'C|F|G',
            defaultProfileIds: ['p1'],
            visibleProfileIds: ['p1', 'p2'],
          ),
        ],
      );
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        localChordSets: [
          chordSet(
            'C',
            chords: 'C|F|G',
            defaultProfileIds: ['p1'],
            visibleProfileIds: ['p1', 'p2'],
          ),
        ],
        remoteChordSets: [
          chordSet(
            'G',
            capo: 2,
            chords: 'G|D|Em',
            defaultProfileIds: ['p3'],
            visibleProfileIds: ['p3'],
          ),
        ],
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.chordSetConflicts.single
        ..decision = SyncChordSetDecision.replace
        ..target = 0;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      // Stary zestaw (C, capo 0) zniknął; nowy (G, capo 2) przejął jego
      // przypisania plus własne.
      final rows = await chordRows('song-a');
      expect(rows, hasLength(1));
      expect(rows.single.key, 'G');
      expect(rows.single.capo, 2);
      expect(
        SyncSongBundle.decodeDefaultProfileIds(rows.single.defaultProfileIds),
        containsAll(['p1', 'p3']),
      );
      expect(
        SyncSongBundle.decodeDefaultProfileIds(rows.single.visibleProfileIds),
        containsAll(['p1', 'p2', 'p3']),
      );
    });

    test('„Pomiń” nie zmienia lokalnego zestawu', () async {
      await seedSong(
        'song-a',
        title: 'Wino',
        lyrics: 'tekst',
        chordSets: [chordSet('C', chords: 'C|F|G')],
      );
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        localChordSets: [chordSet('C', chords: 'C|F|G')],
        remoteChordSets: [chordSet('G', chords: 'G|D|Em')],
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.chordSetConflicts.single.decision = SyncChordSetDecision.skip;
      await service.applyConflictDecisions(conflict, protectedProfileId: null);

      final rows = await chordRows('song-a');
      expect(rows, hasLength(1));
      expect(rows.single.key, 'C');
      expect(rows.single.chords, 'C|F|G');
    });
  });

  // -- Warstwa C: notatki --------------------------------------------------------

  group('Warstwa C (notatki)', () {
    test('notatki innych profili synchronizują się automatycznie '
        '(Master -> Klient) bez konfliktu', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'tekst');
      await seedNote(
        'song-a',
        'other-profile',
        'stara notatka innego',
        updatedAt: DateTime(2026, 1, 1),
      );

      final result = await service.mergeRemoteSnapshot(
        SyncSnapshot(
          sentAt: DateTime(2026, 3, 1),
          songs: [bundle('song-b', title: 'Wino', lyrics: 'tekst')],
          notes: [
            note(
              'song-b',
              'other-profile',
              'nowsza notatka Mastera',
              updatedAt: DateTime(2026, 2, 1),
            ),
          ],
        ),
        protectedProfileId: 'active-profile',
      );

      expect(result.conflicts, isEmpty);
      // Notatka trafiła pod lokalny id utworu (remap po dopasowaniu tytułu),
      // nowszy updatedAt wygrywa.
      expect(
        await notesOf('song-a', 'other-profile'),
        ['nowsza notatka Mastera'],
      );
    });

    test('własna notatka aktywnego profilu rodzi konflikt; „Zachowaj z '
        'urządzenia A” zostawia tekst lokalny', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'tekst');
      await seedNote('song-a', 'active-profile', 'notatka A');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        noteConflict: SyncNoteConflict(
          localNote: 'notatka A',
          remoteNote: 'notatka B',
        ),
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.noteConflict?.decision = SyncNoteDecision.keepLocal;
      await service.applyConflictDecisions(
        conflict,
        protectedProfileId: 'active-profile',
      );

      expect(await notesOf('song-a', 'active-profile'), ['notatka A']);
    });

    test('„Użyj z urządzenia B” nadpisuje notatkę tekstem zdalnym', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'tekst');
      await seedNote('song-a', 'active-profile', 'notatka A');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        noteConflict: SyncNoteConflict(
          localNote: 'notatka A',
          remoteNote: 'notatka B',
        ),
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.noteConflict?.decision = SyncNoteDecision.useRemote;
      await service.applyConflictDecisions(
        conflict,
        protectedProfileId: 'active-profile',
      );

      expect(await notesOf('song-a', 'active-profile'), ['notatka B']);
    });

    test('„Połącz” scala oba teksty separatorem \\n---\\n', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'tekst');
      await seedNote('song-a', 'active-profile', 'notatka A');
      final conflict = conflictOf(
        localSongId: 'song-a',
        remoteSongId: 'song-a',
        localLyrics: 'tekst stary',
        remoteLyrics: 'tekst nowy',
        noteConflict: SyncNoteConflict(
          localNote: 'notatka A',
          remoteNote: 'notatka B',
        ),
      );

      conflict.textDecision = SyncTextDecision.local;
      conflict.noteConflict?.decision = SyncNoteDecision.mergeBoth;
      await service.applyConflictDecisions(
        conflict,
        protectedProfileId: 'active-profile',
      );

      expect(
        await notesOf('song-a', 'active-profile'),
        ['notatka A\n---\nnotatka B'],
      );
    });

    test('konflikt Warstwy A z notatką innego profilu nie tworzy Warstwy C '
        '— tylko własny profil aktywnego', () async {
      await seedSong('song-a', title: 'Wino', lyrics: 'tekst');

      final result = await service.mergeRemoteSnapshot(
        SyncSnapshot(
          sentAt: DateTime(2026, 3, 1),
          songs: [
            bundle(
              'song-b',
              title: 'Wino',
              lyrics: 'inne zdanie',
              updatedAt: DateTime(2026, 2, 1),
            ),
          ],
          notes: [note('song-b', 'other-profile', 'cokolwiek')],
        ),
        protectedProfileId: 'active-profile',
      );

      expect(result.conflicts, hasLength(1));
      expect(result.conflicts.single.noteConflict, isNull);
    });
  });

  // -- applyClientResolutions (perspektywa Mastera, wire format) ----------------

  group('applyClientResolutions (Master stosuje decyzje klienta)', () {
    test('„local” klienta nadpisuje utwór Mastera jego wersją', () async {
      await seedSong('master-song', title: 'Wino', lyrics: 'wersja mastera');
      final conflict = conflictOf(
        localSongId: 'master-song',
        remoteSongId: 'client-song',
        localLyrics: 'wersja mastera',
        remoteLyrics: 'wersja klienta',
      );

      await service.applyClientResolutions(
        [conflict],
        [
          {
            'songId': 'client-song',
            'text': 'local',
          },
        ],
      );

      expect(await lyricsOf('master-song'), 'wersja klienta');
      expect(await songCount(), 1, reason: 'id Mastera zachowane, bez duplikatu');
    });

    test('„create_new” klienta tworzy osobny utwór na Masterze', () async {
      await seedSong('master-song', title: 'Wino', lyrics: 'wersja mastera');
      final conflict = conflictOf(
        localSongId: 'master-song',
        remoteSongId: 'client-song',
        localLyrics: 'wersja mastera',
        remoteLyrics: 'wersja klienta',
      );

      await service.applyClientResolutions(
        [conflict],
        [
          {
            'songId': 'client-song',
            'text': 'create_new',
          },
        ],
      );

      expect(await songCount(), 2);
      expect(await lyricsOf('master-song'), 'wersja mastera');
    });

    test('„create_new” klienta przy dopasowaniu po tym samym UUID zachowuje '
        'wersję Mastera pod nowym UUID (symetria z klientem, dokładnie 2 '
        'utwory)', () async {
      await seedSong('shared-song', title: 'Wino', lyrics: 'wersja mastera');
      final conflict = conflictOf(
        localSongId: 'shared-song',
        remoteSongId: 'shared-song',
        localLyrics: 'wersja mastera',
        remoteLyrics: 'wersja klienta',
      );

      await service.applyClientResolutions(
        [conflict],
        [
          {
            'songId': 'shared-song',
            'text': 'create_new',
          },
        ],
      );

      expect(await songCount(), 2, reason: 'dokładnie 2 utwory, nie potrójny '
          'wpis');
      expect(await lyricsOf('shared-song'), 'wersja klienta');
      final ids =
          (await db.select(db.songs).get()).map((row) => row.id).toSet();
      final newId = ids.firstWhere((id) => id != 'shared-song');
      expect(await lyricsOf(newId), 'wersja mastera');
    });

    test('„keep_local” notatki klienta wygrywa z notatką Mastera', () async {
      await seedSong('master-song', title: 'Wino', lyrics: 'tekst');
      await seedNote('master-song', 'active-profile', 'notatka mastera');
      final conflict = conflictOf(
        localSongId: 'master-song',
        remoteSongId: 'client-song',
        localLyrics: 'tekst mastera',
        remoteLyrics: 'tekst klienta',
        noteConflict: SyncNoteConflict(
          localNote: 'notatka mastera',
          remoteNote: 'notatka klienta',
        ),
      );

      await service.applyClientResolutions(
        [conflict],
        [
          {
            'songId': 'client-song',
            'text': 'remote',
            'note': 'keep_local',
          },
        ],
        protectedProfileId: 'active-profile',
      );

      expect(
        await notesOf('master-song', 'active-profile'),
        ['notatka klienta'],
      );
    });
  });
}