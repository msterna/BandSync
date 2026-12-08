import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/presentation/screens/songbook_screen.dart';

/// Main app screen: hosts the [SongbookScreen] and shows an active-profile
/// badge plus a single settings action in the app bar. The settings screen
/// gathers profile management, font-size preferences, presentation import
/// and database maintenance.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Seed the database with sample songs on first launch (no-op afterwards).
    ref.listen(seedDatabaseProvider, (previous, next) {
      // Listening triggers the provider evaluation.
    });

    final profileAsync = ref.watch(activeMusicianProfileProvider);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: profileAsync.when(
          data: (profile) => Text(
            profile == null ? 'Śpiewnik' : '${profile.name} • ${profile.role}',
          ),
          loading: () => const Text('Śpiewnik'),
          error: (error, stack) => const Text('Śpiewnik'),
        ),
        actions: [
          // Discrete network badge: green while hosting ("Master (n)") or
          // connected to a master; tapping opens the network screen.
          _NetworkBadgeAction(),
          // Create a new song from scratch; the editor opens on '/song/new'.
          IconButton(
            tooltip: 'Nowy utwór',
            icon: const Icon(Icons.add),
            onPressed: () => context.push('/song/new'),
          ),
          // Only the settings action remains: profile switching, font size,
          // import and song deletion all live in the settings screen now.
          IconButton(
            tooltip: 'Ustawienia',
            icon: const Icon(Icons.settings),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: const SongbookScreen(),
    );
  }
}

/// Small app-bar badge showing the live network status (master or connected
/// client). Renders nothing in solo/offline mode.
class _NetworkBadgeAction extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badge = ref.watch(networkBadgeProvider);
    if (badge == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFEDEDED),
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => context.push('/network'),
        icon: Icon(
          badge.isMaster ? Icons.dns : Icons.wifi,
          size: 16.0,
          color: const Color(0xFF66BB6A),
        ),
        label: Text(
          badge.label,
          style: const TextStyle(fontSize: 12.0),
        ),
      ),
    );
  }
}
