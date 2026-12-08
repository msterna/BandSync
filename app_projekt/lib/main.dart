import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/profile_selection_screen.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/home_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/features/import/presentation/screens/import_presentation_screen.dart';
import 'package:app_projekt/features/network/presentation/screens/network_session_screen.dart';
import 'package:app_projekt/features/network/presentation/screens/sync_conflict_diff_screen.dart';
import 'package:app_projekt/features/settings/presentation/screens/settings_screen.dart';
import 'package:app_projekt/features/song_editor/presentation/screens/song_editor_screen.dart';

void main() {
  runApp(ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  MyApp({super.key});

  final _router = GoRouter(
    initialLocation: '/',
    routes: [
      // Startup gate: waits for the active profile (stored in shared
      // preferences and verified against the Drift database) and routes to
      // either the songbook or the profile selection screen.
      GoRoute(path: '/', builder: (context, state) => const _StartupGate()),
      GoRoute(
        path: '/profile-selection',
        builder: (context, state) => ProfileSelectionScreen(
          // Opened from Settings: after picking a profile, go back to the
          // settings screen instead of the songbook.
          fromSettings: state.extra == 'settings',
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      // Network management: solo / master server / client connection.
      GoRoute(
        path: '/network',
        builder: (context, state) => const NetworkSessionScreen(),
      ),
      // Sync conflict resolution: side-by-side diff of both song versions.
      GoRoute(
        path: '/network/conflicts',
        builder: (context, state) => const SyncConflictDiffScreen(),
      ),
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(
        path: '/import-presentation',
        builder: (context, state) => const ImportPresentationScreen(),
      ),
      // Song editor: '/song/new' creates a song from scratch,
      // '/song/:id/edit' edits an existing one.
      GoRoute(
        path: '/song/new',
        builder: (context, state) => const SongEditorScreen(),
      ),
      GoRoute(
        path: '/song/:id/edit',
        builder: (context, state) =>
            SongEditorScreen(songId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/song-viewer/:songId',
        builder: (context, state) =>
            SongViewerScreen(songId: state.pathParameters['songId']!),
      ),
    ],
  );

  // This widget is the root of your application.
  //
  // Always-dark theme: primary text #EDEDED, secondary text #C4C4C4 (never
  // darker than #B0B0B0 on the #0D0D0D / #1A1A1A stage backgrounds), and a
  // dark, filled input theme so text fields stay readable no matter where
  // they are opened from.
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'BandSync',
      theme: ThemeData(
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
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: Color(0xFFEDEDED)),
          bodyMedium: TextStyle(color: Color(0xFFEDEDED)),
          bodySmall: TextStyle(color: Color(0xFFC4C4C4)),
          titleMedium: TextStyle(color: Color(0xFFEDEDED)),
        ),
        inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: const Color(0xFF1A1A1A),
          labelStyle: const TextStyle(color: Color(0xFFC4C4C4)),
          floatingLabelStyle: const TextStyle(color: Color(0xFFFFB74D)),
          hintStyle: const TextStyle(color: Color(0xFFB8B8B8)),
          helperStyle: const TextStyle(color: Color(0xFFB8B8B8)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
            borderSide: const BorderSide(color: Color(0xFF4E4E4E)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
            borderSide: const BorderSide(color: Color(0xFF4E4E4E)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
            borderSide: const BorderSide(color: Color(0xFFFFB74D), width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFFB74D),
            foregroundColor: Colors.black,
          ),
        ),
      ),
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
    );
  }
}

/// Shown on startup: resolves the active musician profile (from
/// SharedPreferences, verified against the Drift database) and redirects to
/// the songbook when a valid profile exists, or to the profile selection
/// screen when it does not.
class _StartupGate extends ConsumerWidget {
  const _StartupGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(activeMusicianProfileProvider);

    ref.listen(activeMusicianProfileProvider, (previous, next) {
      if (next is! AsyncLoading) {
        context.go(next.value == null ? '/profile-selection' : '/home');
      }
    });

    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
