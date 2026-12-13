import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matcher/matcher.dart' as matcher;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/screens/network_session_screen.dart';
import 'package:app_projekt/features/network/presentation/widgets/profile_merge_dialog_host.dart';

/// Test double for [ClientConnectionNotifier]: surfaces a pending profile
/// match through the public [ClientStatus] and records the user's merge
/// decision instead of touching the network.
class _FakeClientConnectionNotifier extends ClientConnectionNotifier {
  final List<PendingProfileMatch> appliedMatches = [];
  final List<PendingProfileMatch> dismissedMatches = [];

  @override
  Future<ClientStatus> build() async {
    return const ClientStatus(state: ClientConnectionState.connected);
  }

  /// Seam: surfaces a pending match (or clears it) in the status.
  void emitProfileMatch(PendingProfileMatch? match) {
    state = AsyncValue.data(
      (state.value ?? const ClientStatus()).copyWith(
        pendingProfileMatch: match,
      ),
    );
  }

  @override
  Future<void> applyProfileMatch() async {
    final match = state.value?.pendingProfileMatch;
    if (match == null) return;
    appliedMatches.add(match);
    emitProfileMatch(null);
  }

  @override
  Future<void> dismissProfileMatch() async {
    final match = state.value?.pendingProfileMatch;
    if (match == null) return;
    dismissedMatches.add(match);
    emitProfileMatch(null);
  }
}

Future<MusicianProfileEntity> _createProfile(
  AppDatabase database,
  String role,
  String name,
) async {
  final repository = MusicianProfileRepositoryImpl(database: database);
  return repository.createProfile(
    MusicianProfileEntity.newProfile(role: role, name: name),
  );
}

