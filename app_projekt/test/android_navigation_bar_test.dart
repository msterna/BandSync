// Android 3-button navigation bar regression tests:
//
// On an Android phone with the classic 3-button navigation bar (Back /
// Home / Recents) the window carries a 48 px opaque bottom inset, so the
// safe area ends at `size.height - 48` (867 px on the 412 x 915 reference
// device). Fixed bottom chrome must stay above that edge:
//
//  * the PageTabBar (Tekst / Akordy / Notatki) at the bottom of the song
//    viewer (non-vocalist roles render it inside SafeArea),
//  * the alphabet index bar in the songbook (HomeScreen keeps the list
//    full-bleed at the bottom, so the bar lifts itself via
//    MediaQuery.viewPaddingOf(context).bottom),
//  * the action buttons of the other main screens, which live inside
//    SafeArea (import) or in the top app bar (editor: "Zapisz").
//
// Each test pumps the real screen on an in-memory Drift database with a
// MediaQuery override simulating the Android insets:
// MediaQueryData(size: Size(412, 915), padding: EdgeInsets.only(top: 24,
// bottom: 48)).
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/import/presentation/screens/import_presentation_screen.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/home_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

/// Android phone with a 3-button navigation bar: 412 x 915 logical px,
/// 24 px status bar on top, 48 px navigation bar on the bottom.
const Size _androidSize = Size(412, 915);
const EdgeInsets _androidPadding = EdgeInsets.only(top: 24, bottom: 48);

/// Bottom edge of the safe area: 915 - 48. Nothing interactive may be
/// covered by the navigation bar below this line.
const double _safeBottom = 867.0;

const String _songId = 'song-1';
const String _songTitle = 'Adoracja Panu';

SongModel _song() {
  return SongModel(
    id: _songId,
    title: _songTitle,
    lyrics: 'line one\n---\nline two',
    timeSignature: '4/4',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

ChordSetModel _chordSet(MusicianProfileEntity profile) {
  return ChordSetModel(
    songId: _songId,
    key: 'Am',
    capo: 2,
    chords: 'Am G F E D C B Bm A',
    isDefault: true,
    defaultProfileIds: [profile.profileId],
  );
}

/// Pumps [screen] inside a MaterialApp whose viewport is 412 x 915 and whose
/// MediaQuery is overridden with the simulated Android insets, the same way
/// the framework delivers them from the window on a real device. On a real
/// phone the window padding lands in BOTH `padding` and `viewPadding`
/// (viewPadding additionally carries the keyboard insets, which are zero
/// here), so the override sets both — SafeArea reads `padding` while
/// `MediaQuery.viewPaddingOf(context)` reads `viewPadding`.
Future<void> _pumpAndroid(
  WidgetTester tester,
  AppDatabase database,
  Widget screen,
) async {
  tester.view.physicalSize = _androidSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQueryData(
              size: _androidSize,
              padding: _androidPadding,
              viewPadding: _androidPadding,
            ),
            child: screen,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Creates an active profile with [role] in [database].
Future<MusicianProfileEntity> _activateRole(
  AppDatabase database,
  String role,
) async {
  final profileRepository = MusicianProfileRepositoryImpl(database: database);
  final profile = await profileRepository.createProfile(
    MusicianProfileEntity.newProfile(role: role, name: 'Test'),
  );
  await profileRepository.setActiveProfile(profile.profileId);
  return profile;
}

/// Expects the bottom edge of every render box found by [finder] to lie at
/// or above the safe bottom edge (867 px) — i.e. not covered by the
/// 3-button navigation bar.
void _expectAboveNavigationBar(WidgetTester tester, Finder finder) {
  expect(finder, findsWidgets, reason: 'expected widget not found');
  for (final renderObject in tester.renderObjectList(finder)) {
    final renderBox = renderObject as RenderBox;
    final bottomEdge =
        renderBox.localToGlobal(Offset.zero).dy + renderBox.size.height;
    expect(
      bottomEdge,
      lessThanOrEqualTo(_safeBottom + 0.5),
      reason: 'bottom edge at $bottomEdge px but the safe area ends at '
          '$_safeBottom px — the 3-button navigation bar covers this '
          'element',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(const {});
  });

  group('SongViewerScreen on Android (3-button navigation bar)', () {
    testWidgets(
      'PageTabBar (Tekst / Akordy / Notatki) stays above the nav bar',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final profile = await _activateRole(database, 'Gitara');
        final songRepository = SongRepositoryImpl(database);
        await songRepository.insertSong(
          _song(),
          const [],
          [_chordSet(profile)],
          const [],
        );

        await _pumpAndroid(
          tester,
          database,
          SongViewerScreen(songId: _songId),
        );

        // The whole tab bar sits at the bottom of the SafeArea-wrapped
        // card column: its bottom edge may touch the safe edge, never go
        // below it.
        _expectAboveNavigationBar(tester, find.byType(PageTabBar));

        // Every tab label individually as well.
        for (final label in ['Tekst', 'Akordy', 'Notatki']) {
          _expectAboveNavigationBar(tester, find.text(label));
        }

        await database.close();
      },
    );

    testWidgets(
      'Realizator PageTabBar (Tekst / Notatki) stays above the nav bar',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _activateRole(database, 'Realizator');
        final songRepository = SongRepositoryImpl(database);
        await songRepository.insertSong(_song(), const [], const [], const []);

        await _pumpAndroid(
          tester,
          database,
          SongViewerScreen(songId: _songId),
        );

        // The Realizator layout lands on the Notatki card; its tab bar sits
        // at the bottom of the SafeArea-wrapped column like every other role.
        _expectAboveNavigationBar(tester, find.byType(PageTabBar));

        for (final label in ['Tekst', 'Notatki']) {
          _expectAboveNavigationBar(tester, find.text(label));
        }

        await database.close();
      },
    );
  });

  group('Songbook (HomeScreen) on Android (3-button navigation bar)', () {
    testWidgets(
      'the alphabet bar and its # letter stay above the nav bar',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _activateRole(database, 'Wokal');

        await _pumpAndroid(tester, database, const HomeScreen());

        // The songbook list scrolls full-bleed, but the fixed alphabet bar
        // on the right must end above the navigation bar — especially the
        // `#` letter at its bottom.
        _expectAboveNavigationBar(tester, find.text('#'));
        _expectAboveNavigationBar(tester, find.text('Z'));

        await database.close();
      },
    );
  });

  group('Other main screens on Android (3-button navigation bar)', () {
    testWidgets(
      'import screen: action buttons stay above the nav bar',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _activateRole(database, 'Wokal');

        await _pumpAndroid(
          tester,
          database,
          const ImportPresentationScreen(),
        );

        // The whole import form lives inside SafeArea: the file picker
        // card and the analyze button both end above the nav bar.
        _expectAboveNavigationBar(
          tester,
          find.text('Wybierz plik prezentacji PowerPoint'),
        );
        _expectAboveNavigationBar(tester, find.text('Analizuj prezentację'));

        await database.close();
      },
    );
  });
}
