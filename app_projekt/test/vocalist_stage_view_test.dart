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
import 'package:app_projekt/features/network/domain/entities/team_note_entry.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/providers/team_notes_provider.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/vocalist_stage_view.dart';

/// The fixture song's lyrics split into two slides on the `---` separator.
const String _lyrics = 'Zwrotka jedna\n---\nZwrotka dwa';
const String _songId = 'song-1';

/// A team note from another band member (visible on the team-notes tab).
const TeamNoteEntry _teamNote = TeamNoteEntry(
  profileId: 'profile-other',
  name: 'Marek',
  role: 'Gitara',
  note: 'Intro wolniej, drugi refren mocniej',
);

late AppDatabase database;
late MusicianProfileEntity profile;
late SongModel song;

/// Master double with a running session (no real server, no mDNS) — the same
/// pattern as team_notes_test.dart. Makes [TeamNotesView] show its content.
class _MasterRunningNotifier extends MasterServerNotifier {
  @override
  Future<MasterServerStatus> build() async =>
      const MasterServerStatus(isRunning: true);
}

/// Pumps [VocalistStageView] for the fixture song and profile, bridging the
/// app's `appDatabaseProvider` to the in-memory test database. The font-size
/// provider is left at its default (empty SharedPreferences → a fixed mode),
/// matching how the app behaves on first launch.
Future<void> _pumpStageView(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          body: VocalistStageView(song: song, activeProfile: profile),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps [VocalistStageView] with an ACTIVE session and one team note, so
/// both notes tabs (own + team) show real content for the font-size tests.
Future<void> _pumpStageViewWithSession(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(database),
      masterServerProvider.overrideWith(() => _MasterRunningNotifier()),
    ],
  );
  addTearDown(container.dispose);

  container.read(teamNotesProvider.notifier).setForSong(_songId, const [_teamNote]);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          body: VocalistStageView(song: song, activeProfile: profile),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The rendered font size of the first [Text] matching [finder].
double _fontSize(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).style!.fontSize!;

/// Whether [finder] resolves to a widget whose center is actually on-screen.
/// A `PageView` keeps adjacent pages alive in the tree, so a plain
/// `find.text(...)` would also match off-screen pages; this check proves the
/// element is on the currently visible page.
bool _isOnScreen(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) return false;
  final rect = tester.getRect(finder.first);
  final center = rect.center;
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return center.dx >= 0 &&
      center.dx <= size.width &&
      center.dy >= 0 &&
      center.dy <= size.height;
}

/// The [TextButton] backing the tab labelled [label] in the bottom PageTabBar.
/// The active tab is disabled (`onPressed == null`); inactive tabs navigate.
TextButton _tabButton(WidgetTester tester, String label) {
  return tester.widget<TextButton>(
    find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
  );
}

/// A fast upward fling from the middle of the screen: slides → notes.
Future<void> _swipeUp(WidgetTester tester) =>
    tester.flingFrom(const Offset(400, 300), const Offset(0, -300), 800);

/// A fast downward fling from the top handle bar: notes → slides.
Future<void> _swipeDown(WidgetTester tester) =>
    tester.flingFrom(const Offset(400, 24), const Offset(0, 300), 800);

/// Swipes the notes tabs toward the right-hand tab (team notes). The team-notes
/// tab sits to the RIGHT of own notes, so revealing it means dragging the
/// content leftward (a negative-x swipe) — "przesunięcie w prawo" in the sense
/// of moving to the right tab. The offset spans more than half a page, so the
/// [PageView] commits to that tab on release.
Future<void> _swipeToTeamNotes(WidgetTester tester) =>
    tester.dragFrom(const Offset(400, 300), const Offset(-500, 0));

