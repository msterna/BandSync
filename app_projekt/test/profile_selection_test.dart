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
import 'package:app_projekt/features/musician_profiles/presentation/screens/profile_selection_screen.dart';

/// In-memory stand-in for the profile repository: keeps the widget tests in
/// flutter_test's fake-async zone (no real SQLite I/O is needed to exercise
/// the UI flow).
class InMemoryMusicianProfileRepository implements MusicianProfileRepository {
  final Map<String, MusicianProfileEntity> profiles = {};
  String? activeProfileId;

  InMemoryMusicianProfileRepository({
    List<MusicianProfileEntity> initial = const [],
    this.activeProfileId,
  }) {
    for (final profile in initial) {
      profiles[profile.profileId] = profile;
    }
  }

  @override
  Future<List<MusicianProfileEntity>> getAllProfiles() async {
    return profiles.values.toList();
  }

  @override
  Future<MusicianProfileEntity> createProfile(MusicianProfileEntity profile) async {
    profiles[profile.profileId] = profile;
    return profile;
  }

  @override
  Future<MusicianProfileEntity> updateProfile(MusicianProfileEntity profile) async {
    profiles[profile.profileId] = profile;
    return profile;
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    profiles.remove(profileId);
    if (activeProfileId == profileId) {
      activeProfileId = null;
    }
  }

  @override
  Future<MusicianProfileEntity?> getActiveProfile() async {
    final id = activeProfileId;
    if (id == null) return null;
    return profiles[id];
  }

  @override
  Future<void> setActiveProfile(String profileId) async {
    activeProfileId = profileId;
  }

  @override
  Future<void> clearActiveProfile() async {
    activeProfileId = null;
  }
}

final GoRouter _router = GoRouter(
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

Future<void> _pumpScreen(
  WidgetTester tester,
  InMemoryMusicianProfileRepository repo,
) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        musicianProfileRepositoryProvider.overrideWithValue(repo),
        appDatabaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
      ],
      child: MaterialApp.router(
        title: 'BandSync',
        theme: ThemeData(useMaterial3: true),
        routerConfig: _router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('ProfileSelectionScreen', () {
    testWidgets(
      'creates a profile, makes it active and navigates to the songbook',
      (tester) async {
        await _pumpScreen(tester, InMemoryMusicianProfileRepository());

        expect(find.text('Brak profili. Dodaj pierwszy profil.'), findsOneWidget);

        await tester.tap(find.text('Utwórz nowy profil'));
        await tester.pumpAndSettle();

        // Pick a role and enter a name in the dialog.
        await tester.tap(find.text('Wybierz rolę'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wokalista').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Mik');
        await tester.pump();

        await tester.tap(find.text('Utwórz'));
        await tester.pumpAndSettle();

        // The dialog was popped and the app navigated to /home.
        expect(find.text('HOME'), findsOneWidget);
        expect(find.text('Mik'), findsNothing);

        final prefs = await SharedPreferences.getInstance();
        final activeId = prefs.getString('active_profile_id');
        expect(activeId, matcher.isNotNull);
      },
    );

    testWidgets(
      'edits a profile name and saves it',
      (tester) async {
        final git = MusicianProfileEntity.newProfile(
          role: 'Instrumentalista',
          name: 'Gitara 1',
        );
        await _pumpScreen(
          tester,
          InMemoryMusicianProfileRepository(initial: [git]),
        );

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
      },
    );

    testWidgets(
      'deleting the active profile with another existing switches to it',
      (tester) async {
        final mike =
            MusicianProfileEntity.newProfile(role: 'Wokalista', name: 'Mike');
        final jo =
            MusicianProfileEntity.newProfile(role: 'Perkusista', name: 'Jo');
        final repo = InMemoryMusicianProfileRepository(
          initial: [mike, jo],
          activeProfileId: mike.profileId,
        );
        await _pumpScreen(tester, repo);

        expect(find.text('Mike'), findsOneWidget);
        expect(find.text('Jo'), findsOneWidget);

        // Ask for deletion from Mike's card.
        await tester.tap(
          find.descendant(
            of: find.ancestor(of: find.text('Mike'), matching: find.byType(ListTile))
                .first,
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
      },
    );

    testWidgets(
      'deleting the last profile shows the empty state and clears the pointer',
      (tester) async {
        final mike =
            MusicianProfileEntity.newProfile(role: 'Wokalista', name: 'Mike');
        final repo = InMemoryMusicianProfileRepository(
          initial: [mike],
          activeProfileId: mike.profileId,
        );
        await _pumpScreen(tester, repo);

        await tester.tap(
          find.descendant(
            of: find.ancestor(
                of: find.text('Mike'), matching: find.byType(ListTile)).first,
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

        expect(
          find.text('Brak profili. Dodaj pierwszy profil.'),
          findsOneWidget,
        );

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('active_profile_id'), matcher.isNull);
      },
    );
  });
}
