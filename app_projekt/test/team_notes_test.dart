import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/data/network_token_store.dart';
import 'package:app_projekt/features/network/domain/entities/team_note_entry.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/providers/team_notes_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';

/// Master double with a running session (no real server, no mDNS).
class _MasterRunningNotifier extends MasterServerNotifier {
  @override
  Future<MasterServerStatus> build() async =>
      const MasterServerStatus(isRunning: true);
}

/// Client double already connected to the master.
class _ClientConnectedNotifier extends ClientConnectionNotifier {
  @override
  Future<ClientStatus> build() async =>
      const ClientStatus(state: ClientConnectionState.connected);
}

final _ownProfile = MusicianProfileEntity(
  profileId: 'profile-own',
  role: 'Gitara',
  name: 'Marek',
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('TeamNoteEntry', () {
    test('round-trips through JSON', () {
      const entry = TeamNoteEntry(
        profileId: 'p1',
        name: 'Kasia',
        role: 'Wokal',
        note: 'Intro wolniej',
      );

      final decoded = TeamNoteEntry.tryFromJson(entry.toJson());

      expect(decoded, entry);
    });

    test('tryFromJson rejects rows without a usable author name', () {
      expect(TeamNoteEntry.tryFromJson(const {}), isNull);
      // No name at all.
      expect(
        TeamNoteEntry.tryFromJson({'profileId': 'p1', 'note': 'x'}),
        isNull,
      );
      // A blank name.
      expect(TeamNoteEntry.tryFromJson({'name': '   '}), isNull);
      // A non-string name must not throw (the row comes from another device).
      expect(
        TeamNoteEntry.tryFromJson({'name': 42, 'profileId': 'p1'}),
        isNull,
      );
    });

    test('tryFromJson degrades missing or mistyped fields to defaults', () {
      // A legacy sender without the role field.
      final entry = TeamNoteEntry.tryFromJson(
        {'profileId': 'p1', 'name': 'Kasia', 'note': 'x'},
      );
      expect(entry, isNotNull);
      expect(entry!.role, isEmpty);

      // A mistyped profileId degrades to null instead of throwing.
      final legacy = TeamNoteEntry.tryFromJson(
        {'profileId': 42, 'name': 'Piotr'},
      );
      expect(legacy, isNotNull);
      expect(legacy!.profileId, isNull);
      expect(legacy.note, isEmpty);
    });
  });

  group('TeamNotesView', () {
    testWidgets(
      'shows the offline hint when no session is active',
      (tester) async {
        // No overrides: the real notifiers build to their initial states —
        // master not running, client disconnected.
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark),
              home: Scaffold(
                body: TeamNotesView(
                  songId: 'song-1',
                  activeProfile: _ownProfile,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Notatki zespołu są widoczne podczas połączenia'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'shows the empty state in a session with no other notes',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            masterServerProvider.overrideWith(() => _MasterRunningNotifier()),
          ],
        );
        addTearDown(container.dispose);

        // Only the own profile has a note: it must not count as "team".
        container.read(teamNotesProvider.notifier).setForSong(
          'song-1',
          const [
            TeamNoteEntry(
              profileId: 'profile-own',
              name: 'Marek',
              role: 'Gitara',
              note: 'moja notatka',
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark),
              home: Scaffold(
                body: TeamNotesView(
                  songId: 'song-1',
                  activeProfile: _ownProfile,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Brak notatek od pozostałych członków'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'lists other members\' notes and hides the own profile',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            clientConnectionProvider.overrideWith(() => _ClientConnectedNotifier()),
          ],
        );
        addTearDown(container.dispose);

        container.read(teamNotesProvider.notifier).setForSong(
          'song-1',
          const [
            TeamNoteEntry(
              profileId: 'profile-other',
              name: 'Kasia',
              role: 'Wokal',
              note: 'Intro wolniej',
            ),
            TeamNoteEntry(
              profileId: 'profile-own',
              name: 'Marek',
              role: 'Gitara',
              note: 'moja notatka (musi zniknąć)',
            ),
            TeamNoteEntry(
              profileId: 'profile-empty',
              name: 'Piotr',
              role: 'Perkusja',
              note: '',
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(brightness: Brightness.dark),
              home: Scaffold(
                body: TeamNotesView(
                  songId: 'song-1',
                  activeProfile: _ownProfile,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // The other member's note is visible, with name and role.
        expect(find.text('Kasia (Wokal)'), findsOneWidget);
        expect(find.text('Intro wolniej'), findsOneWidget);

        // The own profile's note and the empty note are filtered out.
        expect(find.text('moja notatka (musi zniknąć)'), findsNothing);
        expect(find.text('Piotr (Perkusja)'), findsNothing);
      },
    );
  });

  group('master team-notes aggregation', () {
    test(
      'aggregates client note updates, broadcasts them to the other '
      'clients, and removes a participant\'s notes when it leaves',
      () async {
        final server = MasterServerService();
        String? lastMasterSongId;
        List<TeamNoteEntry>? lastMasterNotes;
        server.onTeamNotesChanged = (songId, notes) {
          lastMasterSongId = songId;
          lastMasterNotes = notes;
        };
        // Port 0: the OS assigns a free ephemeral port (the test never
        // fights a locally running master for 8765).
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
        });

        /// Connects [notifier] through the full password flow. The shared
        /// SharedPreferences mock is wiped of this server's credentials first:
        /// in production each device has its own store, but here the second
        /// client would otherwise reuse the token and password the first one
        /// saved for the same host:port and skip `awaitingPassword`.
        Future<void> connectWithPassword(
          ClientConnectionNotifier notifier,
        ) async {
          await NetworkTokenStore.clearServerToken(
            host: '127.0.0.1',
            port: port,
          );
          await NetworkTokenStore.clearServerPassword(
            host: '127.0.0.1',
            port: port,
          );
          await notifier.connectToServer(host: '127.0.0.1', port: port);
          await _until(
            () => notifier.state.value?.state ==
                ClientConnectionState.awaitingPassword,
            diagnostic: () => 'awaitingPassword: ${notifier.state.value?.state} err=${notifier.state.value?.errorMessage}',
          );
          await notifier.submitPassword('abc123');
          await _until(
            () => notifier.state.value?.state == ClientConnectionState.connected,
            diagnostic: () => 'connected: ${notifier.state.value?.state} err=${notifier.state.value?.errorMessage}',
          );
        }

        // --- Client A: publishes a note for song-1.
        final dbA = AppDatabase(NativeDatabase.memory());
        addTearDown(() => dbA.close());
        final notifierA = ClientConnectionNotifier();
        final containerA = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(dbA),
            clientConnectionProvider.overrideWith(() => notifierA),
          ],
        );
        addTearDown(containerA.dispose);
        containerA.read(clientConnectionProvider);

        // --- Client B: receives the broadcast.
        final dbB = AppDatabase(NativeDatabase.memory());
        addTearDown(() => dbB.close());
        final notifierB = ClientConnectionNotifier();
        final containerB = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(dbB),
            clientConnectionProvider.overrideWith(() => notifierB),
          ],
        );
        addTearDown(containerB.dispose);
        containerB.read(clientConnectionProvider);

        await connectWithPassword(notifierA);
        await connectWithPassword(notifierB);

        // A publishes its note for song-1.
        notifierA.sendNoteUpdate(
          songId: 'song-1',
          profileId: 'p-a',
          name: 'A',
          role: 'Gitara',
          note: 'notatka A',
        );

        // The master aggregates it for its own "Notatki zespołu" card.
        await _until(
          () => (lastMasterNotes?.length ?? 0) == 1,
          diagnostic: () => 'master notes: $lastMasterNotes clients=${server.clients.length}',
        );
        expect(lastMasterSongId, 'song-1');
        expect(lastMasterNotes!.single.note, 'notatka A');

        // B receives the broadcast into its own teamNotesProvider.
        await _until(
          () => (containerB.read(teamNotesProvider)['song-1']?.length ?? 0) == 1,
          diagnostic: () => 'B teamNotes: ${containerB.read(teamNotesProvider)}',
        );
        expect(
          containerB.read(teamNotesProvider)['song-1']!.single.name,
          'A',
        );

        // A leaves the session: the master removes its note and broadcasts
        // the empty state.
        await notifierA.disconnect();
        await _until(
          () => (lastMasterNotes?.isEmpty ?? false),
          diagnostic: () => 'master notes after leave: $lastMasterNotes',
        );
        expect(lastMasterSongId, 'song-1');

        await notifierB.disconnect();
      },
    );
  });
}

/// Polls through real async time until [probe] holds (the WebSocket link
/// needs a real dart:io event loop, hence plain `test(...)`).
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
  expect(probe(), isTrue, reason: 'the awaited condition was not met in time$context');
}
