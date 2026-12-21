import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matcher/matcher.dart' as matcher;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/sound_engineer_view.dart';

/// The empty-state hint rendered by [SoundEngineerView] when the profile has
/// no note for the song.
const _kEmptyHint =
    'Brak notatek. Przytrzymaj palcem lub dotknij ikony edycji, '
    'aby dodać notatki realizatora.';

/// Mirrors the dark theme from `main.dart` so the sheet's TextField
/// (dark decoration on a light default scaffold) lays out the same way as
/// in the app.
ThemeData _appTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFFFFB74D),
      secondary: Color(0xFFFFB74D),
      surface: Color(0xFF1A1A1A),
      onSurface: Color(0xFFEDEDED),
      onSurfaceVariant: Color(0xFFC4C4C4),
    ),
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFF121212),
  );
}

/// A deterministic font-size mode for the card tests (Riverpod 3.5: an
/// `AsyncNotifierProvider` is overridden with a notifier subclass).
class _FixedFontSizeModeNotifier extends SongFontSizeModeNotifier {
  final SongFontSizeMode mode;

  _FixedFontSizeModeNotifier(this.mode);

  @override
  Future<SongFontSizeMode> build() async => mode;
}

late AppDatabase database;
late MusicianProfileEntity profile;
late SongModel song;

Future<void> _insertSong(
  AppDatabase db,
  String id,
  String title, {
  String lyrics = '',
}) async {
  await db
      .into(db.songs)
      .insert(
        SongsCompanion(
          id: Value(id),
          title: Value(title),
          lyrics: Value(lyrics),
          createdAt: Value(DateTime(2026, 1, 1)),
          updatedAt: Value(DateTime(2026, 1, 1)),
        ),
        mode: InsertMode.insertOrReplace,
      );
}

Future<void> _insertNote(
  AppDatabase db,
  String songId,
  String profileId,
  String note,
) async {
  await db
      .into(db.musicianNotes)
      .insert(
        MusicianNotesCompanion(
          songId: Value(songId),
          profileId: Value(profileId),
          note: Value(note),
          updatedAt: Value(DateTime(2026, 1, 1)),
        ),
        mode: InsertMode.insertOrReplace,
      );
}

Future<MusicianNote?> _getNote(
  AppDatabase db,
  String songId,
  String profileId,
) async {
  return await (db.select(db.musicianNotes)
        ..where((n) => n.songId.equals(songId) & n.profileId.equals(profileId)))
      .getSingleOrNull();
}

