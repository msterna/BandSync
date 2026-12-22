// Widget tests for the songbook delete / multi-select feature:
//  * long press with the stage edit lock on shows the centered lock card
//    ("Dotknij, aby zamknąć") and a tap — on the card or on the barrier —
//    closes it,
//  * long press with the lock off opens the "Usuń" / "Zaznacz" menu,
//  * "Usuń" asks for confirmation and deletes the song,
//  * "Zaznacz" enters the multi-select mode with the song pre-selected,
//    expands the app bar and keeps it expanded,
//  * the select-all checkbox acts on the visible (filtered) songs,
//  * "Skasuj" bulk-deletes after confirmation and leaves the mode,
//  * "Anuluj" and the system back gesture leave the mode without deleting.
// drift re-exports `isNull`/`isNotNull`, which would clash with matcher's.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';
import 'package:app_projekt/main.dart' as app;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late SongRepositoryImpl repository;
  late ProviderContainer container;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase(NativeDatabase.memory());
    repository = SongRepositoryImpl(database);
    // Without an active profile the app redirects to the profile picker
    // instead of the songbook home screen.
    final profileRepository = MusicianProfileRepositoryImpl(database: database);
    final profile = await profileRepository.createProfile(
      MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Test'),
    );
    await profileRepository.setActiveProfile(profile.profileId);
  });

  tearDown(() async {
    await database.close();
  });

  Future<SongModel> addSong(String title) async {
    final song = SongModel.create(
      title: title,
      lyrics: 'lyrics of $title',
      bpm: 80,
    );
    await repository.insertSong(song, const [], const [], const []);
    return song;
  }

  Future<void> pumpApp(WidgetTester tester) async {
    // An explicit container lets a test pre-resolve async providers (e.g.
    // the stage edit lock) before a long press reads them synchronously.
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        networkBadgeProvider.overrideWithValue(null),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const app.MyApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Long-presses the tile of [title] and settles the resulting menu. The
  /// finder is scoped to a tile so a search field echoing the same text
  /// cannot make it ambiguous.
  Future<void> longPressSong(WidgetTester tester, String title) async {
    await tester.longPress(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text(title),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('stage edit lock on long press', () {
    testWidgets(
        'shows the centered lock card and closes on a card or barrier tap',
        (tester) async {
      // Flip the lock through the live store so the active-profile key set
      // up in setUp() survives (setMockInitialValues would wipe it).
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('stage_edit_lock', true);
      final song = await addSong('Alpha');
      await pumpApp(tester);
      // Resolve the async lock provider up front: the long-press handler
      // reads it synchronously, so a pending provider would look unlocked.
      await container.read(stageEditLockProvider.future);
      await tester.pumpAndSettle();

      await longPressSong(tester, 'Alpha');

      expect(find.text('Edycja zablokowana'), findsOneWidget);
      expect(find.text('Dotknij, aby zamknąć'), findsOneWidget);
      // The menu must NOT open while the lock is on.
      expect(find.text('Zaznacz'), findsNothing);
      // The lock card is centered over the dimmed songbook, not a
      // full-screen takeover: its center sits at the screen center.
      final cardCenter = tester.getCenter(
        find
            .ancestor(
              of: find.text('Edycja zablokowana'),
              matching: find.byType(Container),
            )
            .first,
      );
      final view = tester.view;
      final screenCenter = Offset(
        view.physicalSize.width / view.devicePixelRatio / 2.0,
        view.physicalSize.height / view.devicePixelRatio / 2.0,
      );
      expect((cardCenter - screenCenter).distance, lessThan(60.0));

      // Tapping anywhere on the card closes it.
      await tester.tap(find.text('Dotknij, aby zamknąć'));
      await tester.pumpAndSettle();
      expect(find.text('Edycja zablokowana'), findsNothing);

      // Tapping outside the card (the dimmed barrier) closes it too.
      await longPressSong(tester, 'Alpha');
      expect(find.text('Edycja zablokowana'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Edycja zablokowana'), findsNothing);

      // The song was not deleted.
      expect(await repository.getSongById(song.id), isNotNull);
    });
  });

  group('long press menu (lock off)', () {
    testWidgets('"Usuń" asks for confirmation and deletes the song',
        (tester) async {
      await addSong('Alpha');
      final beta = await addSong('Beta');
      await pumpApp(tester);

      await longPressSong(tester, 'Beta');
      expect(find.text('Usuń'), findsOneWidget);
      expect(find.text('Zaznacz'), findsOneWidget);

      await tester.tap(find.text('Usuń'));
      await tester.pumpAndSettle();
      expect(
        find.text('Czy na pewno chcesz usunąć utwór „Beta”?'),
        findsOneWidget,
      );

      await tester.tap(find.text('Usuń'));
      await tester.pumpAndSettle();

      expect(find.text('Beta'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(await repository.getSongById(beta.id), isNull);
    });

    testWidgets('"Anuluj" in the confirmation keeps the song',
        (tester) async {
      final alpha = await addSong('Alpha');
      await pumpApp(tester);

      await longPressSong(tester, 'Alpha');
      await tester.tap(find.text('Usuń'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();

      expect(find.text('Alpha'), findsOneWidget);
      expect(await repository.getSongById(alpha.id), isNotNull);
    });

    testWidgets('"Zaznacz" enters the mode with the song pre-selected',
        (tester) async {
      await addSong('Alpha');
      await addSong('Beta');
      await pumpApp(tester);

      await longPressSong(tester, 'Beta');
      await tester.tap(find.text('Zaznacz'));
      await tester.pumpAndSettle();

      // Selection app bar is active with the counter.
      expect(find.text('1 zaznaczone'), findsOneWidget);
      // The select-all control is a bare checkbox in the app bar; its label
      // lives in a tooltip, not as visible text.
      expect(find.text('Zaznacz/odznacz wszystko'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(Checkbox),
        ),
        findsOneWidget,
      );
      expect(find.text('Skasuj'), findsOneWidget);
      expect(find.text('Anuluj'), findsOneWidget);

      // Beta's tile checkbox is checked, Alpha's is not.
      final betaCheckbox = find.descendant(
        of: find.ancestor(
          of: find.text('Beta'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(Checkbox),
      );
      final alphaCheckbox = find.descendant(
        of: find.ancestor(
          of: find.text('Alpha'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(Checkbox),
      );
      expect(tester.widget<Checkbox>(betaCheckbox).value, isTrue);
      expect(tester.widget<Checkbox>(alphaCheckbox).value, isFalse);
    });
  });

  group('multi-select mode', () {
    Future<void> enterSelectionMode(WidgetTester tester, String title) async {
      await longPressSong(tester, title);
      await tester.tap(find.text('Zaznacz'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a tile toggles its selection', (tester) async {
      await addSong('Alpha');
      await addSong('Beta');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      // Tap the Beta tile (not its checkbox) to toggle it on.
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(find.text('2 zaznaczone'), findsOneWidget);

      // Tap again to toggle it off.
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(find.text('1 zaznaczone'), findsOneWidget);
    });

    testWidgets('a very narrow screen shows the minimal "(\$count)" counter',
        (tester) async {
      // Below the 360 px breakpoint the title drops the word and keeps only
      // the parenthesized count, so the number is never clipped.
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await addSong('Alpha');
      await addSong('Beta');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      expect(find.text('(1)'), findsOneWidget);
      expect(find.text('1 zaznaczone'), findsNothing);

      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(find.text('(2)'), findsOneWidget);
    });

    testWidgets('the select-all checkbox selects and clears all visible',
        (tester) async {
      await addSong('Alpha');
      await addSong('Beta');
      await addSong('Gamma');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      final selectAll = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(Checkbox),
      );
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('3 zaznaczone'), findsOneWidget);

      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('0 zaznaczone'), findsOneWidget);
    });

    testWidgets('"Skasuj" is disabled with 0 selected and deletes after '
        'confirmation', (tester) async {
      await addSong('Alpha');
      await addSong('Beta');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      final selectAll = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(Checkbox),
      );
      // Partial selection (Alpha only): the first tap selects everything.
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('2 zaznaczone'), findsOneWidget);

      // A second tap clears the selection -> Skasuj becomes greyed out.
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('0 zaznaczone'), findsOneWidget);
      final skasujButton = find.widgetWithText(TextButton, 'Skasuj');
      expect(tester.widget<TextButton>(skasujButton).enabled, isFalse);

      // Select everything and delete.
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('2 zaznaczone'), findsOneWidget);
      await tester.tap(skasujButton);
      await tester.pumpAndSettle();
      expect(
        find.text('Czy na pewno chcesz usunąć zaznaczone utwory (2)?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Skasuj').last);
      await tester.pumpAndSettle();

      // Songs gone, selection mode left, empty-list placeholder shown.
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Beta'), findsNothing);
      expect(find.text('2 zaznaczone'), findsNothing);
      expect(find.text('Spis treści jest pusty'), findsOneWidget);
      expect(await repository.getAllSongs(), isEmpty);
    });

    testWidgets('the select-all checkbox respects the search filter',
        (tester) async {
      await addSong('Alpha');
      await addSong('Beta');
      await addSong('Gamma');
      await pumpApp(tester);

      // Filter the list down to Alpha.
      await tester.enterText(find.byType(TextField), 'Alpha');
      await tester.pumpAndSettle();
      expect(find.text('Beta'), findsNothing);

      await enterSelectionMode(tester, 'Alpha');
      final selectAll = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(Checkbox),
      );
      // Alpha is the only visible song and already selected, so the first
      // tap clears the selection...
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('0 zaznaczone'), findsOneWidget);
      // ...and the second tap selects all VISIBLE songs only: the filtered
      // list holds just Alpha, not the other two songs in the database.
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(find.text('1 zaznaczone'), findsOneWidget);
    });

    testWidgets('"Anuluj" leaves the mode without deleting', (tester) async {
      final alpha = await addSong('Alpha');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();

      expect(find.text('1 zaznaczone'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(await repository.getSongById(alpha.id), isNotNull);
    });

    testWidgets('the back gesture leaves the mode without deleting',
        (tester) async {
      final alpha = await addSong('Alpha');
      await pumpApp(tester);
      await enterSelectionMode(tester, 'Alpha');

      // Simulate the system back button: PopScope blocks the pop while the
      // selection mode is active and exits the mode instead.
      final context = tester.element(find.text('Alpha'));
      await Navigator.maybePop(context);
      await tester.pumpAndSettle();

      expect(find.text('1 zaznaczone'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(await repository.getSongById(alpha.id), isNotNull);
    });

    testWidgets('entering the mode expands a collapsed app bar and keeps '
        'it open', (tester) async {
      await addSong('Alpha');
      await pumpApp(tester);

      // Collapse the app bar with the eye icon.
      await tester.tap(find.byIcon(Icons.visibility_off));
      await tester.pumpAndSettle();
      expect(find.text('Zaznacz/odznacz wszystko'), findsNothing);
      // The restore eye is shown while the bar is hidden.
      expect(find.byIcon(Icons.visibility), findsOneWidget);

      await enterSelectionMode(tester, 'Alpha');

      // The app bar came back on its own, with the selection controls and
      // no hide (eye-off) action — it cannot be collapsed while selecting.
      expect(find.text('1 zaznaczone'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(Checkbox),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.visibility_off), findsNothing);
      expect(find.byIcon(Icons.visibility), findsNothing);
    });
  });
}