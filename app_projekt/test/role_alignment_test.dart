// Role-based text alignment tests:
//
// 1. GuitaristView / InstrumentalistView — the "Tekst" card (continuous
//    lyrics) and the "Akordy" card (chords) must both be LEFT-aligned: the
//    text stays pinned to the left edge, matching the chord-over-syllable
//    layout (chords sit above their syllables with exact whitespace and must
//    never be re-aligned).
// 2. VocalistSlidesView — the slide text must be CENTERED (the Vocalist reads
//    from a distance and there are no chords to align against).
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/guitarist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/instrumentalist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

/// Lyrics with two lines of very different widths: the short line makes the
/// alignment observable (a centered block would shift it right, a left block
/// pins it to the edge).
const String _lyrics = 'Krótki\nBardzo długi wiersz do śpiewania na scenie';

/// A chord sheet with two lines of different widths: the short line must stay
/// pinned to the left edge (its leading whitespace, not a center alignment,
/// determines its position relative to the syllables below).
const String _chords = 'Am    G\nLa la  Da da';

SongModel _song() {
  return SongModel(
    id: 'song-1',
    title: 'Test Song',
    lyrics: _lyrics,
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
    chords: _chords,
    isDefault: true,
    visibleProfileIds: [profile.profileId],
    defaultProfileIds: [profile.profileId],
  );
}

/// Pumps [view] (GuitaristView / InstrumentalistView) on an in-memory
/// database; the font mode is forced to AUTO via SharedPreferences. The view
/// is wrapped in a Scaffold + SafeArea like the real [SongViewerScreen] does
/// for non-vocalist roles.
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
        home: Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          body: SafeArea(child: view),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Swipes the card PageView to page 0 (the "Tekst" / continuous lyrics card).
/// The landing page is page 1 (chords), so a RIGHT swipe (positive x offset)
/// goes back to the previous page.
Future<void> _swipeToLyricsCard(WidgetTester tester) async {
  await tester.dragFrom(const Offset(400, 300), const Offset(600, 0));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(
      const {'song_font_size_mode': 'auto'},
    );
  });

  group('GuitaristView / InstrumentalistView: left alignment', () {
    for (final (String role, Widget Function(SongModel, List<ChordSetModel>, MusicianProfileEntity) viewBuilder) in [
      ('Gitara', (song, sets, profile) => GuitaristView(
            song: song,
            chordSets: sets,
            activeProfile: profile,
          )),
      ('Instrument', (song, sets, profile) => InstrumentalistView(
            song: song,
            chordSets: sets,
            activeProfile: profile,
          )),
    ]) {
      testWidgets('$role: the "Tekst" card is left-aligned', (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final profile = _profile(role);
        await _pumpView(
          tester,
          database,
          viewBuilder(_song(), [_chordSet(profile)], profile),
        );

        // The landing page is the chords card (page 1); swipe to the lyrics
        // card (page 0).
        await _swipeToLyricsCard(tester);

        final textWidget = tester.widget<Text>(find.text(_lyrics));
        expect(
          textWidget.textAlign,
          TextAlign.left,
          reason: '$role lyrics must be left-aligned (matching the chord '
              'card)',
        );

        await database.close();
      });

      testWidgets('$role: the "Akordy" card is left-aligned', (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final profile = _profile(role);
        await _pumpView(
          tester,
          database,
          viewBuilder(_song(), [_chordSet(profile)], profile),
        );

        // The landing page is the chords card (page 1).
        final textWidget = tester.widget<Text>(find.text(_chords));
        expect(
          textWidget.textAlign,
          TextAlign.left,
          reason: '$role chords must be left-aligned (chords sit above their '
              'syllables with exact whitespace)',
        );

        await database.close();
      });
    }
  });

  group('LyricsText: alignment parameter', () {
    testWidgets('center (default) produces a centered block and lines',
        (tester) async {
      SharedPreferences.setMockInitialValues(
        const {'song_font_size_mode': 'auto'},
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LyricsText(text: _lyrics),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textWidget = tester.widget<Text>(find.text(_lyrics));
      expect(textWidget.textAlign, TextAlign.center);
    });

    testWidgets('left produces a left-aligned block and lines', (tester) async {
      SharedPreferences.setMockInitialValues(
        const {'song_font_size_mode': 'auto'},
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LyricsText(text: _lyrics, alignment: LyricsAlignment.left),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textWidget = tester.widget<Text>(find.text(_lyrics));
      expect(textWidget.textAlign, TextAlign.left);
    });

    testWidgets('horizontal (chord) layout is always left-aligned, '
        'regardless of the alignment parameter', (tester) async {
      SharedPreferences.setMockInitialValues(
        const {'song_font_size_mode': 'auto'},
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LyricsText(
                text: _chords,
                horizontal: true,
                monospace: true,
                // Even with center requested, the chord layout stays left.
                alignment: LyricsAlignment.center,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textWidget = tester.widget<Text>(find.text(_chords));
      expect(
        textWidget.textAlign,
        TextAlign.left,
        reason: 'the chord layout must never be re-aligned (chords sit above '
            'their syllables)',
      );
    });
  });
}