/// Reads the stored note for the (songId, profileId) pair from the database.
Future<MusicianNote?> _getNote(String songId, String profileId) async {
  return await (database.select(database.musicianNotes)
        ..where(
          (n) => n.songId.equals(songId) & n.profileId.equals(profileId),
        ))
      .getSingleOrNull();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});

    database = AppDatabase(NativeDatabase.memory());
    profile = await MusicianProfileRepositoryImpl(database: database)
        .createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Kasia'),
        );
    song = SongModel(
      id: _songId,
      title: 'Ave Verum',
      lyrics: _lyrics,
      timeSignature: '4/4',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
  });

  tearDown(() async {
    await database.close();
  });

  group('VocalistStageView vertical navigation (slides ↔ notes)', () {
    testWidgets(
      'starts on the slides; swiping up opens the notes screen with both tabs',
      (tester) async {
        await _pumpStageView(tester);

        // Page 0: the slide deck is visible, the notes screen is not.
        expect(_isOnScreen(tester, find.text('Zwrotka jedna')), isTrue);
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isFalse);

        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // Page 1: the notes screen is visible with both tab labels, and the
        // own-notes tab (left) is active by default.
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isTrue);
        expect(find.text('Notatki wokalisty'), findsOneWidget);
        expect(find.text('Notatki zespołu'), findsOneWidget);
        expect(_tabButton(tester, 'Notatki wokalisty').onPressed, isNull);
        expect(_tabButton(tester, 'Notatki zespołu').onPressed, isNotNull);
      },
    );

    testWidgets(
      'swiping down from the notes screen returns to the slides',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isTrue);

        await _swipeDown(tester);
        await tester.pumpAndSettle();

        expect(_isOnScreen(tester, find.text('Zwrotka jedna')), isTrue);
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isFalse);
      },
    );

    testWidgets(
      'tapping the top return handle returns to the slides',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isTrue);

        await tester.tap(find.byIcon(Icons.arrow_upward));
        await tester.pumpAndSettle();

        expect(_isOnScreen(tester, find.text('Zwrotka jedna')), isTrue);
        expect(_isOnScreen(tester, find.text('NOTATKI WOKALISTY')), isFalse);
      },
    );
  });

  group('VocalistStageView notes tabs (own ↔ team)', () {
    testWidgets(
      'swiping right on the notes screen opens the team-notes tab',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // Own-notes tab is active before the swipe.
        expect(_tabButton(tester, 'Notatki wokalisty').onPressed, isNull);

        await _swipeToTeamNotes(tester);
        await tester.pumpAndSettle();

        // The team-notes tab is now active.
        expect(_tabButton(tester, 'Notatki zespołu').onPressed, isNull);
        expect(_tabButton(tester, 'Notatki wokalisty').onPressed, isNotNull);
      },
    );

    testWidgets(
      'tapping the bottom team-notes tab opens it too',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // Tap the (inactive) team-notes tab in the bottom bar.
        await tester.tap(find.text('Notatki zespołu'));
        await tester.pumpAndSettle();

        expect(_tabButton(tester, 'Notatki zespołu').onPressed, isNull);
        expect(_tabButton(tester, 'Notatki wokalisty').onPressed, isNotNull);
      },
    );
  });

  group('VocalistStageView own-notes editing (same as other roles)', () {
    testWidgets(
      'saving a vocalist note stores it for the (songId, profileId) pair',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // The own-notes card starts empty (the hint is visible).
        expect(
          _isOnScreen(tester, find.textContaining('Brak notatek')),
          isTrue,
        );

        // Open the editor via the discreet edit icon next to the header.
        await tester.tap(find.byIcon(Icons.edit_note_outlined));
        await tester.pumpAndSettle();
        expect(find.text('EDYCJA NOTATKI WOKALISTY'), findsOneWidget);

        const noteText = 'Intro wolniej, drugi refren mocniej';
        await tester.enterText(find.byType(TextField), noteText);
        await tester.tap(find.text('Zapisz'));
        await tester.pumpAndSettle();

        // The sheet closed and the note is shown on the card.
        expect(find.text('EDYCJA NOTATKI WOKALISTY'), findsNothing);
        expect(_isOnScreen(tester, find.text(noteText)), isTrue);

        // And it was persisted for this (songId, profileId) pair.
        final stored = await _getNote(_songId, profile.profileId);
        expect(stored, isNotNull);
        expect(stored!.note, noteText);
      },
    );
  });

  group('VocalistStageView font-size controls (independent slides vs notes)', () {
    testWidgets(
      'the slides page stays UI-free; the notes screen shows two font controls',
      (tester) async {
        await _pumpStageView(tester);

        // On the slides page there is no font-size control on screen (the
        // projected slide stays free of UI). The notes page may already be
        // built off-screen by the PageView's cache, so check visibility, not
        // tree presence.
        expect(_isOnScreen(tester, find.byIcon(Icons.slideshow)), isFalse);
        expect(_isOnScreen(tester, find.byIcon(Icons.notes)), isFalse);

        // Swipe up to the notes screen: both controls are in the top bar.
        await _swipeUp(tester);
        await tester.pumpAndSettle();

        expect(_isOnScreen(tester, find.byIcon(Icons.slideshow)), isTrue);
        expect(_isOnScreen(tester, find.byIcon(Icons.notes)), isTrue);
      },
    );

    testWidgets(
      'changing the presentation size changes only the slide text',
      (tester) async {
        await _pumpStageViewWithSession(tester);

        // Baseline: the slide text is medium (18 px).
        expect(_fontSize(tester, find.text('Zwrotka jedna')), 18);

        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // The own-notes tab is on screen at the shared medium size (18 px).
        expect(_fontSize(tester, find.textContaining('Brak notatek')), 18);

        // Open the SLIDES (presentation) menu and choose veryLarge (32 px).
        await tester.tap(find.byIcon(Icons.slideshow));
        await tester.pumpAndSettle();
        expect(find.text('Bardzo duża'), findsOneWidget);

        await tester.tap(find.text('Bardzo duża'));
        await tester.pumpAndSettle();

        // The popup closed after the selection; the notes size is untouched.
        expect(find.text('Bardzo duża'), findsNothing);
        expect(_fontSize(tester, find.textContaining('Brak notatek')), 18);

        // Back to the slides: only the slide text grew.
        await _swipeDown(tester);
        await tester.pumpAndSettle();

        expect(_fontSize(tester, find.text('Zwrotka jedna')), 32);
      },
    );

    testWidgets(
      'changing the notes size changes only own and team note text',
      (tester) async {
        await _pumpStageViewWithSession(tester);

        // Baseline: the slide text is medium (18 px).
        expect(_fontSize(tester, find.text('Zwrotka jedna')), 18);

        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // Open the NOTES menu and choose veryLarge (32 px).
        await tester.tap(find.byIcon(Icons.notes));
        await tester.pumpAndSettle();
        expect(find.text('Bardzo duża'), findsOneWidget);

        await tester.tap(find.text('Bardzo duża'));
        await tester.pumpAndSettle();

        // The popup closed; the own notes follow the new size.
        expect(find.text('Bardzo duża'), findsNothing);
        expect(_fontSize(tester, find.textContaining('Brak notatek')), 32);

        // The team-notes tab follows the same setting.
        await _swipeToTeamNotes(tester);
        await tester.pumpAndSettle();
        expect(
          _fontSize(tester, find.text('Intro wolniej, drugi refren mocniej')),
          32,
        );

        // Back to the slides: the slide text is untouched.
        await _swipeDown(tester);
        await tester.pumpAndSettle();

        expect(_fontSize(tester, find.text('Zwrotka jedna')), 18);
      },
    );

    testWidgets(
      'a tap outside the font popup closes it',
      (tester) async {
        await _pumpStageView(tester);
        await _swipeUp(tester);
        await tester.pumpAndSettle();

        // Open the notes menu.
        await tester.tap(find.byIcon(Icons.notes));
        await tester.pumpAndSettle();
        expect(find.text('Bardzo duża'), findsOneWidget);

        // Tap the notes content area (outside the popup).
        await tester.tapAt(const Offset(400, 300));
        await tester.pumpAndSettle();

        expect(find.text('Bardzo duża'), findsNothing);
      },
    );
  });
}
