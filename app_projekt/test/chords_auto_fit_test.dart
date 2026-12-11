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
}