Future<void> _insertSong(AppDatabase database, String id, String title) async {
  final now = DateTime.now();
  await database
      .into(database.songs)
      .insert(
        SongsCompanion(
          id: Value(id),
          title: Value(title),
          lyrics: Value(''),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );
}

Future<void> _insertNote(
  AppDatabase database,
  String songId,
  String profileId,
  String note,
  DateTime updatedAt,
) async {
  await database
      .into(database.musicianNotes)
      .insert(
        MusicianNotesCompanion(
          songId: Value(songId),
          profileId: Value(profileId),
          note: Value(note),
          updatedAt: Value(updatedAt),
        ),
        mode: InsertMode.insertOrReplace,
      );
}

Future<void> _insertChordSet(
  AppDatabase database,
  String songId,
  String key,
  String chords,
  List<String> defaultProfileIds,
) async {
  await database
      .into(database.chordSets)
      .insert(
        ChordSetsCompanion(
          songId: Value(songId),
          key: Value(key),
          capo: const Value(0),
          chords: Value(chords),
          isDefault: const Value(true),
          defaultProfileIds: Value(jsonEncode(defaultProfileIds)),
        ),
      );
}

Future<MusicianProfile?> _getProfile(
  AppDatabase database,
  String profileId,
) async {
  return await (database.select(
    database.musicianProfiles,
  )..where((p) => p.profileId.equals(profileId)))
      .getSingleOrNull();
}

Future<MusicianNote?> _getNote(
  AppDatabase database,
  String songId,
  String profileId,
) async {
  return await (database.select(
    database.musicianNotes,
  )
        ..where(
          (n) =>
              n.songId.equals(songId) & n.profileId.equals(profileId),
        ))
      .getSingleOrNull();
}

Future<List<String>> _decodeDefaultProfileIds(
  AppDatabase database,
  String songId,
) async {
  final set = await (database.select(
    database.chordSets,
  )..where((c) => c.songId.equals(songId)))
      .getSingle();
  return SyncSongBundle.decodeDefaultProfileIds(set.defaultProfileIds);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('findMatchingMasterProfile (duplicate detection)', () {
    test(
      'matches the master profile by name and role under a different UUID',
      () async {
        final database = AppDatabase(NativeDatabase.memory());
        final master = await _createProfile(database, 'Gitara', 'Maciej');
        final local = await _createProfile(database, 'Gitara', 'Maciej');
        expect(local.profileId, isNot(master.profileId));

        final match = await findMatchingMasterProfile(
          database,
          profileId: local.profileId,
          name: 'Maciej',
          role: 'Gitara',
        );
        expect(match, master.profileId);
        await database.close();
      },
    );

    test('normalizes names (trim, case) and legacy role names', () async {
      final database = AppDatabase(NativeDatabase.memory());
      // The master database still stores the legacy role name.
      final master = await _createProfile(database, 'Gitarzysta', 'Maciej');
      final local = await _createProfile(database, 'Gitara', 'Maciej');

      final match = await findMatchingMasterProfile(
        database,
        profileId: local.profileId,
        name: '  MACIEJ ',
        role: 'Gitara',
      );
      expect(match, master.profileId);
      await database.close();
    });

    test("ignores the client's own profile id", () async {
      final database = AppDatabase(NativeDatabase.memory());
      final only = await _createProfile(database, 'Gitara', 'Maciej');

      final match = await findMatchingMasterProfile(
        database,
        profileId: only.profileId,
        name: 'Maciej',
        role: 'Gitara',
      );
      expect(match, matcher.isNull);
      await database.close();
    });

    test('returns null when name or role differ', () async {
      final database = AppDatabase(NativeDatabase.memory());
      final master = await _createProfile(database, 'Gitara', 'Maciej');

      // Different name (same role): no match.
      expect(
        await findMatchingMasterProfile(
          database,
          profileId: 'other-uuid',
          name: 'Kasia',
          role: 'Gitara',
        ),
        matcher.isNull,
      );
      // Same name, different role: no match.
      expect(
        await findMatchingMasterProfile(
          database,
          profileId: 'other-uuid',
          name: 'Maciej',
          role: 'Skrzypce',
        ),
        matcher.isNull,
      );
      // The one existing profile matches on both.
      expect(
        await findMatchingMasterProfile(
          database,
          profileId: 'other-uuid',
          name: 'Maciej',
          role: 'Gitara',
        ),
        master.profileId,
      );
      await database.close();
    });
  });

  group('DatabaseSyncService.mergeProfileInto (merging)', () {
    test('removes the local duplicate when the master row exists locally',
        () async {
      final database = AppDatabase(NativeDatabase.memory());
      final master = await _createProfile(database, 'Gitara', 'Maciej');
      final local = await _createProfile(database, 'Gitara', 'Maciej');
      await _insertSong(database, 'song-1', 'Ave Verum');

      final older = DateTime(2026, 1, 1);
      final newer = DateTime(2026, 2, 1);
      await _insertNote(
        database,
        'song-1',
        master.profileId,
        'master note',
        older,
      );
      await _insertNote(
        database,
        'song-1',
        local.profileId,
        'local note',
        newer,
      );

      await DatabaseSyncService(database).mergeProfileInto(
        local.profileId,
        master.profileId,
      );

      // The temporary duplicate is gone; the master row stays canonical.
      final profileIds = await database
          .select(database.musicianProfiles)
          .get()
          .then((rows) => rows.map((row) => row.profileId).toList());
      expect(profileIds, contains(master.profileId));
      expect(profileIds, isNot(contains(local.profileId)));

      // The newer note wins and is re-pointed at the master profile.
      final note = await _getNote(database, 'song-1', master.profileId);
      expect(note?.note, 'local note');
      expect(note?.updatedAt, newer);
      expect(await _getNote(database, 'song-1', local.profileId), matcher.isNull);
      await database.close();
    });

    test('swaps the local row to the master id when it is unknown locally',
        () async {
      final database = AppDatabase(NativeDatabase.memory());
      const masterProfileId = 'master-uuid';
      final local = await _createProfile(database, 'Gitara', 'Maciej');
      await _insertSong(database, 'song-1', 'Ave Verum');
      await _insertNote(
        database,
        'song-1',
        local.profileId,
        'local note',
        DateTime(2026, 1, 1),
      );

      await DatabaseSyncService(database).mergeProfileInto(
        local.profileId,
        masterProfileId,
      );

      final swapped = await _getProfile(database, masterProfileId);
      expect(swapped?.name, 'Maciej');
      expect(swapped?.role, 'Gitara');
      expect(await _getProfile(database, local.profileId), matcher.isNull);

      final note = await _getNote(database, 'song-1', masterProfileId);
      expect(note?.note, 'local note');
      await database.close();
    });

    test('re-points chord set default profile ids without duplicates',
        () async {
      final database = AppDatabase(NativeDatabase.memory());
      const masterProfileId = 'master-uuid';
      const otherProfileId = 'other-uuid';
      final local = await _createProfile(database, 'Gitara', 'Maciej');
      await _createProfile(database, 'Instrument', 'Kasia');
      await _insertSong(database, 'song-1', 'Ave Verum');
      await _insertChordSet(
        database,
        'song-1',
        'C',
        'C',
        [local.profileId, otherProfileId],
      );

      await DatabaseSyncService(database).mergeProfileInto(
        local.profileId,
        masterProfileId,
      );

      expect(
        await _decodeDefaultProfileIds(database, 'song-1'),
        [masterProfileId, otherProfileId],
      );
      await database.close();
    });
  });

  group('MusicianProfileRepositoryImpl.relinkProfilePrefs (settings)', () {
    test(
      'moves per-profile prefs to the merged profile, target values win',
      () async {
        final database = AppDatabase(NativeDatabase.memory());
        const sourceId = 'source-uuid';
        const targetId = 'target-uuid';
        final repository = MusicianProfileRepositoryImpl(database: database);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('profile_key_$sourceId', true);
        await prefs.setBool('profile_capo_$sourceId', true);
        await prefs.setBool('profile_capo_$targetId', false);
        await prefs.setInt('transposition_song-1_$sourceId', 3);
        // Unrelated keys must never be touched.
        await prefs.setBool('network_follow_live', true);

        await repository.relinkProfilePrefs(sourceId, targetId);

        expect(prefs.getBool('profile_key_$targetId'), isTrue);
        // The target profile's own setting wins over the migrated one.
        expect(prefs.getBool('profile_capo_$targetId'), isFalse);
        expect(prefs.getInt('transposition_song-1_$targetId'), 3);
        expect(prefs.getBool('network_follow_live'), isTrue);
        await database.close();
      },
    );
  });

  group('profile merge dialog (global host)', () {
    Future<_FakeClientConnectionNotifier> pumpScreen(
      WidgetTester tester,
    ) async {
      final notifier = _FakeClientConnectionNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clientConnectionProvider.overrideWith(() => notifier),
          ],
          // The merge dialog is offered by the app-root host, exactly as in
          // main.dart, so it appears on top of whatever screen is open.
          child: MaterialApp(
            home: const NetworkSessionScreen(),
            builder: (context, child) => ProfileMergeDialogHost(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return notifier;
    }

    testWidgets(
      'asks to merge and forwards "Połącz z istniejącym" to applyProfileMatch',
      (tester) async {
        final notifier = await pumpScreen(tester);
        final match = PendingProfileMatch(
          sourceProfileId: 'local-uuid',
          matchedProfileId: 'master-uuid',
          name: 'Maciej',
          role: 'Gitara',
        );
        notifier.emitProfileMatch(match);
        await tester.pumpAndSettle();

        expect(find.text('Połączenie profili muzyka'), findsOneWidget);
        expect(
          find.textContaining('Czy połączyć z istniejącym profilem'),
          findsOneWidget,
        );

        await tester.tap(find.text('Połącz z istniejącym'));
        await tester.pumpAndSettle();

        expect(notifier.appliedMatches, [match]);
        expect(notifier.dismissedMatches, isEmpty);
        expect(find.text('Połączenie profili muzyka'), findsNothing);
      },
    );

    testWidgets(
      '"Użyj jako nowy profil" keeps the profile via dismissProfileMatch',
      (tester) async {
        final notifier = await pumpScreen(tester);
        final match = PendingProfileMatch(
          sourceProfileId: 'local-uuid',
          matchedProfileId: 'master-uuid',
          name: 'Maciej',
          role: 'Gitara',
        );
        notifier.emitProfileMatch(match);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Użyj jako nowy profil'));
        await tester.pumpAndSettle();

        expect(notifier.dismissedMatches, [match]);
        expect(notifier.appliedMatches, isEmpty);
        expect(find.text('Połączenie profili muzyka'), findsNothing);
      },
    );

    testWidgets('cancelling the dialog keeps the match pending', (tester) async {
      final notifier = await pumpScreen(tester);
      final match = PendingProfileMatch(
        sourceProfileId: 'local-uuid',
        matchedProfileId: 'master-uuid',
        name: 'Maciej',
        role: 'Gitara',
      );
      notifier.emitProfileMatch(match);
      await tester.pumpAndSettle();

      // Dismiss via the barrier: tap a corner far from the centered
      // dialog (the 800x600 test viewport leaves the top-left corner
      // always on the barrier).
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(notifier.appliedMatches, isEmpty);
      expect(notifier.dismissedMatches, isEmpty);
      // The dialog is closed, but the match stays pending in the status
      // (no link was stored for the server).
      expect(notifier.state.value?.pendingProfileMatch, match);
      expect(find.text('Połączenie profili muzyka'), findsNothing);
    });
  });
}
