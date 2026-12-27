import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/data/network_message.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

/// Tests of the automatic live propagation of song edits and deletions made
/// during an active BandSync session (`live_song_upsert` / `live_song_delete`):
///
/// * unit — `DatabaseSyncService.applyLiveSongUpsert` /
///   `applyLiveSongDelete` / `buildLiveSongPackage` against a real in-memory
///   Drift database (own-note protection, cascade delete, recently-opened
///   pruning, package shape);
/// * integration — a real WebSocket session (master + two clients with real
///   `ClientConnectionNotifier`s): an edit on Client 1 lands on the master
///   and on Client 2 without a conflict round (no `SyncConflictDiffScreen`),
///   keeping Client 2's own note; a master-side broadcast reaches a client;
///   a deletion cascades everywhere; the legacy `sync_request` conflict
///   detection on first connection still works;
/// * wire level — the raw protocol: master write + relay stamped with
///   `originClientId` (no echo), unauthorized senders ignored, team-notes
///   refresh/drop, master-originated broadcast;
/// * publisher — `LiveSongPublisher` channel resolution with fakes (master
///   wins over client; a client publishes only after its initial sync).
///
/// The network tests run in plain `test(...)` with a [ProviderContainer]:
/// the IOWebSocketChannel needs a real dart:io event loop, which the
/// FakeAsync clock of `testWidgets` would block.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sessionPassword = 'abc123';

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  // -- Helpers ----------------------------------------------------------------

  Future<void> until(
    bool Function() probe, {
    String Function()? diagnostic,
  }) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (true) {
      if (probe()) return;
      if (DateTime.now().isAfter(deadline)) {
        fail(
          'condition not met within 20s'
          '${diagnostic == null ? '' : ' (${diagnostic()})'}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> untilAsync(
    Future<bool> Function() probe, {
    String Function()? diagnostic,
  }) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (true) {
      if (await probe()) return;
      if (DateTime.now().isAfter(deadline)) {
        fail(
          'condition not met within 20s'
          '${diagnostic == null ? '' : ' (${diagnostic()})'}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<MusicianProfileEntity> createProfile(
    AppDatabase db,
    String role,
    String name,
  ) {
    return MusicianProfileRepositoryImpl(database: db).createProfile(
      MusicianProfileEntity.newProfile(role: role, name: name),
    );
  }

  /// Inserts a profile under a fixed [profileId] — used to give the master
  /// and Client 2 *the same* profile identity, so the post-auth profile
  /// matcher (which requires a different id) never fires.
  Future<MusicianProfileEntity> insertProfileWithId(
    AppDatabase db, {
    required String profileId,
    required String role,
    required String name,
  }) async {
    final createdAt = DateTime(2026, 1, 1);
    await db
        .into(db.musicianProfiles)
        .insert(
          MusicianProfilesCompanion(
            profileId: Value(profileId),
            role: Value(role),
            name: Value(name),
            createdAt: Value(createdAt),
          ),
        );
    return MusicianProfileEntity(
      profileId: profileId,
      role: role,
      name: name,
      createdAt: createdAt,
    );
  }

  Future<void> insertSong(
    AppDatabase db,
    String id,
    String title,
    String lyrics, {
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
  }

  Future<void> insertNote(
    AppDatabase db,
    String songId,
    String profileId,
    String note,
    DateTime updatedAt,
  ) async {
    await db
        .into(db.musicianNotes)
        .insert(
          MusicianNotesCompanion(
            songId: Value(songId),
            profileId: Value(profileId),
            note: Value(note),
            updatedAt: Value(updatedAt),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> insertAltTitle(AppDatabase db, String songId, String altTitle) {
    return db
        .into(db.altTitles)
        .insert(AltTitlesCompanion(songId: Value(songId), altTitle: Value(altTitle)));
  }

  Future<void> insertTag(AppDatabase db, String songId, String tag) {
    return db
        .into(db.songTags)
        .insert(SongTagsCompanion(songId: Value(songId), tag: Value(tag)));
  }

  Future<void> insertChordSet(
    AppDatabase db,
    String songId, {
    required String key,
    int capo = 0,
    required String chords,
    bool isDefault = true,
    List<String> defaultProfileIds = const [],
    List<String>? visibleProfileIds,
  }) {
    return db
        .into(db.chordSets)
        .insert(
          ChordSetsCompanion(
            songId: Value(songId),
            key: Value(key),
            capo: Value(capo),
            chords: Value(chords),
            isDefault: Value(isDefault),
            defaultProfileIds: Value(jsonEncode(defaultProfileIds)),
            visibleProfileIds: visibleProfileIds == null
                ? const Value.absent()
                : Value(jsonEncode(visibleProfileIds)),
          ),
        );
  }

  Future<Song?> songRow(AppDatabase db, String id) {
    return (db.select(db.songs)..where((s) => s.id.equals(id)))
        .getSingleOrNull();
  }

  Future<MusicianNote?> noteRow(
    AppDatabase db,
    String songId,
    String profileId,
  ) {
    return (db.select(
      db.musicianNotes,
    )..where((n) => n.songId.equals(songId) & n.profileId.equals(profileId)))
        .getSingleOrNull();
  }

  List<String> decodeIds(String? json) => json == null
      ? const []
      : (jsonDecode(json) as List).map((e) => e.toString()).toList();

  /// A master bound to an ephemeral port with the real sync and live appliers
  /// wired in (same shape `MasterServerNotifier.build` sets up on a device).
  Future<({MasterServerService server, int port, AppDatabase db})>
  startMasterWithLiveAppliers({
    required AppDatabase db,
    String? protectedProfileId,
  }) async {
    final server = MasterServerService();
    server.configureSync(
      builder: () => DatabaseSyncService(db).buildSnapshot(),
      merger: (snapshot, {protectedProfileId}) => DatabaseSyncService(
        db,
      ).mergeRemoteSnapshot(snapshot, protectedProfileId: protectedProfileId),
      resolutionApplier: (conflicts, resolutions, protectedProfileId) =>
          DatabaseSyncService(
            db,
          ).applyClientResolutions(conflicts, resolutions, protectedProfileId: protectedProfileId),
      liveUpsertApplier: ({required song, required notes, originProfileId}) =>
          DatabaseSyncService(db).applyLiveSongUpsert(
            song,
            notes: notes,
            originProfileId: originProfileId,
            protectedProfileId: protectedProfileId,
          ),
      liveDeleteApplier: (songIds) =>
          DatabaseSyncService(db).applyLiveSongDelete(songIds),
    );
    final port = await server.start(password: sessionPassword, port: 0);
    addTearDown(() async {
      await server.stop();
      await db.close();
    });
    return (server: server, port: port, db: db);
  }

  /// Connects a real `ClientConnectionNotifier` with its own [ProviderContainer]
  /// and waits until the connection is up and the initial sync completed.
  ///
  /// Each client owns the (shared, mocked) preferences at its build moment:
  /// `setMockInitialValues` replaces the store *and* resets the cached
  /// `getInstance()` completer, so this client never sees the token a
  /// previous client stored for the same host (token isolation). The active
  /// profile is additionally pinned per container with [overrideWithValue]:
  /// the sync round bumps the profile revision, and a lazily re-evaluated
  /// provider would otherwise re-read the *current* (already reset-for-the-
  /// next-client) store and resolve the wrong profile.
  Future<({ClientConnectionNotifier notifier, ProviderContainer container})>
  connectClient({
    required AppDatabase db,
    required MusicianProfileEntity profile,
    required int port,
    String label = 'client',
  }) async {
    SharedPreferences.setMockInitialValues({
      'active_profile_id': profile.profileId,
    });
    final notifier = ClientConnectionNotifier();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeMusicianProfileProvider.overrideWithValue(
          AsyncValue.data(profile),
        ),
        clientConnectionProvider.overrideWith(() => notifier),
      ],
    );
    addTearDown(() async {
      await notifier.disconnect();
      container.dispose();
      await db.close();
    });
    container.read(clientConnectionProvider);
    await container.read(activeMusicianProfileProvider.future);
    await notifier.connectToServer(host: '127.0.0.1', port: port);
    await until(
      () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
      diagnostic: () => '$label state=${notifier.state.value?.state}',
    );
    await notifier.submitPassword(sessionPassword);
    await until(
      () {
        final status = notifier.state.value;
        return status != null &&
            status.state == ClientConnectionState.connected &&
            status.initialSyncCompleted;
      },
      diagnostic: () {
        final status = notifier.state.value;
        return '$label state=${status?.state} sync=${status?.syncState} '
            'err=${status?.errorMessage} '
            'queued=${status?.syncQueueMessage} '
            'lastErr=${status?.lastSyncError}';
      },
    );
    return (notifier: notifier, container: container);
  }

  // -- Unit: DatabaseSyncService live API ------------------------------------

  group('DatabaseSyncService — live propagation API (unit)', () {
    test(
      'applyLiveSongUpsert replaces the song and its children and merges notes newest-wins',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final service = DatabaseSyncService(db);
        final janek = await createProfile(db, 'Gitara', 'Janek');
        await insertSong(db, 'song-x', 'Stary tytul', 'stary tekst');
        await insertAltTitle(db, 'song-x', 'Stara A');
        await insertTag(db, 'song-x', 'stary-tag');
        await insertChordSet(
          db,
          'song-x',
          key: 'C',
          chords: 'C|F|G',
          defaultProfileIds: const [],
        );
        await insertNote(
          db,
          'song-x',
          janek.profileId,
          'stara nota',
          DateTime(2026, 1, 1),
        );

        await service.applyLiveSongUpsert(
          SyncSongBundle(
            id: 'song-x',
            title: 'Nowy tytul',
            lyrics: 'nowy tekst',
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 2, 1),
            bpm: 120,
            altTitles: const ['Nowa A', 'Nowa B'],
            chordSets: [
              SyncChordSet(
                key: 'D',
                capo: 2,
                chords: 'D|A|Bm|G',
                isDefault: true,
                defaultProfileIds: [janek.profileId],
                visibleProfileIds: [janek.profileId],
              ),
            ],
            tags: const ['nowy-tag'],
          ),
          notes: [
            SyncNoteBundle(
              songId: 'song-x',
              profileId: janek.profileId,
              note: 'nowa nota',
              updatedAt: DateTime(2026, 2, 1),
            ),
          ],
          // Origin equals the protected profile: no protection, plain
          // newest-wins applies to the note.
          originProfileId: janek.profileId,
          protectedProfileId: janek.profileId,
        );

        final song = await songRow(db, 'song-x');
        expect(song?.title, 'Nowy tytul');
        expect(song?.lyrics, 'nowy tekst');
        expect(song?.bpm, 120);
        expect(song?.timeSignature, '4/4');
        expect(song?.updatedAt, DateTime(2026, 2, 1));

        final altTitles =
            await (db.select(
              db.altTitles,
            )..where((a) => a.songId.equals('song-x'))).get();
        expect(altTitles.map((r) => r.altTitle), containsAll([
          'Nowa A',
          'Nowa B',
        ]));
        expect(altTitles.map((r) => r.altTitle), isNot(contains('Stara A')));

        final tags = await (db.select(db.songTags)
              ..where((t) => t.songId.equals('song-x')))
            .get();
        expect(tags.map((r) => r.tag), ['nowy-tag']);

        final chordSets = await (db.select(db.chordSets)
              ..where((c) => c.songId.equals('song-x')))
            .get();
        expect(chordSets, hasLength(1));
        expect(chordSets.single.key, 'D');
        expect(chordSets.single.capo, 2);
        expect(
          decodeIds(chordSets.single.visibleProfileIds),
          [janek.profileId],
        );

        final note = await noteRow(db, 'song-x', janek.profileId);
        expect(note?.note, 'nowa nota');
        expect(note?.updatedAt, DateTime(2026, 2, 1));
      },
    );

    test(
      'applyLiveSongUpsert keeps the protected profile own note when the package comes from another profile — even when the package copy is newer — and applies it once the origin is the protected profile',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final service = DatabaseSyncService(db);
        final ola = await createProfile(db, 'Wokal', 'Ola');
        final janek = await createProfile(db, 'Gitara', 'Janek');
        await insertSong(db, 'song-x', 'tekst', 'tekst');
        await insertNote(
          db,
          'song-x',
          ola.profileId,
          'wlasna nota Oli',
          DateTime(2026, 6, 1),
        );

        final song = SyncSongBundle(
          id: 'song-x',
          title: 'tekst',
          lyrics: 'tekst',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 2, 1),
        );
        // A package from Janek carries a NEWER copy of Ola's note plus
        // Janek's own note.
        final notes = [
          SyncNoteBundle(
            songId: 'song-x',
            profileId: ola.profileId,
            note: 'kopia z urzadzenia Janka',
            updatedAt: DateTime(2026, 7, 1),
          ),
          SyncNoteBundle(
            songId: 'song-x',
            profileId: janek.profileId,
            note: 'nota Janka',
            updatedAt: DateTime(2026, 2, 1),
          ),
        ];

        await service.applyLiveSongUpsert(
          song,
          notes: notes,
          originProfileId: janek.profileId,
          protectedProfileId: ola.profileId,
        );

        // Ola's own note survived the newer package copy...
        final olaNote = await noteRow(db, 'song-x', ola.profileId);
        expect(olaNote?.note, 'wlasna nota Oli');
        expect(olaNote?.updatedAt, DateTime(2026, 6, 1));
        // ...while another profile's note merged in normally.
        final janekNote = await noteRow(db, 'song-x', janek.profileId);
        expect(janekNote?.note, 'nota Janka');

        // The same package with Ola as its origin: protection off, so her
        // note follows newest-wins like any other.
        await service.applyLiveSongUpsert(
          song,
          notes: notes,
          originProfileId: ola.profileId,
          protectedProfileId: ola.profileId,
        );
        final olaNoteAfter = await noteRow(db, 'song-x', ola.profileId);
        expect(olaNoteAfter?.note, 'kopia z urzadzenia Janka');
        expect(olaNoteAfter?.updatedAt, DateTime(2026, 7, 1));
      },
    );

    test(
      'applyLiveSongDelete removes the songs cascade-style and prunes the recently-opened list',
      () async {
        SharedPreferences.setMockInitialValues({
          recentlyOpenedSongIdsKey: ['song-x', 'song-y', 'song-z'],
        });
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final service = DatabaseSyncService(db);
        final janek = await createProfile(db, 'Gitara', 'Janek');
        await insertSong(db, 'song-x', 'X', 'tekst x');
        await insertAltTitle(db, 'song-x', 'X-alt');
        await insertTag(db, 'song-x', 'x-tag');
        await insertChordSet(db, 'song-x', key: 'C', chords: 'C|F|G');
        await insertNote(
          db,
          'song-x',
          janek.profileId,
          'nota x',
          DateTime(2026, 1, 1),
        );
        await insertSong(db, 'song-y', 'Y', 'tekst y');
        await insertNote(
          db,
          'song-y',
          janek.profileId,
          'nota y',
          DateTime(2026, 1, 1),
        );

        await service.applyLiveSongDelete(['song-x']);

        expect(await songRow(db, 'song-x'), isNull);
        expect(
          await (db.select(
            db.altTitles,
          )..where((a) => a.songId.equals('song-x'))).get(),
          isEmpty,
        );
        expect(
          await (db.select(
            db.songTags,
          )..where((t) => t.songId.equals('song-x'))).get(),
          isEmpty,
        );
        expect(
          await (db.select(
            db.chordSets,
          )..where((c) => c.songId.equals('song-x'))).get(),
          isEmpty,
        );
        expect(await noteRow(db, 'song-x', janek.profileId), isNull);
        // The other song is untouched.
        expect(await songRow(db, 'song-y'), isNotNull);
        expect(
          (await noteRow(db, 'song-y', janek.profileId))?.note,
          'nota y',
        );

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getStringList(recentlyOpenedSongIdsKey), [
          'song-y',
          'song-z',
        ]);

        // An empty batch is a no-op (and must not fail).
        await service.applyLiveSongDelete([]);
        expect(prefs.getStringList(recentlyOpenedSongIdsKey), [
          'song-y',
          'song-z',
        ]);
      },
    );

    test(
      'buildLiveSongPackage exports song, children and notes; a legacy chord set ships its defaults as visibility; a missing song throws',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final service = DatabaseSyncService(db);
        final janek = await createProfile(db, 'Gitara', 'Janek');
        final ola = await createProfile(db, 'Wokal', 'Ola');
        await db
            .into(db.songs)
            .insert(
              SongsCompanion(
                id: const Value('song-x'),
                title: const Value('Tytul'),
                lyrics: const Value('tekst'),
                createdAt: Value(DateTime(2026, 1, 1)),
                updatedAt: Value(DateTime(2026, 1, 15)),
                bpm: const Value(90),
                timeSignature: const Value('3/4'),
              ),
            );
        await insertAltTitle(db, 'song-x', 'A1');
        await insertAltTitle(db, 'song-x', 'A2');
        await insertTag(db, 'song-x', 't1');
        // Legacy row: visible_profile_ids NULL.
        await insertChordSet(
          db,
          'song-x',
          key: 'C',
          chords: 'C|F|G',
          defaultProfileIds: [janek.profileId],
        );
        await insertChordSet(
          db,
          'song-x',
          key: 'D',
          capo: 2,
          chords: 'D|A|Bm',
          isDefault: false,
          defaultProfileIds: const [],
          visibleProfileIds: [ola.profileId],
        );
        await insertNote(
          db,
          'song-x',
          janek.profileId,
          'n1',
          DateTime(2026, 2, 1),
        );
        await insertNote(
          db,
          'song-x',
          ola.profileId,
          'n2',
          DateTime(2026, 3, 1),
        );

        final package = await service.buildLiveSongPackage('song-x');

        expect(package.song.id, 'song-x');
        expect(package.song.title, 'Tytul');
        expect(package.song.lyrics, 'tekst');
        expect(package.song.createdAt, DateTime(2026, 1, 1));
        expect(package.song.updatedAt, DateTime(2026, 1, 15));
        expect(package.song.bpm, 90);
        expect(package.song.timeSignature, '3/4');
        expect(package.song.altTitles, containsAll(['A1', 'A2']));
        expect(package.song.tags, ['t1']);
        expect(package.song.chordSets, hasLength(2));
        final legacy = package.song.chordSets.singleWhere((c) => c.key == 'C');
        expect(legacy.visibleProfileIds, [janek.profileId]);
        final modern = package.song.chordSets.singleWhere((c) => c.key == 'D');
        expect(modern.visibleProfileIds, [ola.profileId]);
        expect(package.notes, hasLength(2));
        final janekNote = package.notes.singleWhere(
          (n) => n.profileId == janek.profileId,
        );
        expect(janekNote.note, 'n1');
        expect(janekNote.updatedAt, DateTime(2026, 2, 1));

        expect(
          () => service.buildLiveSongPackage('song-missing'),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  // -- Integration: real WebSocket session -----------------------------------

  group('Live propagation over a real WebSocket session (integration)', () {
    test(
      'Client 1 edit reaches the master and Client 2 automatically, without a conflict round, keeping Client 2 own note',
      () async {
        const songId = 'song-ave';
        const olaFixedId = 'profile-ola-fixed';

        final masterDb = AppDatabase(NativeDatabase.memory());
        final masterProfile = await createProfile(
          masterDb,
          'Perkusja',
          'Marek',
        );
        final olaFixed = await insertProfileWithId(
          masterDb,
          profileId: olaFixedId,
          role: 'Wokal',
          name: 'Ola',
        );
        await insertSong(masterDb, songId, 'Ave Verum', 'oryginalny tekst');
        await insertNote(
          masterDb,
          songId,
          masterProfile.profileId,
          'nota Mastera',
          DateTime(2026, 2, 1),
        );
        // A copy of Ola's note, NEWER than Client 2's local one: the package
        // Client 1 broadcasts carries it, so only the protection branch can
        // keep Client 2's own note.
        await insertNote(
          masterDb,
          songId,
          olaFixed.profileId,
          'kopia Oli z lipca',
          DateTime(2026, 7, 1),
        );
        final master = await startMasterWithLiveAppliers(
          db: masterDb,
          protectedProfileId: masterProfile.profileId,
        );

        final client1Db = AppDatabase(NativeDatabase.memory());
        final janek = await createProfile(client1Db, 'Gitara', 'Janek');
        await insertSong(client1Db, songId, 'Ave Verum', 'oryginalny tekst');
        await insertNote(
          client1Db,
          songId,
          janek.profileId,
          'nota Janka',
          DateTime(2026, 3, 1),
        );
        final client1 = await connectClient(
          db: client1Db,
          profile: janek,
          port: master.port,
          label: 'Client 1',
        );

        // Client 2 shares Ola's profile identity with the master (same UUID)
        // so the profile matcher never fires; its own note is older.
        final client2Db = AppDatabase(NativeDatabase.memory());
        await insertProfileWithId(
          client2Db,
          profileId: olaFixedId,
          role: 'Wokal',
          name: 'Ola',
        );
        await insertSong(client2Db, songId, 'Ave Verum', 'oryginalny tekst');
        await insertNote(
          client2Db,
          songId,
          olaFixedId,
          'własna nota Oli',
          DateTime(2026, 6, 1),
        );
        final client2 = await connectClient(
          db: client2Db,
          profile: olaFixed,
          port: master.port,
          label: 'Client 2',
        );

        // Simulate the edit: the real flow saves straight into the local
        // database (song_editor_provider / SaveMusicianNoteNotifier) and then
        // LiveSongPublisher broadcasts the package.
        final editTime = DateTime(2026, 7, 2);
        await (client1Db.update(client1Db.songs)
              ..where((s) => s.id.equals(songId)))
            .write(
              SongsCompanion(
                lyrics: const Value('tekst po edycji Janka'),
                updatedAt: Value(editTime),
              ),
            );
        await insertNote(
          client1Db,
          songId,
          janek.profileId,
          'nota Janka po edycji',
          editTime,
        );

        await client1.container
            .read(liveSongPublisherProvider.notifier)
            .broadcastLiveSongUpsert(songId);

        // Automatic save on the master and automatic update on Client 2,
        // without any conflict round.
        await untilAsync(
          () async =>
              (await songRow(masterDb, songId))?.lyrics ==
              'tekst po edycji Janka',
          diagnostic: () => 'master never received the edited lyrics',
        );
        await untilAsync(
          () async =>
              (await songRow(client2Db, songId))?.lyrics ==
              'tekst po edycji Janka',
          diagnostic: () => 'Client 2 never received the edited lyrics',
        );

        // The master's automatic save carries the editor's note.
        final masterJanekNote = await noteRow(masterDb, songId, janek.profileId);
        expect(masterJanekNote?.note, 'nota Janka po edycji');

        // Client 2: its own note survived untouched even though the package
        // carried a newer copy of it; the editor's and the master's notes
        // arrived; no conflict was registered.
        final olaNote = await noteRow(client2Db, songId, olaFixedId);
        expect(olaNote?.note, 'własna nota Oli');
        expect(olaNote?.updatedAt, DateTime(2026, 6, 1));
        final client2JanekNote = await noteRow(
          client2Db,
          songId,
          janek.profileId,
        );
        expect(client2JanekNote?.note, 'nota Janka po edycji');
        final client2MasterNote = await noteRow(
          client2Db,
          songId,
          masterProfile.profileId,
        );
        expect(client2MasterNote?.note, 'nota Mastera');

        expect(
          client2.container.read(syncConflictsProvider),
          isEmpty,
          reason: 'no SyncConflictDiffScreen flow was triggered',
        );
        expect(
          client2.notifier.state.value?.syncState,
          SyncState.success,
          reason: 'no sync round was started by the live relay',
        );
        expect(
          client2.notifier.state.value?.initialSyncCompleted,
          isTrue,
        );
        expect(
          master.server.isSyncLocked,
          isFalse,
          reason: 'the live relay never took the sync lock',
        );
      },
    );

    test(
      'Deletion on Client 1 removes the song cascade-style on the master and Client 2 and prunes the recently-opened list',
      () async {
        const songId = 'song-del';

        final masterDb = AppDatabase(NativeDatabase.memory());
        final masterProfile = await createProfile(
          masterDb,
          'Perkusja',
          'Marek',
        );
        await insertSong(masterDb, songId, 'Utwór do usunięcia', 'tekst');
        await insertAltTitle(masterDb, songId, 'M-alt');
        await insertTag(masterDb, songId, 'm-tag');
        await insertChordSet(masterDb, songId, key: 'C', chords: 'C|F|G');
        await insertNote(
          masterDb,
          songId,
          masterProfile.profileId,
          'nota Mastera',
          DateTime(2026, 2, 1),
        );
        final master = await startMasterWithLiveAppliers(
          db: masterDb,
          protectedProfileId: masterProfile.profileId,
        );

        // Both clients seed the song with Warstwa A metadata identical to
        // the master's (same alt title and tag): divergent metadata would
        // raise a first-round Layer A conflict (parked until a `sync_ack`),
        // which would hold the master's sync lock and queue the next client
        // — not what this test exercises. The master-only chord set still
        // reaches the clients through the conflict-free auto merge, so the
        // cascade delete below has dependent rows to remove everywhere.
        final client1Db = AppDatabase(NativeDatabase.memory());
        final janek = await createProfile(client1Db, 'Gitara', 'Janek');
        await insertSong(client1Db, songId, 'Utwór do usunięcia', 'tekst');
        await insertAltTitle(client1Db, songId, 'M-alt');
        await insertTag(client1Db, songId, 'm-tag');
        await insertNote(
          client1Db,
          songId,
          janek.profileId,
          'nota Janka',
          DateTime(2026, 3, 1),
        );
        final client1 = await connectClient(
          db: client1Db,
          profile: janek,
          port: master.port,
          label: 'Client 1',
        );

        final client2Db = AppDatabase(NativeDatabase.memory());
        final ola = await createProfile(client2Db, 'Wokal', 'Ola');
        await insertSong(client2Db, songId, 'Utwór do usunięcia', 'tekst');
        await insertAltTitle(client2Db, songId, 'M-alt');
        await insertTag(client2Db, songId, 'm-tag');
        await insertNote(
          client2Db,
          songId,
          ola.profileId,
          'własna nota Oli',
          DateTime(2026, 6, 1),
        );
        final client2 = await connectClient(
          db: client2Db,
          profile: ola,
          port: master.port,
          label: 'Client 2',
        );

        // The initial sync propagated the master-only chord set to both
        // clients (the deletion cascade below must have something to remove);
        // the identically seeded alt title survived the union merge intact.
        expect(
          (await (masterDb.select(
            masterDb.altTitles,
          )..where((a) => a.songId.equals(songId))).get())
              .map((r) => r.altTitle),
          contains('M-alt'),
        );
        for (final db in [client1Db, client2Db]) {
          expect(
            (await (db.select(
              db.altTitles,
            )..where((a) => a.songId.equals(songId))).get())
                .map((r) => r.altTitle),
            contains('M-alt'),
            reason: 'the synced children never reached the client',
          );
          expect(
            await (db.select(
              db.chordSets,
            )..where((c) => c.songId.equals(songId))).get(),
            isNotEmpty,
          );
        }

        // Seed the recently-opened list, then delete the song on Client 1
        // (the real flow: SongRepositoryImpl.deleteSongsByIds) and broadcast.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(recentlyOpenedSongIdsKey, [
          songId,
          'song-other',
        ]);
        await SongRepositoryImpl(client1Db).deleteSongsByIds([songId]);
        await client1.container
            .read(liveSongPublisherProvider.notifier)
            .broadcastLiveSongDelete([songId]);

        await untilAsync(
          () async => await songRow(masterDb, songId) == null,
          diagnostic: () => 'master never removed the song',
        );
        await untilAsync(
          () async => await songRow(client2Db, songId) == null,
          diagnostic: () => 'Client 2 never removed the song',
        );

        // Cascade-style: no dependent rows left anywhere.
        for (final db in [masterDb, client1Db, client2Db]) {
          expect(
            await (db.select(
              db.altTitles,
            )..where((a) => a.songId.equals(songId))).get(),
            isEmpty,
            reason: 'alt titles survived in $db',
          );
          expect(
            await (db.select(
              db.songTags,
            )..where((t) => t.songId.equals(songId))).get(),
            isEmpty,
            reason: 'tags survived in $db',
          );
          expect(
            await (db.select(
              db.chordSets,
            )..where((c) => c.songId.equals(songId))).get(),
            isEmpty,
            reason: 'chord sets survived in $db',
          );
          expect(
            await (db.select(
              db.musicianNotes,
            )..where((n) => n.songId.equals(songId))).get(),
            isEmpty,
            reason: 'notes survived in $db',
          );
        }

        final prefsAfter = await SharedPreferences.getInstance();
        expect(prefsAfter.getStringList(recentlyOpenedSongIdsKey), [
          'song-other',
        ]);

        expect(
          client2.container.read(syncConflictsProvider),
          isEmpty,
        );
        expect(master.server.isSyncLocked, isFalse);
      },
    );

    test(
      'A diverging song on first connection still produces a sync_request conflict (legacy detection preserved)',
      () async {
        const songId = 'song-div';

        final masterDb = AppDatabase(NativeDatabase.memory());
        final masterProfile = await createProfile(
          masterDb,
          'Perkusja',
          'Marek',
        );
        await insertSong(
          masterDb,
          songId,
          'Utwór konfliktowy',
          'wersja mastera',
          updatedAt: DateTime(2026, 2, 1),
        );
        final master = await startMasterWithLiveAppliers(
          db: masterDb,
          protectedProfileId: masterProfile.profileId,
        );

        final clientDb = AppDatabase(NativeDatabase.memory());
        final janek = await createProfile(clientDb, 'Gitara', 'Janek');
        await insertSong(
          clientDb,
          songId,
          'Utwór konfliktowy',
          'wersja klienta',
          updatedAt: DateTime(2026, 1, 1),
        );
        final client = await connectClient(
          db: clientDb,
          profile: janek,
          port: master.port,
          label: 'Client',
        );

        // The first-connection `sync_request` round still detects the
        // divergence and parks it for the diff screen.
        await until(
          () => client.container.read(syncConflictsProvider).isNotEmpty,
          diagnostic: () =>
              'no conflict detected (state=${client.notifier.state.value?.state})',
        );
        final conflicts = client.container.read(syncConflictsProvider);
        expect(conflicts, hasLength(1));
        expect(conflicts.single.songId, songId);

        // Nothing was overwritten on either side, the master still waits for
        // the decision (no `sync_ack` was sent) and the initial sync of the
        // connection is marked completed despite the parked conflict.
        expect((await songRow(clientDb, songId))?.lyrics, 'wersja klienta');
        expect((await songRow(masterDb, songId))?.lyrics, 'wersja mastera');
        expect(master.server.isSyncLocked, isTrue);
        expect(client.notifier.state.value?.initialSyncCompleted, isTrue);
      },
    );

    test(
      'A master-side edit broadcast reaches the connected client without a conflict round',
      () async {
        const songId = 'song-mstr';
        const olaFixedId = 'profile-ola-fixed';

        final masterDb = AppDatabase(NativeDatabase.memory());
        final masterProfile = await createProfile(
          masterDb,
          'Perkusja',
          'Marek',
        );
        final olaFixed = await insertProfileWithId(
          masterDb,
          profileId: olaFixedId,
          role: 'Wokal',
          name: 'Ola',
        );
        await insertSong(masterDb, songId, 'Utwór Mastera', 'wersja 1');
        await insertNote(
          masterDb,
          songId,
          masterProfile.profileId,
          'nota Mastera',
          DateTime(2026, 2, 1),
        );
        await insertNote(
          masterDb,
          songId,
          olaFixed.profileId,
          'kopia Oli z lipca',
          DateTime(2026, 7, 1),
        );
        final master = await startMasterWithLiveAppliers(
          db: masterDb,
          protectedProfileId: masterProfile.profileId,
        );

        final clientDb = AppDatabase(NativeDatabase.memory());
        await insertProfileWithId(
          clientDb,
          profileId: olaFixedId,
          role: 'Wokal',
          name: 'Ola',
        );
        await insertSong(clientDb, songId, 'Utwór Mastera', 'wersja 1');
        await insertNote(
          clientDb,
          songId,
          olaFixedId,
          'własna nota Oli',
          DateTime(2026, 6, 1),
        );
        final client = await connectClient(
          db: clientDb,
          profile: olaFixed,
          port: master.port,
          label: 'Client',
        );

        // The master device saved an edit locally (its own UI writes straight
        // into the database); publishing mirrors exactly what
        // MasterServerNotifier.publishLiveSongUpsert broadcasts.
        final editTime = DateTime(2026, 7, 2);
        await (masterDb.update(masterDb.songs)
              ..where((s) => s.id.equals(songId)))
            .write(
              SongsCompanion(
                lyrics: const Value('wersja 2'),
                updatedAt: Value(editTime),
              ),
            );
        final package = await DatabaseSyncService(
          masterDb,
        ).buildLiveSongPackage(songId);
        master.server.broadcastLiveMessage(
          NetworkMessage(
            type: NetworkMessageType.liveSongUpsert,
            payload: {
              'song': package.song.toJson(),
              'notes': package.notes
                  .map((note) => note.toJson())
                  .toList(),
              'originProfileId': masterProfile.profileId,
            },
          ),
        );
        master.server.broadcastTeamNotes(songId);

        await untilAsync(
          () async => (await songRow(clientDb, songId))?.lyrics == 'wersja 2',
          diagnostic: () => 'the client never applied the master broadcast',
        );

        // The client's own note survived even though the master's package
        // carried a newer copy of it, and no conflict round started.
        final olaNote = await noteRow(clientDb, songId, olaFixedId);
        expect(olaNote?.note, 'własna nota Oli');
        expect(olaNote?.updatedAt, DateTime(2026, 6, 1));
        expect(client.container.read(syncConflictsProvider), isEmpty);
        expect(client.notifier.state.value?.syncState, SyncState.success);
        expect(master.server.isSyncLocked, isFalse);
      },
    );
  });

  // -- Wire level: master relay protocol --------------------------------------

  group('Master relay protocol for live messages (wire level)', () {
    test(
      'live_song_upsert from one client is written on the master, relayed with originClientId to the other clients (no echo) and refreshes team notes',
      () async {
        final masterDb = AppDatabase(NativeDatabase.memory());
        final janekWire = await createProfile(masterDb, 'Gitara', 'Janek Wire');
        final master = await startMasterWithLiveAppliers(db: masterDb);

        final clientA = _RawClient('Telefon Janka', master.port);
        final clientB = _RawClient('iPad Basisty', master.port);
        addTearDown(clientA.close);
        addTearDown(clientB.close);
        await _authorize(clientA, sessionPassword);
        await _authorize(clientB, sessionPassword);

        final bundle = SyncSongBundle(
          id: 'song-wire',
          title: 'Utwór live',
          lyrics: 'tekst A',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 7, 1),
          bpm: 120,
          altTitles: const ['Wariant A'],
          chordSets: [
            SyncChordSet(
              key: 'C',
              capo: 0,
              chords: 'C|F|G',
              isDefault: true,
              defaultProfileIds: [janekWire.profileId],
              visibleProfileIds: [janekWire.profileId],
            ),
          ],
          tags: const ['w-tescie'],
        );
        final note = SyncNoteBundle(
          songId: 'song-wire',
          profileId: janekWire.profileId,
          note: 'nota A',
          updatedAt: DateTime(2026, 7, 1),
        );
        clientA.send(NetworkMessageType.liveSongUpsert, {
          'song': bundle.toJson(),
          'notes': [note.toJson()],
          'originProfileId': janekWire.profileId,
        });

        // Automatic save on the master database (children included).
        await untilAsync(
          () async => await songRow(masterDb, 'song-wire') != null,
          diagnostic: () => 'master never wrote the live song',
        );
        final masterSong = await songRow(masterDb, 'song-wire');
        expect(masterSong?.title, 'Utwór live');
        expect(masterSong?.lyrics, 'tekst A');
        expect(masterSong?.bpm, 120);
        final masterAlts =
            await (masterDb.select(
              masterDb.altTitles,
            )..where((a) => a.songId.equals('song-wire'))).get();
        expect(masterAlts.map((r) => r.altTitle), ['Wariant A']);
        final masterTags =
            await (masterDb.select(
              masterDb.songTags,
            )..where((t) => t.songId.equals('song-wire'))).get();
        expect(masterTags.map((r) => r.tag), ['w-tescie']);
        final masterChords =
            await (masterDb.select(
              masterDb.chordSets,
            )..where((c) => c.songId.equals('song-wire'))).get();
        expect(masterChords, hasLength(1));
        expect(
          decodeIds(masterChords.single.visibleProfileIds),
          [janekWire.profileId],
        );
        final masterNote = await noteRow(
          masterDb,
          'song-wire',
          janekWire.profileId,
        );
        expect(masterNote?.note, 'nota A');

        // Relay to the other client, stamped with the origin connection id.
        final relay = await clientB.waitFor(
          NetworkMessageType.liveSongUpsert,
          where: (payload) =>
              payload['originClientId'] ==
              clientIdOf(master.server, 'Telefon Janka'),
        );
        final relaySong = SyncSongBundle.fromJson(
          Map<String, dynamic>.from(relay.payload['song'] as Map),
        );
        expect(relaySong.id, 'song-wire');
        expect(relaySong.lyrics, 'tekst A');
        expect(relay.payload['notes'], hasLength(1));
        // No echo back to the editing device.
        expect(clientA.countOf(NetworkMessageType.liveSongUpsert), 0);

        // The team-notes card for the song was refreshed (empty aggregation:
        // nothing was recorded through `recordLocalNoteUpdate` here).
        final teamNotes = await clientB.waitFor(
          NetworkMessageType.teamNotes,
          where: (payload) => payload['songId'] == 'song-wire',
        );
        expect(teamNotes.payload['notes'], isEmpty);
      },
    );

    test('An unauthorized live_song_upsert is ignored and not relayed', () async {
      final masterDb = AppDatabase(NativeDatabase.memory());
      final master = await startMasterWithLiveAppliers(db: masterDb);

      final clientB = _RawClient('iPad Basisty', master.port);
      addTearDown(clientB.close);
      await _authorize(clientB, sessionPassword);

      final clientC = _RawClient('Laptop Tajny', master.port);
      addTearDown(clientC.close);
      // Never authorizes: the master must drop its live messages.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      clientC.send(NetworkMessageType.liveSongUpsert, {
        'song': SyncSongBundle(
          id: 'song-unauth',
          title: 'Podróbka',
          lyrics: 'tekst',
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 7, 1),
        ).toJson(),
        'notes': <Map<String, dynamic>>[],
      });
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(await songRow(masterDb, 'song-unauth'), isNull);
      expect(
        clientB.countOf(
          NetworkMessageType.liveSongUpsert,
          where: (payload) =>
              (payload['song'] as Map?)?['id'] == 'song-unauth',
        ),
        0,
      );
    });

    test(
      'live_song_delete from one client cascade-deletes on the master, relays with originClientId and drops the team notes card',
      () async {
        final masterDb = AppDatabase(NativeDatabase.memory());
        final janekWire = await createProfile(masterDb, 'Gitara', 'Janek Wire');
        await insertSong(masterDb, 'song-del-wire', 'Utwór', 'tekst');
        await insertAltTitle(masterDb, 'song-del-wire', 'D-alt');
        await insertNote(
          masterDb,
          'song-del-wire',
          janekWire.profileId,
          'nota',
          DateTime(2026, 1, 1),
        );
        final master = await startMasterWithLiveAppliers(db: masterDb);

        final clientA = _RawClient('Telefon Janka', master.port);
        final clientB = _RawClient('iPad Basisty', master.port);
        addTearDown(clientA.close);
        addTearDown(clientB.close);
        await _authorize(clientA, sessionPassword);
        await _authorize(clientB, sessionPassword);

        // Seed the team-notes aggregation so the drop broadcast has something
        // to send (`dropTeamNotesForSong` early-returns without one).
        master.server.recordLocalNoteUpdate(
          songId: 'song-del-wire',
          profileId: janekWire.profileId,
          name: 'Janek',
          role: 'Gitara',
          note: 'nota',
        );

        clientA.send(NetworkMessageType.liveSongDelete, {
          'songIds': ['song-del-wire'],
        });

        await untilAsync(
          () async => await songRow(masterDb, 'song-del-wire') == null,
          diagnostic: () => 'master never deleted the song',
        );
        expect(
          await (masterDb.select(
            masterDb.altTitles,
          )..where((a) => a.songId.equals('song-del-wire'))).get(),
          isEmpty,
        );
        expect(
          await noteRow(masterDb, 'song-del-wire', janekWire.profileId),
          isNull,
        );

        final relay = await clientB.waitFor(
          NetworkMessageType.liveSongDelete,
          where: (payload) =>
              payload['originClientId'] ==
              clientIdOf(master.server, 'Telefon Janka'),
        );
        expect(relay.payload['songIds'], ['song-del-wire']);
        expect(clientA.countOf(NetworkMessageType.liveSongDelete), 0);

        // The emptied team-notes card was re-broadcast.
        final dropped = await clientB.waitFor(
          NetworkMessageType.teamNotes,
          where: (payload) =>
              payload['songId'] == 'song-del-wire' &&
              (payload['notes'] as List).isEmpty,
        );
        expect(dropped.payload['songId'], 'song-del-wire');
      },
    );

    test('A master-originated live broadcast reaches every authorized client', () async {
      final masterDb = AppDatabase(NativeDatabase.memory());
      final master = await startMasterWithLiveAppliers(db: masterDb);

      final clientA = _RawClient('Telefon Janka', master.port);
      final clientB = _RawClient('iPad Basisty', master.port);
      addTearDown(clientA.close);
      addTearDown(clientB.close);
      await _authorize(clientA, sessionPassword);
      await _authorize(clientB, sessionPassword);

      // Mirrors MasterServerNotifier.publishLiveSongUpsert: no
      // `originClientId` stamp on a master-originated broadcast.
      final bundle = SyncSongBundle(
        id: 'song-mstr-wire',
        title: 'Utwór Mastera',
        lyrics: 'wersja 2',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 7, 2),
      );
      master.server.broadcastLiveMessage(
        NetworkMessage(
          type: NetworkMessageType.liveSongUpsert,
          payload: {
            'song': bundle.toJson(),
            'notes': <Map<String, dynamic>>[],
            'originProfileId': 'profile-master',
          },
        ),
      );

      for (final client in [clientA, clientB]) {
        final message = await client.waitFor(
          NetworkMessageType.liveSongUpsert,
          where: (payload) => (payload['song'] as Map?)?['id'] == 'song-mstr-wire',
        );
        expect(
          message.payload.containsKey('originClientId'),
          isFalse,
          reason: 'master-originated carries no origin stamp',
        );
      }
    });
  });

  // -- Publisher: channel resolution (fakes) ----------------------------------

  group('LiveSongPublisher — channel resolution (fakes)', () {
    test(
      'Master channel wins: the publisher builds the package from the local DB and hands it to MasterServerNotifier',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final janek = await createProfile(db, 'Gitara', 'Janek');
        SharedPreferences.setMockInitialValues({
          'active_profile_id': janek.profileId,
        });
        await insertSong(db, 'song-x', 'Tytul', 'tekst');
        await insertNote(
          db,
          'song-x',
          janek.profileId,
          'nota',
          DateTime(2026, 2, 1),
        );

        final masterFake = _RecordingMasterNotifier(running: true);
        final clientFake = _RecordingClientNotifier();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeMusicianProfileProvider.overrideWithValue(
              AsyncValue.data(janek),
            ),
            masterServerProvider.overrideWith(() => masterFake),
            clientConnectionProvider.overrideWith(() => clientFake),
          ],
        );
        addTearDown(container.dispose);
        await container.read(masterServerProvider.future);
        await container.read(clientConnectionProvider.future);
        clientFake.completeInitialSync();
        await container.read(activeMusicianProfileProvider.future);

        final publisher = container.read(liveSongPublisherProvider.notifier);
        await publisher.broadcastLiveSongUpsert('song-x');

        expect(masterFake.upserts, hasLength(1));
        final recorded = masterFake.upserts.single;
        expect(recorded.song.title, 'Tytul');
        expect(recorded.song.lyrics, 'tekst');
        expect(recorded.notes, hasLength(1));
        expect(recorded.notes.single.note, 'nota');
        expect(recorded.originProfileId, janek.profileId);
        expect(
          clientFake.upserts,
          isEmpty,
          reason: 'the master channel wins over a synced client',
        );

        await publisher.broadcastLiveSongDelete(['song-x']);
        expect(masterFake.deletes, [
          ['song-x'],
        ]);
        expect(clientFake.deletes, isEmpty);
      },
    );

    test(
      'Client channel: nothing leaves the device before the initial sync completed, the full package afterwards',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final janek = await createProfile(db, 'Gitara', 'Janek');
        SharedPreferences.setMockInitialValues({
          'active_profile_id': janek.profileId,
        });
        await insertSong(db, 'song-x', 'Tytul', 'tekst');
        await insertNote(
          db,
          'song-x',
          janek.profileId,
          'nota',
          DateTime(2026, 2, 1),
        );

        final masterFake = _RecordingMasterNotifier(running: false);
        final clientFake = _RecordingClientNotifier();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeMusicianProfileProvider.overrideWithValue(
              AsyncValue.data(janek),
            ),
            masterServerProvider.overrideWith(() => masterFake),
            clientConnectionProvider.overrideWith(() => clientFake),
          ],
        );
        addTearDown(container.dispose);
        await container.read(masterServerProvider.future);
        await container.read(clientConnectionProvider.future);
        await container.read(activeMusicianProfileProvider.future);

        final publisher = container.read(liveSongPublisherProvider.notifier);

        // Before the initial sync completed: a no-op on every channel.
        await publisher.broadcastLiveSongUpsert('song-x');
        expect(clientFake.upserts, isEmpty);
        expect(masterFake.upserts, isEmpty);

        clientFake.completeInitialSync();
        await publisher.broadcastLiveSongUpsert('song-x');
        expect(clientFake.upserts, hasLength(1));
        final recorded = clientFake.upserts.single;
        expect(recorded.song.title, 'Tytul');
        expect(recorded.notes.single.note, 'nota');
        expect(recorded.originProfileId, janek.profileId);

        await publisher.broadcastLiveSongDelete(['song-x']);
        expect(clientFake.deletes, [
          ['song-x'],
        ]);
      },
    );
  });
}

