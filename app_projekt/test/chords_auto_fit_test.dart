// Role view-settings and AUTO chord-fit regression tests:
//
// 1. `viewSettingsForRole` — the guitarist no longer has the
//    `Transpozycja` toggle (key, capo and bottom tabs only); the
//    instrumentalist keeps it.
// 2. AUTO font fit in `GuitaristView` / `InstrumentalistView` — with a
//    long chord line the fitted text must never cross the right screen
//    edge (no horizontal scrolling), and the transposition control must
//    only appear in the instrumentalist layout.
// 3. Very long (85-glyph) chord lines — on the real iPhone these lines
//    overflowed the screen in both orientations because the old 13 px
//    legibility floor was too high for them; the chord floor is now 6 px
//    and AUTO must fit them (no horizontal scrolling on the device).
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
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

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
    visibleProfileIds: [profile.profileId],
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
    visibleProfileIds: [profile.profileId],
    defaultProfileIds: [profile.profileId],
  );
}

/// A very long, realistic single chord line — exactly 85 characters of
/// single-space-separated chords, the shape of a real guitarist sheet
/// where a whole bar of chords sits on one line above the lyrics. At the
/// old 13 px floor an 85-glyph Menlo line (0.6 em/glyph) is ~663 px wide
/// and can never fit the 359 px portrait fit box, so AUTO had to clamp at
/// 13 px and the line spilled into a horizontal scroll on the real
/// device.
const String _veryLongChordLine =
    'Am G F E D C B Bm A G F E D C B Am G F E D C B Bm A G F E D C B Am G F E D C B Bm A G';

/// A long chord line that fits the narrow portrait fit box at the new 6 px
/// chord floor (exactly 59 characters: 359 / 59 = 6.08 px) — the longest
/// line the 1.0 em/glyph widget-test font can fit in portrait at the floor,
/// so it is the strongest deterministic portrait fit guard.
const String _portraitFitChordLine =
    'Am G F E D C B Bm A G F E D C B Am G F E D C B Bm A G F E D';

/// Wide iPhone (15 Pro) landscape: 852 x 393 logical px, Dynamic Island
/// left inset 59 px, notch right inset 20 px, home-indicator top/bottom
/// insets 34 px — the horizontal insets must not be counted as usable
/// width by the AUTO fit.
const Size _landscapeSize = Size(852, 393);
const EdgeInsets _landscapePadding =
    EdgeInsets.only(left: 59, right: 20, top: 34, bottom: 34);

