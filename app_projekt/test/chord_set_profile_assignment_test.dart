// Chord-set profile assignment (Etap 1) — widget tests for the two new
// per-chord-set profile sections:
//
// 1. "Wyświetlaj dla" (visibility) and "Domyślny dla" (per-profile default)
//    selections survive editing the Tonacja / Akordy fields of the same set.
// 2. "Domyślny dla" is mutually exclusive for the same profile across the
//    song's chord sets: marking a profile as default in one set removes it
//    from the others (while keeping its visibility there).
// 3. The new "Wyświetlaj dla" list is persisted on save and read back through
//    the editor's load path.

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
import 'package:app_projekt/features/song_editor/data/repositories/song_editor_repository.dart';
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  /// Pumps the app with an in-memory database and one Gitara profile.
  /// Returns the database handle and the created profile's id.
  Future<(AppDatabase, String)> pumpApp(WidgetTester tester) async {
    final database = AppDatabase(NativeDatabase.memory());

    final repository = MusicianProfileRepositoryImpl(database: database);
    final profile = await repository.createProfile(
      MusicianProfileEntity.newProfile(role: 'Gitara', name: 'Gitara A'),
    );
    await repository.setActiveProfile(profile.profileId);

    // Tall test surface so the whole editor — including the
    // "+ Dodaj zestaw akordów" button and both profile sections, which sit
    // below the fold on the default 800x600 surface — is visible without
    // scrolling. (The tree contains several Scrollables, so
    // scrollUntilVisible's default find.byType(Scrollable) would not resolve
    // to a single one.)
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

    expect(find.byIcon(Icons.add), findsOneWidget);
    return (database, profile.profileId);
  }

  Finder fieldByLabel(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );

  Future<void> openNewSongEditor(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Nowy utwór'), findsOneWidget);
  }

  Future<void> addChordSet(WidgetTester tester) async {
    await tester.tap(find.text('+ Dodaj zestaw akordów'));
    await tester.pumpAndSettle();
  }

  /// The profile chip sections are behind a [FutureBuilder] that loads the
  /// profiles asynchronously; pump until they have rendered.
  Future<void> pumpForProfileSections(WidgetTester tester) async {
    for (var i = 0;
        i < 100 &&
            find.byKey(const ValueKey('chord-set-profile-visibility'))
                .evaluate()
                .isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('chord-set-profile-visibility')),
      findsWidgets,
    );
  }

  /// The [FilterChip] for [profileLabel] inside the section identified by
  /// [sectionKey], within chord set card [cardIndex]. The section key is not
  /// unique across cards, so the lookup is scoped to the card first.
  Finder chipInCardSection(
    int cardIndex,
    String sectionKey,
    String profileLabel,
  ) {
    final card = find.byKey(ValueKey('chord-set-$cardIndex'));
    final section = find.descendant(
      of: card,
      matching: find.byKey(ValueKey(sectionKey)),
    );
    return find.descendant(
      of: section,
      matching: find.byWidgetPredicate(
        (w) => w is FilterChip && (w.label as Text).data == profileLabel,
      ),
    );
  }

  bool chipSelected(WidgetTester tester, Finder finder) =>
      tester.widget<FilterChip>(finder).selected;

  const visibilityKey = 'chord-set-profile-visibility';
  const defaultKey = 'chord-set-profile-default';

  group('Chord set profile assignment (Etap 1)', () {
    testWidgets(
      'keeps "Wyświetlaj dla" and "Domyślny dla" selections when editing key and chords',
      (tester) async {
        final (database, _) = await pumpApp(tester);

        await openNewSongEditor(tester);
        await addChordSet(tester);
        await pumpForProfileSections(tester);

        // Select the profile in both sections. Marking it as default also
        // adds it to visibility, so after this tap both chips are selected.
        await tester.tap(
          chipInCardSection(0, defaultKey, 'Gitara A (Gitara)'),
        );
        await tester.pumpAndSettle();

        expect(chipSelected(tester, chipInCardSection(0, defaultKey, 'Gitara A (Gitara)')), isTrue);
        expect(chipSelected(tester, chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        // Edit the Tonacja field — must not wipe the selections.
        await tester.enterText(fieldByLabel('Tonacja'), 'F');
        await tester.pumpAndSettle();

        expect(chipSelected(tester, chipInCardSection(0, defaultKey, 'Gitara A (Gitara)')), isTrue);
        expect(chipSelected(tester, chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        // Edit the Akordy field — must not wipe the selections either.
        await tester.enterText(
          fieldByLabel('Akordy (spacje i wcięcia zachowane)'),
          'F C Dm',
        );
        await tester.pumpAndSettle();

        expect(chipSelected(tester, chipInCardSection(0, defaultKey, 'Gitara A (Gitara)')), isTrue);
        expect(chipSelected(tester, chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        await database.close();
      },
    );

    testWidgets(
      'mutually excludes "Domyślny dla" for the same profile across two sets',
      (tester) async {
        final (database, _) = await pumpApp(tester);

        await openNewSongEditor(tester);
        await addChordSet(tester); // set A (index 0)
        await addChordSet(tester); // set B (index 1)
        await pumpForProfileSections(tester);

        // Mark Gitara A as the default in set A.
        await tester.tap(chipInCardSection(0, defaultKey, 'Gitara A (Gitara)'));
        await tester.pumpAndSettle();

        expect(chipSelected(tester, chipInCardSection(0, defaultKey, 'Gitara A (Gitara)')), isTrue);
        expect(chipSelected(tester, chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        // Mark Gitara A as the default in set B: it must move out of set A's
        // defaults, but stay visible there.
        await tester.tap(chipInCardSection(1, defaultKey, 'Gitara A (Gitara)'));
        await tester.pumpAndSettle();

        // Set B now owns the default (and its visibility).
        expect(chipSelected(tester, chipInCardSection(1, defaultKey, 'Gitara A (Gitara)')), isTrue);
        expect(chipSelected(tester, chipInCardSection(1, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        // Set A lost the default but kept the visibility.
        expect(chipSelected(tester, chipInCardSection(0, defaultKey, 'Gitara A (Gitara)')), isFalse);
        expect(chipSelected(tester, chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)')), isTrue);

        await database.close();
      },
    );

    testWidgets(
      'persists "Wyświetlaj dla" on save and reads it back through the load path',
      (tester) async {
        final (database, gitaraId) = await pumpApp(tester);

        await openNewSongEditor(tester);
        await addChordSet(tester);
        await pumpForProfileSections(tester);

        // A chord set must have a key to be saved ("Każdy zestaw akordów musi
        // mieć tonację").
        await tester.enterText(fieldByLabel('Tonacja'), 'F');

        // Restrict visibility to Gitara A only.
        await tester.tap(chipInCardSection(0, visibilityKey, 'Gitara A (Gitara)'));
        await tester.pumpAndSettle();

        // Save the song through the UI.
        await tester.enterText(fieldByLabel('Tytuł główny *'), 'Utwór z widocznością');
        await tester.tap(find.text('Zapisz'));
        await tester.pumpAndSettle();

        // Back on the songbook with the new song listed.
        expect(find.text('Utwór z widocznością'), findsOneWidget);

        final rows = await (database.select(database.songs)
              ..where((s) => s.title.equals('Utwór z widocznością')))
            .get();
        expect(rows, hasLength(1));
        final songId = rows.single.id;

        // Read back through the editor's load path: the visibility list must
        // survive the round trip.
        final repository = SongEditorRepositoryImpl(database);
        final data = await repository.getSongEditData(songId);
        expect(data, isA<SongEditData>());
        expect(data!.chordSets.single.visibleProfileIds, [gitaraId]);

        await database.close();
      },
    );
  });
}
