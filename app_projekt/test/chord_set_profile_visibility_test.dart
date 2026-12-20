// Regression tests for the per-profile chord-set visibility in the stage
// views (GuitaristView / InstrumentalistView), driven by `visibleProfileIds`
// and the default pick from `defaultProfileIds`:
//
// 1. Zero visible sets for the active profile: a readable per-profile empty
//    state is shown and no other musician's set leaks into the card.
// 2. Exactly one visible set: it is shown immediately (no chip row).
// 3. Two or more visible sets: the set marked as the default for the active
//    profile (`defaultProfileIds`) opens first, and the visible sets can be
//    switched between via the chips.
// 4. A set with an empty `visibleProfileIds` is assigned to nobody and is
//    hidden from every profile (strict rule: only an explicit assignment
//    makes a set visible).
//
// The three states are exercised on both the Gitara and the Instrument role,
// since both layouts share `ChordsCard`.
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

/// A chord set with distinct [chords] content so the test can assert which
/// one is rendered. An empty [visible] list means "assigned to nobody" (hidden
/// from every profile); [defaults] marks the set as the default for those
/// profiles.
ChordSetModel _set({
  required String key,
  required String chords,
  List<String> visible = const [],
  List<String> defaults = const [],
}) {
  return ChordSetModel(
    songId: 'song-1',
    key: key,
    capo: 0,
    chords: chords,
    isDefault: false,
    visibleProfileIds: visible,
    defaultProfileIds: defaults,
  );
}

/// Builds the role view for [role] (GuitaristView for Gitara,
/// InstrumentalistView otherwise) with [profile] active.
Widget _roleView(
  String role,
  MusicianProfileEntity profile,
  List<ChordSetModel> sets,
) {
  final song = _song();
  if (role == 'Gitara') {
    return GuitaristView(song: song, chordSets: sets, activeProfile: profile);
  }
  return InstrumentalistView(
    song: song,
    chordSets: sets,
    activeProfile: profile,
  );
}

