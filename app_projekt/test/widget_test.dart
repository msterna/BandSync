// App-level smoke test: pumps the real [MyApp] (startup gate + go_router)
// on top of an in-memory Drift database and verifies the startup routing:
// without any profile the app lands on the profile selection screen, with
// an active profile it lands on the songbook (HomeScreen).
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('MyApp startup gate', () {
    testWidgets(
      'shows the profile selection screen when no profile exists',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(database)],
            child: const MyApp(),
          ),
        );
        await tester.pumpAndSettle();

        // The startup gate redirected to '/profile-selection'.
        expect(find.text('Wybierz profil muzyka'), findsOneWidget);
        expect(find.text('Brak profili. Dodaj pierwszy profil.'),
            findsOneWidget);
        expect(find.text('Utwórz nowy profil'), findsOneWidget);

        await database.close();
      },
    );

    testWidgets(
      'shows the songbook when an active profile exists',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        final profile = await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokalista', name: 'Mik'),
        );
        await repository.setActiveProfile(profile.profileId);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [appDatabaseProvider.overrideWithValue(database)],
            child: const MyApp(),
          ),
        );
        await tester.pumpAndSettle();

        // The startup gate redirected to '/home': the songbook app bar
        // shows the active profile as "<name> • <role>".
        expect(find.text('Mik • Wokalista'), findsOneWidget);
        expect(find.text('Wybierz profil muzyka'), findsNothing);

        await database.close();
      },
    );
  });
}
