// Landscape (Dynamic Island) safe-area regression tests:
//
// On an iPhone with a Dynamic Island the landscape window padding is
// asymmetric: the island side carries ~59 px, the opposite side ~20 px,
// plus the bottom home-indicator inset (21 px). The stage views must keep
// everything — the AUTO-sized lyrics/chords, the card headers
// (Tonacja/Capo/Transpozycja) and the bottom tab bar labels — fully inside
// the safe rectangle [padding.left, size.width - padding.right] so nothing
// slides under the island, in BOTH Landscape Left (island on the left) and
// Landscape Right (island on the right).
//
// The tests pump the real [SongViewerScreen] (Scaffold + AppBar + the
// SafeArea-wrapped role views) on an in-memory Drift database.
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
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

/// A long single chord line (55 chars) — wide enough that AUTO mode has to
/// fit the font against the card width, so the fitted line is the element
/// that must stay inside the safe rectangle.
const String _longChordLine =
    'Am G F E D C B Bm A G F E D C B Am G F E D C B Am G F E';

/// The song shown by the tests (the AppBar title and the card header share
/// its title).
const String _songId = 'song-1';
const String _songTitle = 'Adoracja Panu';

/// iPhone 15 Pro Max in landscape: 852 x 393 logical px.
const Size _landscapeSize = Size(852, 393);
const double _devicePixelRatio = 3.0;

/// Landscape Left: Dynamic Island on the left (59 px), home indicator side
/// on the right (20 px) + bottom inset (21 px).
const EdgeInsets _islandLeftPadding =
    EdgeInsets.only(left: 59, right: 20, bottom: 21);

/// Landscape Right: mirror image — island on the right.
const EdgeInsets _islandRightPadding =
    EdgeInsets.only(left: 20, right: 59, bottom: 21);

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
    chords: _longChordLine,
    isDefault: true,
    visibleProfileIds: [profile.profileId],
    defaultProfileIds: [profile.profileId],
  );
}

/// Pumps the real [SongViewerScreen] for [_songId] on an 852 x 393
/// landscape viewport with the asymmetric Dynamic Island [padding]. The
/// font mode is forced to AUTO via SharedPreferences. The song and the
/// chord set come from the in-memory database; [role] decides which layout
/// the screen renders. The padding is injected through a MediaQuery
/// override, the way a real landscape rotation would deliver it.
Future<void> _pumpLandscape(
  WidgetTester tester,
  AppDatabase database,
  String role,
  EdgeInsets padding,
) async {
  final profileRepository = MusicianProfileRepositoryImpl(database: database);
  final profile = await profileRepository.createProfile(
    MusicianProfileEntity.newProfile(role: role, name: 'Test'),
  );
  await profileRepository.setActiveProfile(profile.profileId);

  final songRepository = SongRepositoryImpl(database);
  await songRepository.insertSong(
    _song(),
    const [],
    [_chordSet(profile)],
    const [],
  );

  tester.view.physicalSize = Size(
    _landscapeSize.width * _devicePixelRatio,
    _landscapeSize.height * _devicePixelRatio,
  );
  tester.view.devicePixelRatio = _devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: _landscapeSize,
              padding: padding,
            ),
            child: SongViewerScreen(songId: _songId),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Expects every render box found by [finder] to lie fully inside the safe
/// rectangle [padding.left, size.width - padding.right] — i.e. none of them
/// overlaps the Dynamic Island area.
void _expectInsideSafeRect(
  WidgetTester tester,
  Finder finder,
  EdgeInsets padding,
) {
  expect(finder, findsWidgets, reason: 'expected widget not found');
  final safeLeft = padding.left;
  final safeRight = _landscapeSize.width - padding.right;

  for (final renderObject in tester.renderObjectList(finder)) {
    final renderBox = renderObject as RenderBox;
    final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
    final rightEdge = leftEdge + renderBox.size.width;

    expect(
      leftEdge,
      greaterThanOrEqualTo(safeLeft - 0.5),
      reason: 'left edge at $leftEdge px but the safe area starts at '
          '$safeLeft px — content overlaps the Dynamic Island',
    );
    expect(
      rightEdge,
      lessThanOrEqualTo(safeRight + 0.5),
      reason: 'right edge at $rightEdge px but the safe area ends at '
          '$safeRight px — content overlaps the Dynamic Island',
    );
  }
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

  group('GuitaristView in landscape (Dynamic Island)', () {
    for (final (label, padding) in [
      ('Landscape Left (island on the left)', _islandLeftPadding),
      ('Landscape Right (island on the right)', _islandRightPadding),
    ]) {
      testWidgets('$label: AUTO chords, header and tabs stay in the safe '
          'rect', (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _pumpLandscape(tester, database, 'Gitara', padding);

        // The AUTO-fitted chord line (the widest element of the layout)
        // stays fully inside the safe rectangle — under neither the
        // island nor the home-indicator side.
        expect(find.text(_longChordLine), findsOneWidget);
        _expectInsideSafeRect(tester, find.text(_longChordLine), padding);

        // The card header (song title + Tonacja/Capo line) as well. The
        // title also appears in the AppBar — both instances must stay
        // clear of the island.
        _expectInsideSafeRect(tester, find.text(_songTitle), padding);
        _expectInsideSafeRect(
          tester,
          find.text('Tonacja: Am   •   Capo: 2'),
          padding,
        );

        // The bottom tab bar labels do not slide under the island either.
        for (final label in ['Tekst', 'Akordy', 'Notatki']) {
          _expectInsideSafeRect(tester, find.text(label), padding);
        }

        await database.close();
      });
    }
  });

  group('ViolinistView in landscape (Dynamic Island)', () {
    for (final (label, padding) in [
      ('Landscape Left (island on the left)', _islandLeftPadding),
      ('Landscape Right (island on the right)', _islandRightPadding),
    ]) {
      testWidgets('$label: AUTO title words and the key stay in the safe '
          'rect', (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _pumpLandscape(tester, database, 'Skrzypce', padding);

        // The 2D-AUTO-scaled title (one word per line, the longest word
        // filling the card width) does not reach the island area.
        expect(find.text('Adoracja\nPanu'), findsOneWidget);
        _expectInsideSafeRect(tester, find.text('Adoracja\nPanu'), padding);

        // The large "Tonacja" line on top of the title card.
        _expectInsideSafeRect(tester, find.text('Tonacja: Am'), padding);

        // The bottom tab bar labels stay inside the safe rectangle.
        for (final label in ['Tekst', 'Tytuł', 'Notatki']) {
          _expectInsideSafeRect(tester, find.text(label), padding);
        }

        await database.close();
      });
    }
  });
}