// -- Wire-level helpers (mirrors master_sync_queue_test.dart) ------------------

class _RawClient {
  _RawClient(this.deviceName, int port)
    : channel = WebSocketChannel.connect(
        Uri.parse('ws://127.0.0.1:$port'),
      ) {
    _subscription = channel.stream.listen(
      (event) {
        final message = NetworkMessage.tryDecode(event);
        if (message != null) received.add(message);
      },
      onError: (_) {},
    );
  }

  final String deviceName;
  final WebSocketChannel channel;
  final List<NetworkMessage> received = [];
  late final StreamSubscription<dynamic> _subscription;

  void send(String type, [Map<String, dynamic> payload = const {}]) {
    channel.sink.add(jsonEncode({'type': type, 'payload': payload}));
  }

  /// Awaits the first message of [type] (optionally filtered by a payload
  /// predicate) and returns it; fails the test after [timeout].
  Future<NetworkMessage> waitFor(
    String type, {
    bool Function(Map<String, dynamic> payload)? where,
    String? reason,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      for (final message in received) {
        if (message.type != type) continue;
        if (where != null && !where(message.payload)) continue;
        return message;
      }
      if (DateTime.now().isAfter(deadline)) {
        fail(
          'no "$type" message arrived for $deviceName'
          '${reason == null ? '' : ' ($reason)'}'
          ' — received: ${received.map((m) => m.type).toList()}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  /// Number of received messages of [type] (optionally filtered by a
  /// payload predicate).
  int countOf(
    String type, {
    bool Function(Map<String, dynamic> payload)? where,
  }) =>
      received
          .where((m) => m.type == type && (where == null || where(m.payload)))
          .length;

  Future<void> close() async {
    await _subscription.cancel();
    await channel.sink.close();
  }
}

/// Authenticates [client] with the session password.
Future<void> _authorize(_RawClient client, String password) async {
  final requestId = 'auth-${client.deviceName}';
  client.send(NetworkMessageType.authRequest, {
    'password': password,
    'deviceName': client.deviceName,
    'role': 'Gitara',
    'requestId': requestId,
  });
  final response = await client.waitFor(
    NetworkMessageType.authResponse,
    where: (payload) => payload['requestId'] == requestId,
  );
  expect(
    response.payload['success'],
    isTrue,
    reason: '${client.deviceName}: ${response.payload['reason']}',
  );
}

/// Id of the connected client announcing [deviceName].
String clientIdOf(MasterServerService server, String deviceName) => server
    .clients
    .singleWhere((client) => client.deviceName == deviceName)
    .id;

// -- Publisher fakes -----------------------------------------------------------

class _RecordingMasterNotifier extends MasterServerNotifier {
  _RecordingMasterNotifier({this.running = true});

  final bool running;
  final List<
    ({
      SyncSongBundle song,
      List<SyncNoteBundle> notes,
      String? originProfileId,
    })
  >
  upserts = [];
  final List<List<String>> deletes = [];

  @override
  Future<MasterServerStatus> build() async =>
      MasterServerStatus(isRunning: running);

  @override
  void publishLiveSongUpsert(
    SyncSongBundle song,
    List<SyncNoteBundle> notes, {
    String? originProfileId,
  }) {
    upserts.add((song: song, notes: notes, originProfileId: originProfileId));
  }

  @override
  void publishLiveSongDelete(List<String> songIds) => deletes.add(songIds);
}

class _RecordingClientNotifier extends ClientConnectionNotifier {
  bool _synced = false;
  final List<
    ({
      SyncSongBundle song,
      List<SyncNoteBundle> notes,
      String? originProfileId,
    })
  >
  upserts = [];
  final List<List<String>> deletes = [];

  @override
  Future<ClientStatus> build() async => ClientStatus(
    state: ClientConnectionState.connected,
    initialSyncCompleted: _synced,
  );

  /// Flips the fake into the "connected + initial sync completed" state.
  void completeInitialSync() {
    _synced = true;
    state = AsyncValue.data(
      (state.value ?? const ClientStatus()).copyWith(
        initialSyncCompleted: true,
      ),
    );
  }

  @override
  void sendLiveSongUpsert(
    SyncSongBundle song,
    List<SyncNoteBundle> notes, {
    String? originProfileId,
  }) {
    upserts.add((song: song, notes: notes, originProfileId: originProfileId));
  }

  @override
  void sendLiveSongDelete(List<String> songIds) => deletes.add(songIds);
}