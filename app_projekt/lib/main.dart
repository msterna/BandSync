import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/widgets/network_lifecycle_observer.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/live_follow_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/profile_selection_screen.dart';
import 'package:app_projekt/features/musician_profiles/presentation/screens/home_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/screens/song_viewer_screen.dart';
import 'package:app_projekt/features/import/presentation/screens/import_presentation_screen.dart';
import 'package:app_projekt/features/network/presentation/screens/network_session_screen.dart';
import 'package:app_projekt/features/network/presentation/screens/sync_conflict_diff_screen.dart';
import 'package:app_projekt/features/network/presentation/widgets/profile_merge_dialog_host.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/settings/presentation/screens/settings_screen.dart';
import 'package:app_projekt/features/song_editor/presentation/screens/song_editor_screen.dart';

void main() {
  runApp(
    const ProviderScope(
      child: WakeLockManager(
        // Resumes the Wi-Fi session after the screen wakes up: verifies and
        // re-binds the master server socket / mDNS, verifies or reconnects
        // the client connection (see NetworkLifecycleObserver).
        child: NetworkLifecycleObserver(child: MyApp()),
      ),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  // Dedupe state for the global live-follow listener, kept here (not in
  // NetworkSessionScreen) so live song/slide following survives navigation
  // back to the songbook.
  String? _lastLiveSongId;
  int _lastLiveSongEventId = 0;
  String? _lastLiveSlideKey;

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
    // Global live-follow listener: handles `live_song_changed` /
    // `live_slide_changed` no matter which screen is open. Lives in the app
    // root so it is never torn down by navigation (NetworkSessionScreen
    // disposal used to kill the only listener).
    ref.listen(
      clientConnectionProvider.select((asyncValue) => asyncValue.value),
      (previous, next) => _handleClientStatus(next),
    );
    // While this device hosts the master server, push the current live
    // state to every client that just got authorized.
    ref.listen(
      masterServerProvider.select((asyncValue) => asyncValue.value),
      (previous, next) => _handleMasterStatus(next, previous),
    );

    return MaterialApp.router(
      title: 'BandSync',
      // Force Polish UI: framework-level labels from the material_ui fork
      // (text selection menus, back button tooltips, etc.) default to
      // English without explicit localization delegates.
      locale: const Locale('pl'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
      // Host of the global profile-merge dialog: placed above the router's
      // navigator, so the "Połącz z istniejącym" prompt appears on any
      // screen, not only on the network one.
      builder: (context, child) =>
          ProfileMergeDialogHost(child: child ?? const SizedBox.shrink()),
      routerConfig: _router,
    );
  }

  /// Client side of live control: navigates to the song the master is
  /// showing and feeds the live slide index to the vocalist slides view.
  /// Runs only while connected and "follow leader live" is enabled.
  void _handleClientStatus(ClientStatus? status) {
    if (status == null ||
        !status.isConnected ||
        !status.followLive) {
      _lastLiveSongId = null;
      _lastLiveSongEventId = 0;
      _lastLiveSlideKey = null;
      return;
    }
    final songId = status.liveSongId;
    if (songId == null) return;

    // `live_song_changed` is a one-shot event keyed by [ClientStatus.
    // liveSongEventId]: only a brand-new event id pulls the client into the
    // song, so widget rebuilds or `live_slide_changed` updates never drag
    // the client back after the musician left the song.
    if (songId != _lastLiveSongId ||
        status.liveSongEventId != _lastLiveSongEventId) {
      _lastLiveSongId = songId;
      _lastLiveSongEventId = status.liveSongEventId;
      _lastLiveSlideKey = null;
      _openSongLive(songId);
    }

    // Slide updates only apply while this exact song is open on the client.
    final currentLocation = _currentTopLocation;
    if (currentLocation != '/song-viewer/$songId') return;

    final slideIndex = status.liveSlideIndex;
    if (slideIndex == null) return;
    final slideKey = '$songId#$slideIndex';
    if (slideKey == _lastLiveSlideKey) return;
    _lastLiveSlideKey = slideKey;
    // Store the request even if it arrives right after the song was opened:
    // VocalistSlidesView reads the last target when it build, so an early
    // message is never lost.
    unawaited(
      ref
          .read(liveSlideTargetProvider.notifier)
          .apply(songId: songId, slideIndex: slideIndex)
          .catchError((_) {}),
    );
  }

  /// Opens the live song on the client without losing the songbook: pushes
  /// `/home` -> `/song-viewer/<id>` so the back stack stays intact, or swaps
  /// the currently open song viewer in place when another one is displayed.
  ///
  /// Swapping in place is what keeps repeated `live_song_changed` events from
  /// the master (5 songs in a row, the client taps nothing) stacking one
  /// route per song: the stack stays `[/home, /song-viewer/<id>]`, so a
  /// single back always returns to the songbook.
  void _openSongLive(String songId) {
    final target = '/song-viewer/$songId';
    if (_currentTopLocation.startsWith('/song-viewer/')) {
      _router.pushReplacement(target);
    } else {
      _router.push(target);
    }
  }

  /// Real location of the topmost route on the stack (e.g.
  /// `/song-viewer/<id>`).
  ///
  /// [GoRouter.routerDelegate]'s `currentConfiguration.fullPath` is not
  /// usable here: it is built from the route *patterns* and skips the
  /// `ImperativeRouteMatch` wrappers that `push` / `pushReplacement` create,
  /// so while a pushed song viewer is on screen it still reported `/home` —
  /// every live song change then stacked another route instead of replacing
  /// the open one. `lastOrNull.matchedLocation` is the real path of the
  /// current top page, whatever navigation created it.
  String get _currentTopLocation {
    final configuration = _router.routerDelegate.currentConfiguration;
    return configuration.lastOrNull?.matchedLocation ?? '';
  }

  /// Master side of live control: when the number of authorized clients
  /// grows, a device just joined, so send it the song/slide already on
  /// screen.
  void _handleMasterStatus(
    MasterServerStatus? status,
    MasterServerStatus? previous,
  ) {
    if (status == null || !status.isRunning) return;
    final previousAuthorized =
        (previous != null && previous.isRunning)
            ? previous.authorizedClientCount
            : 0;
    if (status.authorizedClientCount > previousAuthorized) {
      ref.read(masterServerProvider.notifier).broadcastCurrentLiveState();
    }
  }
}

/// App-wide screen wake-lock manager (see [keepScreenOnProvider]).
///
/// While the "Podtrzymuj włączony ekran" setting is on (the default), the
/// screen stays on in every view — the songbook and the stage views alike.
/// `WakelockPlus.toggle` is (re)applied:
///
///  * when the setting is first loaded from SharedPreferences,
///  * every time the setting switches,
///  * after every `AppLifecycleState.resumed`, so returning from the
///    background never loses the lock.
///
/// Previously the lock lived in [SongViewerScreen] only: it was enabled in
/// `initState` and disabled in `dispose`, so leaving the song (back to the
/// songbook) switched the screen saver back on. The lock now belongs to the
/// app root, and views no longer touch `WakelockPlus` at all.
///
/// The `WakelockPlus` calls talk to a platform channel that does not exist
/// in widget tests or on web, so every call is awaited inside a
/// try/catch: a missing channel never surfaces as an error.
class WakeLockManager extends ConsumerStatefulWidget {
  const WakeLockManager({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WakeLockManager> createState() => _WakeLockManagerState();
}

class _WakeLockManagerState extends ConsumerState<WakeLockManager>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Applies the wake-lock according to [keepOn]. Never throws: a missing
  /// platform channel (widget tests, web) is swallowed.
  Future<void> apply(bool keepOn) async {
    try {
      await WakelockPlus.toggle(enable: keepOn);
    } catch (_) {
      // No platform channel available: the app keeps working without
      // the lock.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Fires when the setting first resolves from SharedPreferences and on
    // every switch after that.
    ref.listen(keepScreenOnProvider, (previous, next) {
      if (next case AsyncData(value: final value)) {
        unawaited(apply(value));
      }
    });
    return widget.child;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final value = ref.read(keepScreenOnProvider).value;
    if (value != null) unawaited(apply(value));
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