/// Pumps [view] on an in-memory database wrapped in a Scaffold (the chips and
/// the transposition control need a Material ancestor). The database is closed
/// automatically at teardown.
Future<void> _pump(WidgetTester tester, Widget view) async {
  final database = AppDatabase(NativeDatabase.memory());
  addTearDown(database.close);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(
      const {'song_font_size_mode': 'auto'},
    );
  });

  group('Chord set profile visibility — Gitara (GuitaristView)', () {
    testWidgets(
      '0 visible sets: per-profile empty state, other musicians hidden',
      (tester) async {
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        await _pump(
          tester,
          _roleView('Gitara', gitara, [
            _set(key: 'D', chords: 'CHORDS_B1', visible: [instrument.profileId]),
            _set(key: 'E', chords: 'CHORDS_B2', visible: [instrument.profileId]),
          ]),
        );

        expect(
          find.text('Brak zestawów akordów przypisanych do tego profilu'),
          findsOneWidget,
        );
        expect(find.text('CHORDS_B1'), findsNothing);
        expect(find.text('CHORDS_B2'), findsNothing);
      },
    );

    testWidgets(
      '1 visible set: shown immediately, no chip row',
      (tester) async {
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        await _pump(
          tester,
          _roleView('Gitara', gitara, [
            _set(
              key: 'Am',
              chords: 'CHORDS_A',
              visible: [gitara.profileId],
              defaults: [gitara.profileId],
            ),
            _set(key: 'D', chords: 'CHORDS_B', visible: [instrument.profileId]),
          ]),
        );

        expect(find.text('CHORDS_A'), findsOneWidget);
        expect(find.text('CHORDS_B'), findsNothing);
        // A single visible set renders without the chip switcher.
        expect(find.byType(ChoiceChip), findsNothing);
      },
    );

    testWidgets(
      'multiple visible sets: opens the default and switches via chips',
      (tester) async {
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        await _pump(
          tester,
          _roleView('Gitara', gitara, [
            // First visible set — not the default for Gitara.
            _set(key: 'Am', chords: 'CHORDS_A1', visible: [gitara.profileId]),
            // Second visible set — the default for Gitara, so it opens first.
            _set(
              key: 'G',
              chords: 'CHORDS_A2',
              visible: [gitara.profileId],
              defaults: [gitara.profileId],
            ),
            // Another musician's set — hidden entirely.
            _set(key: 'D', chords: 'CHORDS_B', visible: [instrument.profileId]),
          ]),
        );

        // The default set for Gitara opens, not the first visible one.
        expect(find.text('CHORDS_A2'), findsOneWidget);
        expect(find.text('CHORDS_A1'), findsNothing);
        // The other musician's set is hidden from the card and the chips.
        expect(find.text('CHORDS_B'), findsNothing);

        // Two visible sets → two chips, numbered over the visible list.
        expect(find.text('Zestaw 1: Am'), findsOneWidget);
        expect(find.text('Zestaw 2: G'), findsOneWidget);

        // Switch to the first visible set via its chip.
        await tester.tap(find.text('Zestaw 1: Am'));
        await tester.pumpAndSettle();
        expect(find.text('CHORDS_A1'), findsOneWidget);
        expect(find.text('CHORDS_A2'), findsNothing);
      },
    );

    testWidgets(
      'an unassigned set (empty visibleProfileIds) is hidden from everyone',
      (tester) async {
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        await _pump(
          tester,
          _roleView('Gitara', gitara, [
            // Empty visibleProfileIds → assigned to nobody.
            _set(key: 'C', chords: 'CHORDS_UNASSIGNED'),
            _set(key: 'D', chords: 'CHORDS_B', visible: [instrument.profileId]),
          ]),
        );

        // Neither set is assigned to Gitara → per-profile empty state.
        expect(
          find.text('Brak zestawów akordów przypisanych do tego profilu'),
          findsOneWidget,
        );
        expect(find.text('CHORDS_UNASSIGNED'), findsNothing);
        expect(find.text('CHORDS_B'), findsNothing);
      },
    );
  });

  group('Chord set profile visibility — Instrument (InstrumentalistView)', () {
    // The same three states on the instrumentalist layout, proving both roles
    // filter identically (the logic lives in the shared ChordsCard).

    testWidgets(
      '0 visible sets: per-profile empty state',
      (tester) async {
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        await _pump(
          tester,
          _roleView('Instrument', instrument, [
            _set(key: 'Am', chords: 'CHORDS_A', visible: [gitara.profileId]),
          ]),
        );

        expect(
          find.text('Brak zestawów akordów przypisanych do tego profilu'),
          findsOneWidget,
        );
        expect(find.text('CHORDS_A'), findsNothing);
      },
    );

    testWidgets(
      '1 visible set: shown immediately',
      (tester) async {
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        final gitara = MusicianProfileEntity.newProfile(
          role: 'Gitara',
          name: 'Gitara',
        );
        await _pump(
          tester,
          _roleView('Instrument', instrument, [
            _set(key: 'Am', chords: 'CHORDS_A', visible: [gitara.profileId]),
            _set(
              key: 'D',
              chords: 'CHORDS_I',
              visible: [instrument.profileId],
              defaults: [instrument.profileId],
            ),
          ]),
        );

        expect(find.text('CHORDS_I'), findsOneWidget);
        expect(find.text('CHORDS_A'), findsNothing);
      },
    );

    testWidgets(
      'multiple visible sets: opens the default and switches via chips',
      (tester) async {
        final instrument = MusicianProfileEntity.newProfile(
          role: 'Instrument',
          name: 'Instrument',
        );
        await _pump(
          tester,
          _roleView('Instrument', instrument, [
            _set(key: 'D', chords: 'CHORDS_I1', visible: [instrument.profileId]),
            _set(
              key: 'G',
              chords: 'CHORDS_I2',
              visible: [instrument.profileId],
              defaults: [instrument.profileId],
            ),
          ]),
        );

        // The default set for Instrument opens first.
        expect(find.text('CHORDS_I2'), findsOneWidget);
        expect(find.text('CHORDS_I1'), findsNothing);

        // Switch to the other visible set via its chip.
        await tester.tap(find.text('Zestaw 1: D'));
        await tester.pumpAndSettle();
        expect(find.text('CHORDS_I1'), findsOneWidget);
        expect(find.text('CHORDS_I2'), findsNothing);
      },
    );
  });
}
