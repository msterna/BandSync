// Regression tests for the chord-set profile assignment list:
//
// 1. Both profile sections ("Wyświetlaj dla" and "Domyślny dla") offer only
//    profiles whose role displays chords (Gitara and every instrument role,
//    including the legacy names "Gitarzysta" / "Instrumentalista"); Wokal,
//    Perkusja, Skrzypce and Realizator profiles are hidden. Each offered
//    profile therefore appears twice (once per section).
// 2. Empty state: when no chord-capable profile exists the section shows a
//    readable hint instead of an empty chip row.
// 3. Backward compatibility: a song whose chord set already references a
//    vocal profile id (older database / import) opens in the editor without
//    throwing and simply hides that profile from the list.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/song_editor/presentation/screens/song_editor_screen.dart';
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  /// Pumps the real app on an in-memory database with the given profiles;
  /// the first one becomes active. Returns the database for direct row
  /// assertions and inserts.
  Future<AppDatabase> pumpApp(
    WidgetTester tester, {
    required List<MusicianProfileEntity> profiles,
  }) async {
    final database = AppDatabase(NativeDatabase.memory());
    final repository = MusicianProfileRepositoryImpl(database: database);
    for (final profile in profiles) {
      await repository.createProfile(profile);
    }
    if (profiles.isNotEmpty) {
      await repository.setActiveProfile(profiles.first.profileId);
    }

    // Tall test surface so the whole editor — including the
    // "+ Dodaj zestaw akordów" button, which sits below the fold on the
    // default 800x600 surface — is visible without scrolling. (The tree
    // contains several Scrollables, so scrollUntilVisible's default
    // find.byType(Scrollable) would not resolve to a single one.)
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    // The songbook app bar is up; the `+` action opens the new-song editor.
    expect(find.byIcon(Icons.add), findsOneWidget);
    return database;
  }

  Future<void> openNewSongEditor(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Nowy utwór'), findsOneWidget);
  }

  Future<void> addChordSet(WidgetTester tester) async {
    await tester.tap(find.text('+ Dodaj zestaw akordów'));
    await tester.pumpAndSettle();
  }

  group('Chord set profile assignment', () {
    testWidgets(
      'offers only Gitara and instrument profiles (incl. legacy names), hides the rest',
      (tester) async {
        final database = await pumpApp(
          tester,
          profiles: [
            MusicianProfileEntity.newProfile(role: 'Gitara', name: 'Gitara A'),
            MusicianProfileEntity.newProfile(
              role: 'Instrument',
              name: 'Instrument B',
            ),
            MusicianProfileEntity.newProfile(
              role: 'Gitarzysta',
              name: 'Legacy G',
            ),
            MusicianProfileEntity.newProfile(
              role: 'Instrumentalista',
              name: 'Legacy I',
            ),
            MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Wokal C'),
            MusicianProfileEntity.newProfile(
              role: 'Perkusja',
              name: 'Perkusja D',
            ),
            MusicianProfileEntity.newProfile(
              role: 'Skrzypce',
              name: 'Skrzypce E',
            ),
            MusicianProfileEntity.newProfile(
              role: 'Realizator',
              name: 'Realizator F',
            ),
          ],
        );

        await openNewSongEditor(tester);
        await addChordSet(tester);

        // Chord-capable roles are offered in both sections (hence twice);
        // legacy names normalized.
        expect(find.text('Gitara A (Gitara)'), findsNWidgets(2));
        expect(find.text('Instrument B (Instrument)'), findsNWidgets(2));
        expect(find.text('Legacy G (Gitara)'), findsNWidgets(2));
        expect(find.text('Legacy I (Instrument)'), findsNWidgets(2));

        // Roles without a chord view stay hidden in both sections.
        expect(find.text('Wokal C (Wokal)'), findsNothing);
        expect(find.text('Perkusja D (Perkusja)'), findsNothing);
        expect(find.text('Skrzypce E (Skrzypce)'), findsNothing);
        expect(find.text('Realizator F (Realizator)'), findsNothing);

        await database.close();
      },
    );

    testWidgets(
      'shows the empty-state hint when no chord-capable profile exists',
      (tester) async {
        final database = await pumpApp(
          tester,
          profiles: [
            MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Wokal C'),
            MusicianProfileEntity.newProfile(
              role: 'Perkusja',
              name: 'Perkusja D',
            ),
          ],
        );

        await openNewSongEditor(tester);

        // The active profile is Wokal, so the chord section starts locked
        // and "+ Dodaj zestaw akordów" is disabled; unlock it first.
        await tester.tap(find.text('Odblokuj'));
        await tester.pumpAndSettle();

        await addChordSet(tester);

        expect(
          find.text('Brak profili z obsługą akordów (Gitara, Instrument).'),
          findsOneWidget,
        );

        await database.close();
      },
    );

    testWidgets(
      'opens a song with a stale vocal profile id without error and hides it',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Gitara', name: 'Gitara A'),
        );
        await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Wokal C'),
        );

        // Simulate an older song whose chord set references the vocal profile.
        final rows = await database.select(database.musicianProfiles).get();
        final vocalId = rows.singleWhere((p) => p.role == 'Wokal').profileId;
        final gitaraId = rows.singleWhere((p) => p.role == 'Gitara').profileId;
        await repository.setActiveProfile(gitaraId);

        // The song must be in the database before the editor widget is
        // built; runAsync lets the writes finish outside fake-async.
        await tester.runAsync(() async {
          final now = DateTime.now();
          await database.into(database.songs).insert(
            SongsCompanion.insert(
              id: 'song-stale',
              title: 'Stary utwór',
              lyrics: '',
              createdAt: now,
              updatedAt: now,
            ),
          );
          await database.into(database.chordSets).insert(
            ChordSetsCompanion.insert(
              songId: 'song-stale',
              key: 'C',
              capo: 0,
              chords: '',
              isDefault: true,
              defaultProfileIds: Value('["$vocalId"]'),
            ),
          );
        });

        // Pump the editor directly instead of navigating through GoRouter:
        // context.push() only completes when the route is popped, which never
        // happens in a test.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(database)],
            child: const MaterialApp(home: SongEditorScreen(songId: 'song-stale')),
          ),
        );

        // The editor loads asynchronously (spinner while the DB read is in
        // flight), so pump short frames instead of an unconditional
        // pumpAndSettle.
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        // The editor opened with the chord set loaded; both profile sections
        // are present, the stale vocal id is not offered as a chip and did
        // not break the screen.
        expect(find.text('Edytor utworu'), findsOneWidget);
        expect(find.text('Wyświetlaj dla:'), findsOneWidget);
        expect(find.text('Domyślny dla:'), findsOneWidget);
        expect(find.text('Gitara A (Gitara)'), findsNWidgets(2));
        expect(find.text('Wokal C (Wokal)'), findsNothing);

        await database.close();
      },
    );
  });
}
