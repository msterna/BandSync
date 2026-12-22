import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/widgets/profile_merge_dialog_host.dart';

/// Integration test of the real WebSocket link between a fresh-installation
/// client and a master that already holds a profile with the same name and
/// role under a different UUID.
///
/// The handshake (MasterServerService <-> ClientConnectionNotifier) runs in
/// a plain `test(...)` with a [ProviderContainer]: the IOWebSocketChannel
/// needs a real dart:io event loop, which the FakeAsync clock of
/// `testWidgets` would block for the client's TCP stream. Only the global
/// dialog host is checked with a short `testWidgets`, since it needs no
/// network at all.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('master <-> client over a real WebSocket (127.0.0.1, ephemeral port)', () {
    test(
      'a fresh client with the same name and role gets pendingProfileMatch; '
      'applyProfileMatch() merges without a duplicate on the master',
      () async {
        // --- Master side: the installed master already knows "Janek"
        // (Gitara) with a song, a note and a default chord set.
        final masterDb = AppDatabase(NativeDatabase.memory());
        final masterProfile = await createProfile(masterDb, 'Gitara', 'Janek');
        await insertSong(masterDb, 'song-ave', 'Ave Verum', 'Adoro te devote');
        await insertNote(
          masterDb,
          'song-ave',
          masterProfile.profileId,
          'Nota mastera: capo 2',
          DateTime(2026, 3, 1),
        );
        await insertChordSet(masterDb, 'song-ave', 'C', 'C|F|G|Am', [
          masterProfile.profileId,
        ]);

        final server = MasterServerService();
        server.configureSync(
          builder: () => DatabaseSyncService(masterDb).buildSnapshot(),
          merger: (snapshot, {protectedProfileId}) =>
              DatabaseSyncService(
                masterDb,
              ).mergeRemoteSnapshot(snapshot, protectedProfileId: protectedProfileId),
        );
        server.profileMatcher = ({
          required String profileId,
          required String name,
          required String role,
        }) =>
            findMatchingMasterProfile(masterDb,
                profileId: profileId, name: name, role: role);
        // Port 0: the OS assigns a free ephemeral port (the test never
        // fights a locally running master for 8765); the server binds
        // 0.0.0.0, so the client reaches it through 127.0.0.1.
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
          await masterDb.close();
        });

        // --- Client side: a freshly installed device with the same profile
        // name and role under a new UUID.
        final clientDb = AppDatabase(NativeDatabase.memory());
        final clientProfile =
            await createProfile(clientDb, 'Gitara', 'Janek');
        await insertSong(clientDb, 'song-ave-local', 'Ave Verum',
            'Adoro te devote');
        await insertNote(
          clientDb,
          'song-ave-local',
          clientProfile.profileId,
          'Nota klienta: tryb wolny',
          // Newer than the master's note, so the "newer wins" merge rule
          // keeps it on both sides after the merge.
          DateTime(2026, 4, 1),
        );
        addTearDown(() => clientDb.close());
        expect(clientProfile.profileId, isNot(masterProfile.profileId));

        SharedPreferences.setMockInitialValues({
          'active_profile_id': clientProfile.profileId,
        });

        final notifier = ClientConnectionNotifier();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(clientDb),
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        // Reading the provider initialises the notifier's `ref` (Riverpod
        // wires the instance returned by the override factory); without a
        // widget tree there is nothing else that would build it.
        container.read(clientConnectionProvider);
        // Settle the active profile before connecting, as the app root has
        // already done it by the time the user opens the network screen.
        await container.read(activeMusicianProfileProvider.future);

        String status() {
          final s = notifier.state.value;
          return 'state=${s?.state} err=${s?.errorMessage} '
              'pending=${s?.pendingProfileMatch}';
        }

        // First authentication has no stored token: the server answers
        // `password_required` and the client asks for the session password.
        await notifier.connectToServer(host: '127.0.0.1', port: port);
        await _until(
          () =>
              notifier.state.value?.state ==
              ClientConnectionState.awaitingPassword,
          diagnostic: status,
        );
        await notifier.submitPassword('abc123');

        // (a) The master's verdict arrives: the client announces its active
        // profile ("Janek", Gitara, fresh UUID) and the master already
        // holds that name/role pair under the master UUID, so
        // `pendingProfileMatch` is set.
        await _until(
          () => notifier.state.value?.pendingProfileMatch != null,
          diagnostic: status,
        );
        final match = notifier.state.value!.pendingProfileMatch!;
        expect(match.sourceProfileId, clientProfile.profileId);
        expect(match.matchedProfileId, masterProfile.profileId);
        expect(match.name, 'Janek');
        expect(match.role, 'Gitara');
        expect(
          notifier.state.value?.state,
          ClientConnectionState.connected,
        );

        // (b) While the decision is pending, the local duplicate must not
        // have reached the master database: the automatic first sync waits
        // for the verdict and uploads without the pending profile.
        expect(
          await profilesNamed(masterDb, 'Janek'),
          hasLength(1),
          reason: 'the master must hold exactly one "Janek" profile before '
              'the user decides',
        );

        // (c) The user chooses to merge into the existing profile.
        await notifier.applyProfileMatch();
        await _until(
          () => notifier.state.value?.pendingProfileMatch == null &&
              notifier.state.value?.syncState == SyncState.success,
          diagnostic: status,
        );

        // Exactly one "Janek" profile in both databases, and in the client
        // database it is the master's row (the local row was swapped).
        final masterProfiles = await profilesNamed(masterDb, 'Janek');
        final clientProfiles = await profilesNamed(clientDb, 'Janek');
        expect(masterProfiles, hasLength(1));
        expect(masterProfiles.single.profileId, masterProfile.profileId);
        expect(clientProfiles, hasLength(1));
        expect(clientProfiles.single.profileId, masterProfile.profileId);

        // The client pulled the master's default chord set (deduplicated by
        // content into the local song row) and the per-song note merge kept
        // the newer (client) note under the merged profile id.
        final chordSets = await (clientDb.select(
          clientDb.chordSets,
        )..where((c) => c.songId.equals('song-ave-local')))
            .get();
        expect(chordSets, hasLength(1));
        expect(
          SyncSongBundle.decodeDefaultProfileIds(
            chordSets.single.defaultProfileIds,
          ),
          [masterProfile.profileId],
        );
        final notes = await (clientDb.select(
          clientDb.musicianNotes,
        )..where(
          (n) =>
              n.songId.equals('song-ave-local') &
              n.profileId.equals(masterProfile.profileId),
        )).get();
        expect(notes, hasLength(1));
        expect(notes.single.note, 'Nota klienta: tryb wolny');

        // The profile link for this server was stored, so the next
        // connection merges silently without the dialog.
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('bandsync_profile_link_127.0.0.1_$port'),
          masterProfile.profileId,
        );

        await notifier.disconnect();
      },
    );
  });

  group('ProfileMergeDialogHost (global dialog host)', () {
    testWidgets(
      'offers "Połączenie profili muzyka" on any screen and applies the '
      'decision',
      (tester) async {
        final notifier = _FakeClientConnectionNotifier();
        final container = ProviderContainer(
          overrides: [
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(_hostApp(container));

        // No pending match: no dialog on screen.
        expect(find.text('Połączenie profili muzyka'), findsNothing);

        // The verdict surfaces the pending match: the global host offers
        // the merge decision above whatever screen is open.
        notifier.emitProfileMatch(
          const PendingProfileMatch(
            sourceProfileId: 'local-uuid',
            matchedProfileId: 'master-uuid',
            name: 'Janek',
            role: 'Gitara',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Połączenie profili muzyka'), findsOneWidget);
        expect(find.textContaining("profil 'Janek (Gitara)'"), findsOneWidget);

        // The user confirms: the notifier receives the merge decision and
        // the dialog closes.
        await tester.tap(find.text('Połącz z istniejącym'));
        await tester.pumpAndSettle();
        expect(notifier.appliedMatches, hasLength(1));
        expect(
          notifier.appliedMatches.single.matchedProfileId,
          'master-uuid',
        );
        expect(find.text('Połączenie profili muzyka'), findsNothing);
      },
    );

    testWidgets(
      '"Użyj jako nowy profil" dismisses the pending match',
      (tester) async {
        final notifier = _FakeClientConnectionNotifier();
        final container = ProviderContainer(
          overrides: [
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(_hostApp(container));

        notifier.emitProfileMatch(
          const PendingProfileMatch(
            sourceProfileId: 'local-uuid',
            matchedProfileId: 'master-uuid',
            name: 'Janek',
            role: 'Gitara',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Połączenie profili muzyka'), findsOneWidget);

        await tester.tap(find.text('Użyj jako nowy profil'));
        await tester.pumpAndSettle();
        expect(notifier.dismissedMatches, hasLength(1));
        expect(notifier.appliedMatches, isEmpty);
        expect(find.text('Połączenie profili muzyka'), findsNothing);
      },
    );
  });
}

/// Polls through real async time until [probe] holds (the WebSocket
/// traffic in the handshake test is real, so a fake clock cannot be used).
Future<void> _until(
  bool Function() probe, {
  String Function()? diagnostic,
}) async {
  var attempts = 0;
  while (!probe() && attempts < 400) {
    attempts++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  final diag = diagnostic;
  final context = diag == null ? '' : '; status: ${diag()}';
  expect(probe(), isTrue,
      reason: 'the awaited condition was not met in time$context');
}

/// Test double for [ClientConnectionNotifier]: surfaces a pending profile
/// match through the public [ClientStatus] and records the user's merge
/// decision instead of touching the network.
class _FakeClientConnectionNotifier extends ClientConnectionNotifier {
  final List<PendingProfileMatch> appliedMatches = [];
  final List<PendingProfileMatch> dismissedMatches = [];

  @override
  Future<ClientStatus> build() async {
    return const ClientStatus(state: ClientConnectionState.connected);
  }

  /// Seam: surfaces a pending match (or clears it) in the status.
  void emitProfileMatch(PendingProfileMatch? match) {
    state = AsyncValue.data(
      (state.value ?? const ClientStatus()).copyWith(
        pendingProfileMatch: match,
      ),
    );
  }

  @override
  Future<void> applyProfileMatch() async {
    final match = state.value?.pendingProfileMatch;
    if (match == null) return;
    appliedMatches.add(match);
    emitProfileMatch(null);
  }

  @override
  Future<void> dismissProfileMatch() async {
    final match = state.value?.pendingProfileMatch;
    if (match == null) return;
    dismissedMatches.add(match);
    emitProfileMatch(null);
  }
}

/// A minimal app root with the global profile-merge dialog host above an
/// arbitrary screen: the dialog must be offered no matter which screen is
/// open.
Widget _hostApp(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: const Scaffold(body: Text('Dowolny ekran aplikacji')),
      builder: (context, child) => ProfileMergeDialogHost(
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
}

Future<MusicianProfileEntity> createProfile(
  AppDatabase database,
  String role,
  String name,
) async {
  final repository = MusicianProfileRepositoryImpl(database: database);
  return repository.createProfile(
    MusicianProfileEntity.newProfile(role: role, name: name),
  );
}

Future<void> insertSong(
  AppDatabase database,
  String id,
  String title,
  String lyrics,
) async {
  final now = DateTime(2026, 1, 1);
  await database
      .into(database.songs)
      .insert(
        SongsCompanion(
          id: Value(id),
          title: Value(title),
          lyrics: Value(lyrics),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );
}

Future<void> insertNote(
  AppDatabase database,
  String songId,
  String profileId,
  String note,
  DateTime updatedAt,
) async {
  await database
      .into(database.musicianNotes)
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

Future<void> insertChordSet(
  AppDatabase database,
  String songId,
  String key,
  String chords,
  List<String> defaultProfileIds,
) async {
  await database
      .into(database.chordSets)
      .insert(
        ChordSetsCompanion(
          songId: Value(songId),
          key: Value(key),
          capo: const Value(0),
          chords: Value(chords),
          isDefault: const Value(true),
          defaultProfileIds: Value(jsonEncode(defaultProfileIds)),
        ),
      );
}

Future<List<MusicianProfile>> profilesNamed(
  AppDatabase database,
  String name,
) async {
  final all = await database.select(database.musicianProfiles).get();
  return all.where((profile) => profile.name == name).toList();
}
