import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/drummer_view.dart';

/// Fixture song with a non-default tempo and time signature so a reset to the
/// 120 BPM / 4/4 defaults is unambiguous.
const String _songId = 'drummer-song-1';
const int _songBpm = 145;
const String _songTimeSignature = '3/4';
const String _lyrics = 'Zwrotka testowa';

SongModel _fixtureSong() {
  return SongModel(
    id: _songId,
    title: 'Testowy utwór',
    lyrics: _lyrics,
    bpm: _songBpm,
    timeSignature: _songTimeSignature,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

/// Opens [DrummerView] for the fixture song (landing on the middle Metronom
/// card) over an in-memory database, so the Notatki card's note provider and
/// the SharedPreferences-backed settings resolve deterministically.
Future<void> _pumpDrummerView(WidgetTester tester) async {
  final database = AppDatabase(NativeDatabase.memory());
  addTearDown(database.close);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(
          body: DrummerView(song: _fixtureSong(), activeProfile: null),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Swipes the page view one card to the left (towards Tekst). A displacement
/// well past half of the 800 px test surface guarantees a page flip.
Future<void> _swipeToPrevious(WidgetTester tester) =>
    tester.drag(find.byType(PageView), const Offset(500, 0));

/// Swipes the page view one card to the right (towards Notatki).
Future<void> _swipeToNext(WidgetTester tester) =>
    tester.drag(find.byType(PageView), const Offset(-500, 0));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test builds its own in-memory database; silence drift's warning.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // No stored auto-start preference: the metronome does not start on open.
    SharedPreferences.setMockInitialValues({});
  });

  group('DrummerView metronome card state across page swipes', () {
    testWidgets(
        'BPM and time signature survive swiping away from the Metronom card '
        'and back (no reset to defaults)', (tester) async {
      await _pumpDrummerView(tester);

      // Landing on the Metronom card shows the song's tempo and signature.
      expect(find.text('$_songBpm'), findsOneWidget);
      expect(find.text(_songTimeSignature), findsOneWidget);

      // The drummer tweaks the tempo on stage (+5 -> 150).
      await tester.tap(find.text('+5'));
      await tester.pumpAndSettle();
      expect(find.text('150'), findsOneWidget);

      // Swipe to the Tekst card (previous page).
      await _swipeToPrevious(tester);
      await tester.pumpAndSettle();
      expect(find.text(_lyrics), findsOneWidget);

      // Swipe back to the Metronom card.
      await _swipeToNext(tester);
      await tester.pumpAndSettle();

      // The tempo the drummer set (150) and the song's signature are intact —
      // not reset to the 120 BPM / 4/4 defaults.
      expect(find.text('150'), findsOneWidget);
      expect(find.text(_songTimeSignature), findsOneWidget);
    });

    testWidgets(
        'the running state survives swiping away from the Metronom card and '
        'back', (tester) async {
      await _pumpDrummerView(tester);

      // Start the metronome: the button flips to STOP.
      await tester.tap(find.text('START'));
      await tester.pumpAndSettle();
      expect(find.text('STOP'), findsOneWidget);

      // Swipe to the Tekst card and back.
      await _swipeToPrevious(tester);
      await tester.pumpAndSettle();
      expect(find.text(_lyrics), findsOneWidget);
      await _swipeToNext(tester);
      await tester.pumpAndSettle();

      // Still running after the round trip.
      expect(find.text('STOP'), findsOneWidget);

      // Stop to cancel the periodic timer before the test ends.
      await tester.tap(find.text('STOP'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'swiping all the way to Notatki and back also keeps the tempo', (
          tester,
        ) async {
      await _pumpDrummerView(tester);
      expect(find.text('$_songBpm'), findsOneWidget);

      // Metronom -> Notatki (next page) and back.
      await _swipeToNext(tester);
      await tester.pumpAndSettle();
      await _swipeToPrevious(tester);
      await tester.pumpAndSettle();

      // The song's tempo is still shown, not the 120 default.
      expect(find.text('$_songBpm'), findsOneWidget);
    });
  });
}
