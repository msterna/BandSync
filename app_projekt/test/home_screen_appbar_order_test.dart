// Verifies the songbook app-bar network badge: its left-to-right position
// after the Settings gear and the `+` (new song) button, and its offline
// state — a muted "Offline" label that still opens the network screen.
// The badge provider is overridden so a known state renders; the active
// label is kept short because the test font is wider than the device font
// (1.0 em/glyph vs ~0.6 em), so the real "Połączono" label would overflow
// the fixed leading box in the test harness.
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
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('HomeScreen app bar action order', () {
    testWidgets(
      'shows Settings, Add song and network badge from left to right',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        final profile = await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Mik'),
        );
        await repository.setActiveProfile(profile.profileId);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(database),
              networkBadgeProvider.overrideWithValue(
                const NetworkBadgeData(label: 'P', isMaster: false),
              ),
            ],
            child: const MyApp(),
          ),
        );
        await tester.pumpAndSettle();

        // The songbook app bar is visible with all three leading actions.
        expect(find.byIcon(Icons.settings), findsOneWidget);
        expect(find.byIcon(Icons.add), findsOneWidget);
        expect(find.byIcon(Icons.wifi), findsOneWidget);

        // Left-to-right order: Settings < Add song < network badge.
        final settingsX = tester.getTopLeft(find.byIcon(Icons.settings)).dx;
        final addX = tester.getTopLeft(find.byIcon(Icons.add)).dx;
        final badgeX = tester.getTopLeft(find.byIcon(Icons.wifi)).dx;
        expect(settingsX < addX, isTrue,
            reason: 'Settings must sit left of the add action');
        expect(addX < badgeX, isTrue,
            reason: 'Add song must sit left of the network badge');

        await database.close();
      },
    );

    testWidgets(
      'shows a tappable Offline badge when no session is active',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        final profile = await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Mik'),
        );
        await repository.setActiveProfile(profile.profileId);

        // No master server and no client connection: the badge provider
        // resolves to null, i.e. the offline state.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(database),
              networkBadgeProvider.overrideWithValue(null),
            ],
            child: const MyApp(),
          ),
        );
        await tester.pumpAndSettle();

        // The offline badge is visible with the muted wifi-off icon.
        expect(find.text('Offline'), findsOneWidget);
        expect(find.byIcon(Icons.wifi_off), findsOneWidget);

        // Tapping it opens the network screen.
        await tester.tap(find.text('Offline'));
        await tester.pumpAndSettle();

        expect(
          find.text('Sieć Wi-Fi i synchronizacja zespołu'),
          findsOneWidget,
        );

        await database.close();
      },
    );
  });
}