/// Pumps [view] (GuitaristView / InstrumentalistView) on the wide
/// landscape iPhone viewport, wrapped in a SafeArea exactly like the real
/// [SongViewerScreen] does for non-vocalist roles. The font mode is forced
/// to AUTO via SharedPreferences. [textScaler] simulates the iOS system
/// text size (Dynamic Type) when set.
Future<void> _pumpLandscapeView(
  WidgetTester tester,
  AppDatabase database,
  Widget view, {
  TextScaler? textScaler,
}) async {
  tester.view.physicalSize = Size(
    _landscapeSize.width * _portraitPixelRatio,
    _landscapeSize.height * _portraitPixelRatio,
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
            builder: (context) {
              final data = MediaQuery.of(context);
              return MediaQuery(
                data: data.copyWith(
                  size: _landscapeSize,
                  padding: _landscapePadding,
                  textScaler: textScaler ?? data.textScaler,
                ),
                child: SafeArea(child: view),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps [view] (GuitaristView / InstrumentalistView) on the narrow
/// portrait iPhone viewport, wrapped in a SafeArea exactly like the real
/// [SongViewerScreen] does for non-vocalist roles (`Scaffold` ->
/// `SafeArea` -> cards). The font mode is forced to AUTO via
/// SharedPreferences. [textScaler] simulates the iOS system text size
/// (Dynamic Type) when set.
Future<void> _pumpPortraitView(
  WidgetTester tester,
  AppDatabase database,
  Widget view, {
  TextScaler? textScaler,
}) async {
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
            builder: (context) {
              final data = MediaQuery.of(context);
              return MediaQuery(
                data: data.copyWith(
                  size: _portraitSize,
                  padding: _portraitPadding,
                  textScaler: textScaler ?? data.textScaler,
                ),
                child: SafeArea(child: view),
              );
            },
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
      final settings = viewSettingsForRole('Gitara');
      expect(settings, contains(ProfileViewSetting.key));
      expect(settings, contains(ProfileViewSetting.capo));
      expect(settings, contains(ProfileViewSetting.bottomTabs));
      expect(settings, isNot(contains(ProfileViewSetting.transposition)));
      expect(settings, hasLength(3));
    });

    test('instrumentalist keeps the transposition toggle (no capo)', () {
      final settings = viewSettingsForRole('Instrument');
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
        viewSettingsForRole('Perkusja'),
        containsAll(const [ProfileViewSetting.bottomTabs]),
      );
      expect(viewSettingsForRole('Wokal'), isEmpty);
      expect(
        viewSettingsForRole('Realizator'),
        containsAll(const [ProfileViewSetting.bottomTabs]),
      );
    });
  });

  group('AUTO font fit for long chord lines', () {
    testWidgets('GuitaristView: chords fit the screen, no transposition',
        (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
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
      final profile = _profile('Instrument');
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
      final profile = _profile('Gitara');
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
      final profile = _profile('Instrument');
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
      final profile = _profile('Gitara');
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

  group('AUTO font fit for very long (85-glyph) chord lines', () {
    // Real-device observation this group guards (step 4B-9): on the real
    // iPhone the 65-90 glyph chord lines did not fit the screen width in
    // portrait OR landscape — the old 13 px legibility floor was above
    // the size a long line actually needs (Menlo is 0.6 em/glyph, so an
    // 85-glyph line needs only ~7 px for the 359 px portrait fit box),
    // AUTO clamped at 13 px, and the line spilled into the horizontal
    // scroll. The chord floor is now 6 px, so the binary search can
    // shrink to a size that genuinely fits.
    //
    // Font-metric caveat: the widget-test font is 1.0 em/glyph
    // (Ahem-like) — STRICTER than device Menlo. In that font the
    // 85-glyph line needs 359 / 85 = 4.2 px to fit portrait (below even
    // the new 6 px floor, so the fitted size lands ON the floor and the
    // line stays scrollable in the TEST only — on the device the same
    // line fits at ~7.03 px, no scroll) and 739 / 85 = 8.69 px to fit
    // landscape (a genuine fitted size, below 10 px).
    //
    // Fit boxes (screen - safe insets - 2 x 16 px card padding - 2 px
    // slack): portrait 393 - 32 - 2 = 359 px; landscape 852 - 59 - 20
    // - 32 - 2 = 739 px.

    ChordSetModel chordSetWith(MusicianProfileEntity profile, String chords) {
      return ChordSetModel(
        songId: 'song-1',
        key: 'Am',
        capo: 2,
        chords: chords,
        isDefault: true,
        visibleProfileIds: [profile.profileId],
        defaultProfileIds: [profile.profileId],
      );
    }

    /// The rendered font size of the chord line found by [finder].
    double renderedFontSize(WidgetTester tester, Finder finder) {
      final text = tester.widget<Text>(finder);
      return text.style!.fontSize!;
    }

    /// The horizontal scroll view inside the chords card's LyricsText
    /// (the [Scrollable] built by the [SingleChildScrollView] — that
    /// widget is stateless, its state lives on the [Scrollable]).
    ScrollableState chordsScrollView(WidgetTester tester) {
      return tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(LyricsText),
          matching: find.byType(Scrollable),
        ),
      );
    }

    test(
        'fitChordFontSize: 85-glyph line fits below 10 px in both fit boxes',
        () {
      // Portrait fit box: 359 / 85 = 4.2 px in the 1.0 em test font —
      // below the 6 px floor, so the result IS the floor. The old 13 px
      // floor is gone: the size dropped below 10 px.
      final portraitSize = LyricsText.fitChordFontSize(
        text: _veryLongChordLine,
        maxWidth: 359,
        maxHeight: 634,
      );
      expect(portraitSize, closeTo(6.0, 0.001));
      expect(portraitSize, lessThan(10.0));

      // Landscape fit box: 739 / 85 = 8.69 px — a genuine fitted size,
      // below 10 px and above the floor.
      final landscapeSize = LyricsText.fitChordFontSize(
        text: _veryLongChordLine,
        maxWidth: 739,
        maxHeight: 250,
      );
      expect(landscapeSize, lessThan(10.0));
      expect(landscapeSize, greaterThan(6.0));
    });

    testWidgets(
        'GuitaristView portrait: 85-glyph line drops to the 6 px floor '
        '(below the old 13 px)', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [chordSetWith(profile, _veryLongChordLine)],
          activeProfile: profile,
        ),
      );

      // The fitted size is the 6 px chord floor (359 / 85 = 4.2 px would
      // be needed in the 1.0 em test font) — far below the old 13 px
      // floor and below 10 px. On the device (Menlo 0.6 em) the same
      // line fits at ~7.03 px.
      final fontSize =
          renderedFontSize(tester, find.text(_veryLongChordLine));
      expect(fontSize, closeTo(6.0, 0.01));
      expect(fontSize, lessThan(10.0));

      // The line starts at the card's 16 px left margin...
      final renderBox =
          tester.renderObject(find.text(_veryLongChordLine)) as RenderBox;
      final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
      expect(leftEdge, closeTo(16.0, 0.5));

      // ...and in the TEST (1.0 em font, stricter than Menlo) it is
      // wider than the 359 px fit box, so the safety-net scroll view can
      // scroll; on the device the line fits and the extent is zero.
      expect(
        chordsScrollView(tester).position.maxScrollExtent,
        greaterThan(0),
      );

      await database.close();
    });

    testWidgets(
        'GuitaristView portrait: 59-glyph line fits 100% inside the '
        '16 px margins at a size below 10 px', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [chordSetWith(profile, _portraitFitChordLine)],
          activeProfile: profile,
        ),
      );

      // 359 / 59 = 6.08 px: below 10 px, above the floor — a genuine
      // fitted size.
      final fontSize =
          renderedFontSize(tester, find.text(_portraitFitChordLine));
      expect(fontSize, lessThan(10.0));
      expect(fontSize, greaterThan(6.0));

      // The line TOGETHER WITH ITS 16 px margins on both sides fits
      // 100% on the 393 px screen.
      _expectTextWithinMargins(
        tester,
        find.text(_portraitFitChordLine),
        16,
        what: 'chord line',
      );

      // Zero horizontal scroll extent: the margins cannot be dragged off
      // the screen edge.
      expect(chordsScrollView(tester).position.maxScrollExtent, 0);

      await database.close();
    });

    testWidgets(
        'GuitaristView landscape: 85-glyph line fits 100% on the 852 px '
        'screen at a size below 10 px', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpLandscapeView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [chordSetWith(profile, _veryLongChordLine)],
          activeProfile: profile,
        ),
      );

      // 739 / 85 = 8.69 px: below 10 px, above the floor.
      final fontSize =
          renderedFontSize(tester, find.text(_veryLongChordLine));
      expect(fontSize, lessThan(10.0));
      expect(fontSize, greaterThan(6.0));

      // Inside the card's 16 px margins...
      _expectTextWithinMargins(
        tester,
        find.text(_veryLongChordLine),
        16,
        what: 'chord line',
      );

      // ...and fully to the RIGHT of the Dynamic Island safe edge: the
      // line may not run under the 59 px island inset.
      final renderBox =
          tester.renderObject(find.text(_veryLongChordLine)) as RenderBox;
      final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
      expect(
        leftEdge,
        greaterThanOrEqualTo(_landscapePadding.left + 16 - 0.5),
        reason: 'chord line left edge at $leftEdge px is under the '
            '${_landscapePadding.left} px Dynamic Island inset',
      );

      // Zero horizontal scroll extent in the fitted landscape layout.
      expect(chordsScrollView(tester).position.maxScrollExtent, 0);

      await database.close();
    });
  });

  group('AUTO font fit with the iOS system text size increased (1.4x)', () {
    // Regression for the real-iPhone overflow: a [Text] without an
    // explicit `textScaler` picks up `MediaQuery.textScalerOf(context)` —
    // the iOS system Dynamic Type scaler — at render time, while the AUTO
    // [TextPainter] fit was computed unscaled. On an iPhone with an
    // increased text size (1.4x) the fitted chords / continuous lyrics
    // were rendered 40% larger than the fit and crossed the screen
    // edges. In AUTO mode the rendered text is now pinned to
    // `TextScaler.noScaling`, so the fitted size survives the system
    // setting unchanged in both orientations.

    /// The horizontal scroll view inside the chords card's LyricsText
    /// (the [Scrollable] built by the [SingleChildScrollView]).
    ScrollableState chordsScrollView(WidgetTester tester) {
      return tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(LyricsText),
          matching: find.byType(Scrollable),
        ),
      );
    }

    testWidgets(
        'GuitaristView portrait: 59-glyph chord line still fits 100% inside '
        'the 16 px margins, unscaled', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [
            ChordSetModel(
              songId: 'song-1',
              key: 'Am',
              capo: 2,
              chords: _portraitFitChordLine,
              isDefault: true,
              visibleProfileIds: [profile.profileId],
              defaultProfileIds: [profile.profileId],
            ),
          ],
          activeProfile: profile,
        ),
        textScaler: const TextScaler.linear(1.4),
      );

      // The fitted size is the same unscaled fit as without Dynamic Type
      // (359 / 59 = 6.08 px) — the 1.4x system scaler must not have grown
      // the render on top of the fit. (Tolerance: the AUTO binary search
      // converges from below, within (96 - 6) / 2^12 ≈ 0.022 px of the
      // exact boundary.)
      final text = tester.widget<Text>(find.text(_portraitFitChordLine));
      expect(text.style!.fontSize, closeTo(359 / 59, 0.03));

      // ...and the rendered text is pinned to the unscaled scaler (the
      // direct contract this group guards).
      expect(text.textScaler, TextScaler.noScaling);

      // The line WITH ITS 16 px margins on both sides fits 100% on the
      // 393 px screen...
      _expectTextWithinMargins(
        tester,
        find.text(_portraitFitChordLine),
        16,
        what: 'chord line',
      );

      // ...and the horizontal safety net stays at zero extent.
      expect(chordsScrollView(tester).position.maxScrollExtent, 0);

      await database.close();
    });

    testWidgets(
        'GuitaristView portrait: continuous lyrics stay inside the 20 px '
        'margins', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpPortraitView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [
            ChordSetModel(
              songId: 'song-1',
              key: 'Am',
              capo: 2,
              chords: _portraitChordLine,
              isDefault: true,
              visibleProfileIds: [profile.profileId],
              defaultProfileIds: [profile.profileId],
            ),
          ],
          activeProfile: profile,
        ),
        textScaler: const TextScaler.linear(1.4),
      );

      // Drag from the chords card (page 1) to the continuous lyrics card
      // (page 0).
      await tester
          .drag(find.byType(DraggablePageView), const Offset(600, 0))
          .then((_) => tester.pumpAndSettle());

      final text =
          tester.widget<Text>(find.text('Długi wiersz do śpiewania\n\n'
              'Kolejny długi wiersz tu'));
      expect(text.textScaler, TextScaler.noScaling);

      // The fitted lyrics keep the full 20 px widget padding on both
      // sides — no character crosses the safe width.
      _expectTextWithinMargins(
        tester,
        find.text('Długi wiersz do śpiewania\n\nKolejny długi wiersz tu'),
        20,
        what: 'continuous lyrics',
      );

      await database.close();
    });

    testWidgets(
        'GuitaristView landscape: 85-glyph chord line stays in the safe '
        'rect with zero horizontal scroll', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final profile = _profile('Gitara');
      await _pumpLandscapeView(
        tester,
        database,
        GuitaristView(
          song: _portraitSong(),
          chordSets: [
            ChordSetModel(
              songId: 'song-1',
              key: 'Am',
              capo: 2,
              chords: _veryLongChordLine,
              isDefault: true,
              visibleProfileIds: [profile.profileId],
              defaultProfileIds: [profile.profileId],
            ),
          ],
          activeProfile: profile,
        ),
        textScaler: const TextScaler.linear(1.4),
      );

      final text = tester.widget<Text>(find.text(_veryLongChordLine));
      expect(text.textScaler, TextScaler.noScaling);
      // The fitted size is the unscaled 739 / 85 = 8.69 px — not the
      // 12.2 px a 1.4x-scaled measurement would have produced. (Tolerance
      // as in the portrait test: binary search converges from below,
      // within ≈ 0.022 px of the exact boundary.)
      expect(text.style!.fontSize, closeTo(739 / 85, 0.03));

      // Inside the card's 16 px margins...
      _expectTextWithinMargins(
        tester,
        find.text(_veryLongChordLine),
        16,
        what: 'chord line',
      );

      // ...and fully to the RIGHT of the Dynamic Island safe edge: the
      // line may not run under the 59 px island inset.
      final renderBox =
          tester.renderObject(find.text(_veryLongChordLine)) as RenderBox;
      final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
      expect(
        leftEdge,
        greaterThanOrEqualTo(_landscapePadding.left + 16 - 0.5),
        reason: 'chord line left edge at $leftEdge px is under the '
            '${_landscapePadding.left} px Dynamic Island inset',
      );

      // Zero horizontal scroll extent in the fitted landscape layout.
      expect(chordsScrollView(tester).position.maxScrollExtent, 0);

      await database.close();
    });
  });
}
