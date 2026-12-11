import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matcher/matcher.dart' as matcher;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/profile_selection_screen.dart';

/// Builds a fresh router for every test. A single GoRouter instance shared
/// between tests breaks them: a navigation performed in one test (e.g.
/// `context.go('/home')`) would carry over into the next one, which then
/// pumps the songbook stub instead of the profile selection screen.
GoRouter _createRouter() {
  return GoRouter(
    initialLocation: '/profile-selection',
    routes: [
      GoRoute(
        path: '/profile-selection',
        builder: (context, state) => const ProfileSelectionScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('HOME'))),
      ),
    ],
  );
}

/// Pumps the profile selection screen on top of the real repository and a
/// real in-memory Drift database, so the UI flow exercises the same
/// persistence channel (Drift + SharedPreferences) the app uses.
///
/// Note: the SharedPreferences mock store is reset in `setUp` (before the
/// tests seed their profiles), never here — resetting after seeding would
/// wipe the prepared `active_profile_id`.
Future<void> _pumpScreen(
  WidgetTester tester,
  AppDatabase database,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: MaterialApp.router(
        title: 'BandSync',
        theme: ThemeData(useMaterial3: true),
        routerConfig: _createRouter(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<MusicianProfileEntity> _createProfile(
  MusicianProfileRepositoryImpl repository,
  String role,
  String name,
) async {
  return repository.createProfile(
    MusicianProfileEntity.newProfile(role: role, name: name),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    // Fresh empty SharedPreferences store per test (must run before the
    // tests seed their data, not after).
    SharedPreferences.setMockInitialValues({});
  });

  group('ProfileSelectionScreen', () {
    testWidgets(
      'creates a profile, makes it active and navigates to the songbook',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        await _pumpScreen(tester, database);

        expect(find.text('Brak profili. Dodaj pierwszy profil.'),
            findsOneWidget);

        await tester.tap(find.text('Utwórz nowy profil'));
        await tester.pumpAndSettle();

        // Open the role dropdown: it must offer exactly the roles from
        // MusicianRole.all.
        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        for (final role in MusicianRole.all) {
          expect(find.text(role), findsNWidgets(1), reason: 'role: $role');
        }
        await tester.tap(find.text('Wokalista').last);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'Mik');
        await tester.pump();

        await tester.tap(find.text('Utwórz'));
        await tester.pumpAndSettle();

        // The dialog was popped and the app navigated to /home.
        expect(find.text('HOME'), findsOneWidget);
        expect(find.text('Mik'), findsNothing);

        // The new profile was saved to the database and became the active
        // one (the pointer lives in SharedPreferences).
        final profiles = await repository.getAllProfiles();
        expect(profiles, hasLength(1));
        expect(profiles.single.name, 'Mik');
        expect(profiles.single.role, 'Wokalista');

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('active_profile_id'),
          profiles.single.profileId,
        );

        await database.close();
      },
    );

    testWidgets('edits a profile name and saves it', (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      final repository = MusicianProfileRepositoryImpl(database: database);
      await _createProfile(repository, 'Instrumentalista', 'Gitara 1');
      await _pumpScreen(tester, database);

      expect(find.text('Gitara 1'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      expect(find.text('Edytuj profil'), findsOneWidget);

      // Replace the prefilled name.
      final field = find.byType(TextField);
      final controller =
          tester.widget<TextField>(field).controller as TextEditingController;
      controller.text = 'Gitara 2';
      await tester.pump();

      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();

      expect(find.text('Gitara 2'), findsOneWidget);
      expect(find.text('Gitara 1'), findsNothing);

      // The change was persisted to the database (same profileId, new name).
      final saved = (await repository.getAllProfiles()).single;
      expect(saved.name, 'Gitara 2');
      expect(saved.role, 'Instrumentalista');

      await database.close();
    });

    testWidgets(
      'deleting the active profile with another existing switches to it',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        final mike = await _createProfile(repository, 'Wokalista', 'Mike');
        final jo = await _createProfile(repository, 'Perkusista', 'Jo');
        await repository.setActiveProfile(mike.profileId);
        await _pumpScreen(tester, database);

        expect(find.text('Mike'), findsOneWidget);
        expect(find.text('Jo'), findsOneWidget);

        // The active profile carries the check indicator.
        expect(
          find.descendant(
            of: find.ancestor(
              of: find.text('Mike'),
              matching: find.byType(ListTile),
            ).first,
            matching: find.byIcon(Icons.check_circle),
          ),
          findsOneWidget,
        );

        // Ask for deletion from Mike's card.
        await tester.tap(
          find.descendant(
            of: find.ancestor(
              of: find.text('Mike'),
              matching: find.byType(ListTile),
            ).first,
            matching: find.byIcon(Icons.delete),
          ),
        );
        await tester.pumpAndSettle();

        // Confirm in the dialog.
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Usuń'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mike'), findsNothing);
        expect(find.text('Jo'), findsOneWidget);

        // The active pointer was moved to the remaining profile.
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('active_profile_id'), jo.profileId);

        await database.close();
      },
    );

    testWidgets(
      'deleting the last profile shows the empty state and clears the pointer',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        final repository = MusicianProfileRepositoryImpl(database: database);
        final mike = await _createProfile(repository, 'Wokalista', 'Mike');
        await repository.setActiveProfile(mike.profileId);
        await _pumpScreen(tester, database);

        expect(find.text('Mike'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.ancestor(
              of: find.text('Mike'),
              matching: find.byType(ListTile),
            ).first,
            matching: find.byIcon(Icons.delete),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Usuń'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Brak profili. Dodaj pierwszy profil.'),
            findsOneWidget);

        // No profiles are left in the database and the pointer is cleared.
        expect(await repository.getAllProfiles(), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('active_profile_id'), matcher.isNull);

        await database.close();
      },
    );
  });
}
