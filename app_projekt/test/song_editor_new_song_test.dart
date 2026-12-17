// Regression tests for the "new song" flow (bugfix 2026-12-17):
//
// 1. Reopening "+ Nowy utwór" after saving a song must show an empty form —
//    the editor state used to live on in the non-auto-disposed
//    `songEditorProvider(null)`, pre-filling the form with the last saved
//    song (including its id), so a second save overwrote that song instead
//    of creating a new database row.
// 2. The back-button guard: leaving with unsaved changes asks for
//    confirmation; leaving a clean form pops immediately (the PopScope
//    `canPop` flag was inverted).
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
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  /// Pumps the real app on an in-memory database with one active guitarist
  /// profile, so startup lands on the songbook. Returns the database for
  /// direct row assertions.
  Future<AppDatabase> pumpApp(WidgetTester tester) async {
    final database = AppDatabase(NativeDatabase.memory());
    final repository = MusicianProfileRepositoryImpl(database: database);
    final profile = await repository.createProfile(
      MusicianProfileEntity.newProfile(role: 'Gitara', name: 'Gitarzysta'),
    );
    await repository.setActiveProfile(profile.profileId);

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

  Finder fieldByLabel(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );

  Finder fieldByHint(String hint) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == hint,
      );

  String fieldText(WidgetTester tester, Finder finder) =>
      tester.widget<TextField>(finder).controller?.text ?? '';

  Future<void> openNewSongEditor(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Nowy utwór'), findsOneWidget);
  }

  Future<void> saveFromEditor(WidgetTester tester) async {
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
  }

  /// Simulates the system back button while the new-song editor is open.
  /// Uses a context from inside the editor because the tree contains more
  /// than one [Navigator] and only the enclosing one owns the editor route.
  Future<void> systemBack(WidgetTester tester) async {
    final context = tester.element(find.text('Nowy utwór'));
    await Navigator.maybePop(context);
    await tester.pumpAndSettle();
  }

  group('New song editor lifecycle', () {
    testWidgets(
      'reopening "+ Nowy utwór" after a save shows an empty form and saves a new row',
      (tester) async {
        final database = await pumpApp(tester);

        // --- First song: open the editor, fill in the title, save.
        await openNewSongEditor(tester);
        await tester.enterText(
          fieldByLabel('Tytuł główny *'),
          'Pierwszy utwór',
        );
        await saveFromEditor(tester);

        // Back on the songbook with the new song listed.
        expect(find.text('Pierwszy utwór'), findsOneWidget);

        final firstRows = await (database.select(database.songs)
              ..where((s) => s.title.equals('Pierwszy utwór')))
            .get();
        expect(firstRows, hasLength(1));
        final firstSongId = firstRows.single.id;

        // --- Reopen the new-song editor: every field must be empty.
        await openNewSongEditor(tester);

        expect(fieldText(tester, fieldByLabel('Tytuł główny *')), isEmpty);
        expect(fieldText(tester, fieldByHint('Słowa piosenki…')), isEmpty);
        expect(fieldText(tester, fieldByLabel('Tempo (BPM)')), isEmpty);
        expect(fieldText(tester, fieldByLabel('Metrum')), '4/4');
        expect(
          find.text(
            'Brak zestawów akordów. Dodaj zestaw, aby zapisać tonację i akordy.',
          ),
          findsOneWidget,
        );
        expect(find.text('Brak tagów.'), findsOneWidget);

        // --- Save a second song: it must be a new database row, not an
        // overwrite of the first one.
        await tester.enterText(
          fieldByLabel('Tytuł główny *'),
          'Drugi utwór',
        );
        await saveFromEditor(tester);

        expect(find.text('Drugi utwór'), findsOneWidget);
        final allSongs = await database.select(database.songs).get();
        expect(allSongs.where((s) => s.id == firstSongId), hasLength(1));
        expect(
          allSongs.singleWhere((s) => s.id == firstSongId).title,
          'Pierwszy utwór',
        );
        expect(allSongs.where((s) => s.title == 'Drugi utwór'), hasLength(1));

        await database.close();
      },
    );

    testWidgets(
      'back with unsaved changes asks for confirmation; discarding loses the draft',
      (tester) async {
        final database = await pumpApp(tester);

        await openNewSongEditor(tester);
        await tester.enterText(
          fieldByLabel('Tytuł główny *'),
          'Niezapisany szkic',
        );
        // Let the screen rebuild so PopScope picks up canPop: false.
        await tester.pumpAndSettle();

        // System back is intercepted: the discard dialog appears.
        await systemBack(tester);
        expect(find.text('Niezapisane zmiany'), findsOneWidget);

        // "Anuluj" keeps the user in the editor with the draft intact.
        await tester.tap(find.text('Anuluj'));
        await tester.pumpAndSettle();
        expect(find.text('Nowy utwór'), findsOneWidget);
        expect(
          fieldText(tester, fieldByLabel('Tytuł główny *')),
          'Niezapisany szkic',
        );

        // Back again, this time confirm the discard.
        await systemBack(tester);
        expect(find.text('Niezapisane zmiany'), findsOneWidget);
        await tester.tap(find.text('Wyjdź bez zapisu'));
        await tester.pumpAndSettle();

        // Back on the songbook; nothing was saved.
        expect(find.byIcon(Icons.add), findsOneWidget);
        final rows = await (database.select(database.songs)
              ..where((s) => s.title.equals('Niezapisany szkic')))
            .get();
        expect(rows, isEmpty);

        // Reopening the editor shows a clean form (the draft was discarded).
        await openNewSongEditor(tester);
        expect(fieldText(tester, fieldByLabel('Tytuł główny *')), isEmpty);

        await database.close();
      },
    );

    testWidgets(
      'back on a clean form pops immediately without the discard dialog',
      (tester) async {
        final database = await pumpApp(tester);

        await openNewSongEditor(tester);

        // Straight back to the songbook, no confirmation dialog.
        await systemBack(tester);

        expect(find.text('Niezapisane zmiany'), findsNothing);
        expect(find.byIcon(Icons.add), findsOneWidget);

        await database.close();
      },
    );
  });
}
