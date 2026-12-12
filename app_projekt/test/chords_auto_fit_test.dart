// Role view-settings and AUTO chord-fit regression tests:
//
// 1. `viewSettingsForRole` — the guitarist no longer has the
//    `Transpozycja` toggle (key, capo and bottom tabs only); the
//    instrumentalist keeps it.
// 2. AUTO font fit in `GuitaristView` / `InstrumentalistView` — with a
//    long chord line the fitted text must never cross the right screen
//    edge (no horizontal scrolling), and the transposition control must
//    only appear in the instrumentalist layout.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/guitarist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/instrumentalist_view.dart';

/// A long single chord line (49 chars): wide enough that AUTO mode must
/// shrink the font far below the 96 px upper bound, yet narrow enough to
/// still fit at the 13 px legibility floor — so the fitted size (not the
/// scrollable fallback) is what has to respect the screen width.
const String _longChordLine =
    'Am G F E D C B Bm A G F E D C B Am G F E D C B Am G F E';

SongModel _song() {
  return SongModel(
    id: 'song-1',
    title: 'Test Song',
    lyrics: 'line one\n---\nline two',
    timeSignature: '4/4',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

MusicianProfileEntity _profile(String role) {
  return MusicianProfileEntity.newProfile(role: role, name: 'Test');
}

ChordSetModel _chordSet(MusicianProfileEntity profile) {
  return ChordSetModel(
    songId: 'song-1',
    key: 'Am',
    capo: 2,
    chords: _longChordLine,
    isDefault: true,
    defaultProfileIds: [profile.profileId],
  );
}

/// Pumps [view] (GuitaristView / InstrumentalistView) on an in-memory
/// database; the font mode is forced to AUTO via SharedPreferences. The
/// view is wrapped in a Scaffold like the real route builders do (the
/// transposition control's InkWell needs a Material ancestor).
Future<void> _pumpView(
  WidgetTester tester,
  AppDatabase database,
  Widget view,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(body: view),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The right edge of the rendered chord line must stay inside the screen
/// width (no horizontal scrolling in AUTO mode).
void _expectChordsWithinScreen(WidgetTester tester) {
  final screenLogicalWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final textFinder = find.text(_longChordLine);
  expect(textFinder, findsOneWidget);

  final renderBox = tester.renderObject(textFinder) as RenderBox;
  final rightEdge = renderBox.localToGlobal(Offset.zero).dx +
      renderBox.size.width;
  expect(
    rightEdge,
    lessThanOrEqualTo(screenLogicalWidth + 0.5),
    reason: 'chord line ends at $rightEdge px but the screen is '
        '$screenLogicalWidth px wide',
  );
}

/// Narrow iPhone (15 Pro) portrait: 393 x 852 logical px, Dynamic Island
/// top inset 59 px, home-indicator bottom inset 34 px, NO horizontal
/// insets — the only horizontal margins are the widget paddings.
const Size _portraitSize = Size(393, 852);
const EdgeInsets _portraitPadding = EdgeInsets.only(top: 59, bottom: 34);
const double _portraitPixelRatio = 3.0;

/// A chord line sized so that the AUTO binary search picks a genuinely
/// fitted size on the narrow portrait screen: 25 glyphs fit the 359 px
/// fit box (393 - 2 x 16 widget padding - 2 px slack) at 14.36 px — above
/// the 13 px legibility floor, far below the 96 px cap — so the line
/// fills the box edge to edge and only a correct margin subtraction keeps
/// it inside the 16 px card margins.
const String _portraitChordLine = 'Am G F E D C B Bm A G F E';

/// Lyrics with a 25-glyph longest line: AUTO fits it at 14.04 px (the
/// 351 px fit box of the 20 px-padded continuous lyrics card) instead of
/// falling back to wrapping at the legibility floor.
const String _portraitLyrics = 'Długi wiersz do śpiewania\n---\n'
    'Kolejny długi wiersz tu';

SongModel _portraitSong() {
  return SongModel(
    id: 'song-1',
    title: 'Test Song',
    lyrics: _portraitLyrics,
    timeSignature: '4/4',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

ChordSetModel _portraitChordSet(MusicianProfileEntity profile) {
  return ChordSetModel(
    songId: 'song-1',
    key: 'Am',
    capo: 2,
    chords: _portraitChordLine,
    isDefault: true,
    defaultProfileIds: [profile.profileId],
  );
}

/// Pumps [view] (GuitaristView / InstrumentalistView) on the narrow
/// portrait iPhone viewport, wrapped in a SafeArea exactly like the real
/// [SongViewerScreen] does for non-vocalist roles (`Scaffold` ->
/// `SafeArea` -> cards). The font mode is forced to AUTO via
/// SharedPreferences.
Future<void> _pumpPortraitView(
  WidgetTester tester,
  AppDatabase database,
  Widget view,
) async {
  tester.view.physicalSize = Size(
    _portraitSize.width * _portraitPixelRatio,
    _portraitSize.height * _portraitPixelRatio,
  );
  tester.view.devicePixelRatio = _portraitPixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: _portraitSize,
                padding: _portraitPadding,
              ),
              child: SafeArea(child: view),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Expects the text found by [finder] to sit inside
/// `[screenLeft + [margin], screenRight - [margin]]` — i.e. the text TOGETHER
/// WITH ITS widget margins on both sides fits 100% on the screen.
void _expectTextWithinMargins(
  WidgetTester tester,
  Finder finder,
  double margin, {
  required String what,
}) {
  expect(finder, findsOneWidget, reason: '$what not found');
  final renderBox = tester.renderObject(finder) as RenderBox;
  final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
  final rightEdge = leftEdge + renderBox.size.width;
  final screenLogicalWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;

  expect(
    leftEdge,
    greaterThanOrEqualTo(margin - 0.5),
    reason: '$what left edge at $leftEdge px but the left widget margin '
        'ends at $margin px — the text eats into the margin',
  );
  expect(
    rightEdge,
    lessThanOrEqualTo(screenLogicalWidth - margin + 0.5),
    reason: '$what right edge at $rightEdge px but the right widget '
        'margin starts at ${screenLogicalWidth - margin} px — the text '
        'crosses the screen edge',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // AUTO font-size mode for the widget tests.
    SharedPreferences.setMockInitialValues(
      const {'song_font_size_mode': 'auto'},
    );
  });

  group('viewSettingsForRole', () {
    test('guitarist has key, capo and bottom tabs — no transposition', () {
      final settings = viewSettingsForRole('Gitarzysta');
      expect(settings, contains(ProfileViewSetting.key));
      expect(settings, contains(ProfileViewSetting.capo));
      expect(settings, contains(ProfileViewSetting.bottomTabs));
      expect(settings, isNot(contains(ProfileViewSetting.transposition)));
      expect(settings, hasLength(3));
    });

    test('instrumentalist keeps the transposition toggle (no capo)', () {
      final settings = viewSettingsForRole('Instrumentalista');
      expect(settings, contains(ProfileViewSetting.key));
      expect(settings, contains(ProfileViewSetting.transposition));
      expect(settings, contains(ProfileViewSetting.bottomTabs));
      expect(settings, isNot(contains(ProfileViewSetting.capo)));
    });

    test('the other roles are unchanged', () {
      expect(viewSettingsForRole('Skrzypce'),
          containsAll(const [
            ProfileViewSetting.key,
            ProfileViewSetting.bottomTabs,
          ]));
      expect(
        viewSettingsForRole('Perkusista'),
        containsAll(const [ProfileViewSetting.bottomTabs]),
      );
      expect(viewSettingsForRole('Wokalista'), isEmpty);
      expect(viewSettingsForRole('Realizator'), isEmpty);
    });
  });

  group('AUTO font fit for long chord lines', () {
    testWidgets('GuitaristView: chords fit the screen, no transposition',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitarzysta');
      await _pumpView(
        tester,
        database,
        GuitaristView(
          song: _song(),
          chordSets: [_chordSet(profile)],
          activeProfile: profile,
        ),
      );

      // The chord line (the widest element) stays on screen: no
      // horizontal scrolling in AUTO mode.
      _expectChordsWithinScreen(tester);

      // The guitarist's card header shows the key and the capo, and no
      // transposition control at all.
      expect(find.text('Tonacja: Am   •   Capo: 2'), findsOneWidget);
      expect(find.text('Transpozycja'), findsNothing);

      await database.close();
    });

    testWidgets(
        'InstrumentalistView: chords fit the screen, transposition visible',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Instrumentalista');
      await _pumpView(
        tester,
        database,
        InstrumentalistView(
          song: _song(),
          chordSets: [_chordSet(profile)],
          activeProfile: profile,
        ),
      );

      // The chord line (the widest element) stays on screen: no
      // horizontal scrolling in AUTO mode.
      _expectChordsWithinScreen(tester);

      // The instrumentalist's card header shows the key (no capo) and the
      // transposition control.
      expect(find.text('Tonacja: Am'), findsOneWidget);
      expect(find.text('Capo: 2'), findsNothing);
      expect(find.text('Transpozycja'), findsOneWidget);

      await database.close();
    });
  });

  group('AUTO font fit on a narrow portrait iPhone (393 x 852)', () {
    // Device observation this group guards: on the real iPhone the fitted
    // chord line kept its LEFT margin but its right edge crossed the
    // screen edge by exactly the width of the margins — the fit box had
    // not subtracted the horizontal insets. Here the text must sit fully
    // inside the card margins, margins included, on the 393 px screen.

    testWidgets('GuitaristView: AUTO chords fit inside the 16 px margins',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitarzysta');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [_portraitChordSet(profile)],
          activeProfile: profile,
        ),
      );

      // Left edge >= 16 px (the card's left margin), right edge <= 377 px
      // (393 - the card's right margin): the line with BOTH margins
      // fits 100% on the screen.
      _expectTextWithinMargins(
        tester,
        find.text(_portraitChordLine),
        16,
        what: 'chord line',
      );

      // The card header (title + Tonacja/Capo) stays inside its own 16 px
      // margins as well.
      _expectTextWithinMargins(
        tester,
        find.text('Test Song'),
        16,
        what: 'card title',
      );
      _expectTextWithinMargins(
        tester,
        find.text('Tonacja: Am   •   Capo: 2'),
        16,
        what: 'key/capo header',
      );

      await database.close();
    });

    testWidgets(
        'InstrumentalistView: AUTO chords fit inside the 16 px margins',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Instrumentalista');
      await _pumpPortraitView(
        tester,
        database,
        InstrumentalistView(
          song: _portraitSong(),
          chordSets: [_portraitChordSet(profile)],
          activeProfile: profile,
        ),
      );

      _expectTextWithinMargins(
        tester,
        find.text(_portraitChordLine),
        16,
        what: 'chord line',
      );

      // The transposition control (taller header) must not push the
      // fitted line out of the margins either.
      expect(find.text('Transpozycja'), findsOneWidget);

      await database.close();
    });

    testWidgets(
        'GuitaristView: AUTO continuous lyrics fit inside the 20 px margins',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitarzysta');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [_portraitChordSet(profile)],
          activeProfile: profile,
        ),
      );

      // Drag from the chords card (page 1) to the continuous lyrics card
      // (page 0).
      await tester
          .drag(find.byType(DraggablePageView), const Offset(600, 0))
          .then((_) => tester.pumpAndSettle());

      // The continuous lyrics (separators removed) keep the full 20 px
      // widget padding on both sides.
      _expectTextWithinMargins(
        tester,
        find.text('Długi wiersz do śpiewania\n\nKolejny długi wiersz tu'),
        20,
        what: 'continuous lyrics',
      );

      await database.close();
    });
  });
}
