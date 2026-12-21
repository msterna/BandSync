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
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/violinist_view.dart';

/// A deterministic font-size mode for the card tests (Riverpod 3.5: an
/// `AsyncNotifierProvider` is overridden with a notifier subclass) — same
/// pattern as `sound_engineer_view_test.dart`.
class _FixedFontSizeModeNotifier extends SongFontSizeModeNotifier {
  final SongFontSizeMode mode;

  _FixedFontSizeModeNotifier(this.mode);

  @override
  Future<SongFontSizeMode> build() async => mode;
}

late AppDatabase database;
late MusicianProfileEntity profile;

/// The fixture song: a two-word title, one word per line on the title card.
final _song = SongModel(
  id: 'song-1',
  title: 'Ave Verum',
  lyrics: '',
  timeSignature: '4/4',
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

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

  /// Opens [ViolinistView] for the fixture song and profile. When
  /// [fontSizeMode] is given, the shared font-size provider is overridden
  /// with that mode instead of reading SharedPreferences. The title card
  /// (page 1) is the landing page, so no swiping is needed to inspect it.
  Future<void> pumpView(
    WidgetTester tester, {
    SongFontSizeMode? fontSizeMode,
  }) async {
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
          theme: ThemeData(brightness: Brightness.dark),
          home: Scaffold(
            body: ViolinistView(
              song: _song,
              chordSets: const [],
              activeProfile: profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('ViolinistView main title card (exception: stays dynamic)', () {
    setUp(() async {
      database = AppDatabase(NativeDatabase.memory());
      profile = await MusicianProfileRepositoryImpl(database: database)
          .createProfile(
            MusicianProfileEntity.newProfile(role: 'Skrzypce', name: 'Anna'),
          );
    });

    testWidgets(
      'AUTO mode scales the title far beyond the fixed notes-card size',
      (tester) async {
        await pumpView(tester, fontSizeMode: SongFontSizeMode.auto);

        // One word per line, centered; the fitted AUTO size fills the card
        // and is clearly larger than the fixed 20 px notes-card title.
        final title = tester.widget<Text>(find.text('Ave\nVerum'));
        expect(title.style!.fontSize, greaterThan(20));
        expect(title.textScaler, TextScaler.noScaling);
      },
    );

    testWidgets('manual modes use the mode fixed size on the title card',
        (tester) async {
      await pumpView(tester, fontSizeMode: SongFontSizeMode.large);

      final title = tester.widget<Text>(find.text('Ave\nVerum'));
      expect(title.style!.fontSize, 24); // the large mode's fixed size
    });
  });
}