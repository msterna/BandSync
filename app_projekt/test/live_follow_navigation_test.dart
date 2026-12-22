// Live-follow navigation tests: repeated `live_song_changed` events from the
// master (5 songs in a row, the client taps nothing) must not stack routes —
// every change after the first replaces the open song viewer in place, so the
// stack stays `[/home, /song-viewer/<id>]` and a single back returns straight
// to the songbook. Slide updates (`live_slide_changed`) are fed to the
// `liveSlideTargetProvider` while the song is open.
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/live_follow_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  late AppDatabase db;
  late _FakeClientConnectionNotifier client;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    client = _FakeClientConnectionNotifier();
    addTearDown(() async => db.close());
  });

  // -- Harness ----------------------------------------------------------------

  /// Creates an active guitarist profile and pumps the real [MyApp] on top of
  /// the in-memory database and the fake client connection.
  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    final repository = MusicianProfileRepositoryImpl(database: db);
    final profile = await repository.createProfile(
      MusicianProfileEntity.newProfile(role: 'Gitara', name: 'Mik'),
    );
    await repository.setActiveProfile(profile.profileId);

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clientConnectionProvider.overrideWith(() => client),
        // Display-only badge: the test font is wider than the device font,
        // so the connected 'Połączono' label would overflow the fixed-width
        // app bar leading slot — unrelated to what these tests verify.
        networkBadgeProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> insertSong(String id, String title, String lyrics) async {
    final now = DateTime.now();
    await db
        .into(db.songs)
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

  // -- Tests ------------------------------------------------------------------

  testWidgets(
      'five consecutive live song changes keep a single song viewer on the stack',
      (tester) async {
    for (var i = 1; i <= 5; i++) {
      await insertSong('song-$i', 'Utwór $i', 'treść utworu $i');
    }
    await pumpApp(tester);
    // The songbook is the starting point.
    expect(find.text('Mik • Gitara'), findsOneWidget);

    // Five `live_song_changed` events in a row, each with a fresh event id.
    for (var i = 1; i <= 5; i++) {
      client.emit(
        ClientStatus(
          state: ClientConnectionState.connected,
          liveSongId: 'song-$i',
          liveSongEventId: i,
        ),
      );
      await tester.pumpAndSettle();
    }

    // Exactly one song viewer exists — including offstage ones: repeated
    // changes replace the open viewer instead of stacking another route.
    expect(find.byType(SongViewerScreen, skipOffstage: false), findsOneWidget);
    // The fifth song is the one on screen.
    expect(find.text('Utwór 5'), findsOneWidget);

    // A single back returns straight to the songbook — the stack never grew.
    await tester.tap(find.byTooltip('Wróć do Śpiewnika'));
    await tester.pumpAndSettle();
    expect(find.text('Mik • Gitara'), findsOneWidget);
    expect(find.byType(SongViewerScreen), findsNothing);
  });

  testWidgets('live slide update while the song is open feeds the slide target',
      (tester) async {
    await insertSong('song-1', 'Utwór 1', 'slajd 1\n---\nslajd 2');
    final container = await pumpApp(tester);

    // The master opens the song...
    client.emit(
      const ClientStatus(
        state: ClientConnectionState.connected,
        liveSongId: 'song-1',
        liveSongEventId: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SongViewerScreen), findsOneWidget);

    // ...then jumps to slide 2 (index 1) of the same song.
    client.emit(
      const ClientStatus(
        state: ClientConnectionState.connected,
        liveSongId: 'song-1',
        liveSongEventId: 1,
        liveSlideIndex: 1,
      ),
    );
    await tester.pumpAndSettle();

    final target = container.read(liveSlideTargetProvider);
    expect(target, isNotNull);
    expect(target!.songId, 'song-1');
    expect(target.slideIndex, 1);
  });
}

/// Test double for [ClientConnectionNotifier]: reports a connected status
/// without any network; [emit] pushes new statuses the way the real message
/// handlers do (`live_song_changed` / `live_slide_changed`).
class _FakeClientConnectionNotifier extends ClientConnectionNotifier {
  @override
  Future<ClientStatus> build() async {
    return const ClientStatus(state: ClientConnectionState.connected);
  }

  void emit(ClientStatus status) {
    state = AsyncData(status);
  }
}