/// Opens [SoundEngineerView] for the fixture song and profile, bridging the
/// app's `appDatabaseProvider` to the in-memory test database. When
/// [fontSizeMode] is given, the shared font-size provider is overridden with
/// that mode instead of reading SharedPreferences. A fresh call creates a
/// fresh ProviderScope — re-pumping after a state change simulates an app
/// restart over the same database.
Future<void> _pumpView(WidgetTester tester, {SongFontSizeMode? fontSizeMode}) async {
  final overrides = [appDatabaseProvider.overrideWithValue(database)];
  if (fontSizeMode != null) {
    overrides.add(
      songFontSizeModeProvider.overrideWith(
        () => _FixedFontSizeModeNotifier(fontSizeMode),
      ),
    );
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: _appTheme(),
        home: Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          body: SoundEngineerView(song: song, activeProfile: profile),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the full [SongViewerScreen] for the fixture song with the fixture
/// profile activated, so the app-bar font-size control and both cards are
/// exercised end to end.
Future<void> _pumpViewerScreen(WidgetTester tester) async {
  await MusicianProfileRepositoryImpl(database: database)
      .setActiveProfile(profile.profileId);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: _appTheme(),
        home: SongViewerScreen(songId: song.id),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // The view watches the SharedPreferences-backed font-size and bottom-tab
    // providers; start every test from a clean, empty preference store.
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await database.close();
  });

  group('SoundEngineerView engineer notes', () {
    setUp(() async {
      database = AppDatabase(NativeDatabase.memory());
      profile = await MusicianProfileRepositoryImpl(database: database)
          .createProfile(
            MusicianProfileEntity.newProfile(role: 'Realizator', name: 'Maciej'),
          );
      await _insertSong(database, 'song-1', 'Ave Verum');
      song = SongModel(
        id: 'song-1',
        title: 'Ave Verum',
        lyrics: '',
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
    });

    testWidgets(
        'saving closes the sheet, shows the note and stores it '
        'for the (songId, profileId) pair', (tester) async {
      await _pumpView(tester);
      expect(find.text(_kEmptyHint), findsOneWidget);

      // Open the editor via the discreet edit icon next to the section header.
      await tester.tap(find.byIcon(Icons.edit_note_outlined));
      await tester.pumpAndSettle();
      expect(find.text('EDYCJA NOTATKI REALIZATORA'), findsOneWidget);

      const noteText = 'Miks: gitary mocniej, werbla w tle';
      await tester.enterText(find.byType(TextField), noteText);
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();

      // The sheet closed and the note is immediately visible on screen.
      expect(find.text('EDYCJA NOTATKI REALIZATORA'), findsNothing);
      expect(find.text(noteText), findsOneWidget);

      // The note is durably stored in the database for the pair.
      final stored = await _getNote(database, song.id, profile.profileId);
      expect(stored, matcher.isNotNull);
      expect(stored!.note, noteText);
      expect(stored.songId, song.id);
      expect(stored.profileId, profile.profileId);
    });

    testWidgets(
        'a saved note survives an app restart (fresh provider scope, '
        'same database)', (tester) async {
      await _pumpView(tester);
      await tester.tap(find.byIcon(Icons.edit_note_outlined));
      await tester.pumpAndSettle();

      const noteText = 'Notatka do przeżycia restartu';
      await tester.enterText(find.byType(TextField), noteText);
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
      expect(find.text(noteText), findsOneWidget);

      // Simulate a restart: a brand-new ProviderScope over the same database.
      await _pumpView(tester);
      expect(find.text(noteText), findsOneWidget);
    });

    testWidgets('reopening the editor prefills the existing note',
        (tester) async {
      const existingNote = 'Stara notatka realizatora';
      await _insertNote(database, song.id, profile.profileId, existingNote);

      await _pumpView(tester);
      expect(find.text(existingNote), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_note_outlined));
      await tester.pumpAndSettle();
      expect(find.text('EDYCJA NOTATKI REALIZATORA'), findsOneWidget);

      // The text field starts with the stored note, ready for editing.
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller!.text, existingNote);
    });

    testWidgets('saving an empty note deletes it and restores the hint',
        (tester) async {
      const existingNote = 'Do usunięcia';
      await _insertNote(database, song.id, profile.profileId, existingNote);

      await _pumpView(tester);
      expect(find.text(existingNote), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_note_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();

      // Sheet closed, the note row is gone and the empty hint is back.
      expect(find.text('EDYCJA NOTATKI REALIZATORA'), findsNothing);
      expect(find.text(existingNote), findsNothing);
      expect(find.text(_kEmptyHint), findsOneWidget);
      expect(await _getNote(database, song.id, profile.profileId), matcher.isNull);
    });
  });

  group('SoundEngineerView cards and font sizes', () {
    setUp(() async {
      database = AppDatabase(NativeDatabase.memory());
      profile = await MusicianProfileRepositoryImpl(database: database)
          .createProfile(
            MusicianProfileEntity.newProfile(role: 'Realizator', name: 'Maciej'),
          );
      await _insertSong(database, 'song-1', 'Ave Verum');
      song = SongModel(
        id: 'song-1',
        title: 'Ave Verum',
        lyrics: '',
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
    });

    testWidgets('starts on the Notatki card and switches to Tekst by swipe',
        (tester) async {
      const lyrics = 'Zwrotka testowa\n---\nRefren testowy';
      await _insertSong(database, 'song-1', 'Ave Verum', lyrics: lyrics);
      song = SongModel(
        id: 'song-1',
        title: 'Ave Verum',
        lyrics: lyrics,
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      await _pumpView(tester);

      // Landing on the Notatki card: the empty hint is visible and its tab
      // is the active one (a disabled TextButton in the PageTabBar).
      expect(find.text(_kEmptyHint), findsOneWidget);
      final notatkiTab = tester.widget<TextButton>(
        find.ancestor(of: find.text('Notatki'), matching: find.byType(TextButton)),
      );
      expect(notatkiTab.onPressed, matcher.isNull);

      // Swipe to the Tekst card: the continuous lyrics are visible.
      await tester.drag(find.byType(PageView), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Zwrotka testowa\n\nRefren testowy'), findsOneWidget);
      expect(find.text(_kEmptyHint), findsNothing);

      // Swipe back to the Notatki card.
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text(_kEmptyHint), findsOneWidget);
    });

    testWidgets(
        'manual font-size modes scale the note text but keep the title fixed',
        (tester) async {
      const existingNote = 'Miks: gitary mocniej, werbla w tle';
      await _insertNote(database, song.id, profile.profileId, existingNote);

      await _pumpView(tester, fontSizeMode: SongFontSizeMode.large);

      final noteText = tester.widget<Text>(find.text(existingNote));
      expect(noteText.style!.fontSize, 24); // the large mode's fixed size

      // The title is fixed chrome: the same compact size in every mode,
      // two lines max with an ellipsis, never system-scaled.
      final titleText = tester.widget<Text>(find.text('Ave Verum'));
      expect(titleText.style!.fontSize, 20);
      expect(titleText.style!.fontWeight, FontWeight.bold);
      expect(titleText.maxLines, 2);
      expect(titleText.overflow, TextOverflow.ellipsis);
      expect(titleText.textScaler, TextScaler.noScaling);
    });

    testWidgets(
        'the notes-card title keeps the same size in every font-size mode',
        (tester) async {
      const existingNote = 'Miks: gitary mocniej, werbla w tle';
      await _insertNote(database, song.id, profile.profileId, existingNote);

      for (final mode in SongFontSizeMode.values) {
        await _pumpView(tester, fontSizeMode: mode);

        // The title is identical chrome in every mode — it never scales
        // with the note font-size setting (the note text does).
        final titleText = tester.widget<Text>(find.text('Ave Verum'));
        expect(titleText.style!.fontSize, 20);
        expect(titleText.textScaler, TextScaler.noScaling);
      }
    });

    testWidgets(
        'AUTO mode fits the notes card with a 14 px floor and an unscaled render',
        (tester) async {
      // A note long enough that it cannot fit the card even at the floor —
      // the AUTO fit must stop exactly at 14 px and leave it scrollable.
      final longNote = List.filled(
        80,
        'Linia notatki realizatora z dość długą treścią',
      ).join('\n');
      await _insertNote(database, song.id, profile.profileId, longNote);

      await _pumpView(tester, fontSizeMode: SongFontSizeMode.auto);

      final noteText = tester.widget<Text>(find.text(longNote));
      expect(noteText.style!.fontSize, 14.0); // the legibility floor
      expect(noteText.textScaler, TextScaler.noScaling);

      // The title is fixed chrome even in AUTO: it never scales with the
      // fitted note size.
      final titleText = tester.widget<Text>(find.text('Ave Verum'));
      expect(titleText.style!.fontSize, 20);
      expect(titleText.textScaler, TextScaler.noScaling);
    });

    testWidgets('the app-bar font-size control resizes both cards',
        (tester) async {
      const lyrics = 'Zwrotka testowa\n---\nRefren testowy';
      const noteText = 'Miks: gitary mocniej, werbla w tle';
      await _insertSong(database, 'song-1', 'Ave Verum', lyrics: lyrics);
      song = SongModel(
        id: 'song-1',
        title: 'Ave Verum',
        lyrics: lyrics,
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      await _insertNote(database, song.id, profile.profileId, noteText);

      await _pumpViewerScreen(tester);

      // Landing on the Notatki card: the note is visible at the default
      // (medium) size.
      expect(find.text(noteText), findsOneWidget);

      // Open the app-bar font menu and select DUŻA.
      await tester.tap(find.byIcon(Icons.format_size));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duża'));
      await tester.pumpAndSettle();

      // Notatki card: the note text is now at the large fixed size.
      expect(
        tester.widget<Text>(find.text(noteText)).style!.fontSize,
        24,
      );

      // Tekst card: swipe to it — the continuous lyrics follow too.
      await tester.drag(find.byType(PageView), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('Zwrotka testowa\n\nRefren testowy'))
            .style!
            .fontSize,
        24,
      );
    });
  });
}
