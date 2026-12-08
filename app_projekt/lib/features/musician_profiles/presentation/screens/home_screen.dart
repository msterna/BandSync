import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/presentation/screens/songbook_screen.dart';

/// Main app screen: hosts the [SongbookScreen] and shows an active-profile
/// badge plus a single settings action in the app bar. The settings screen
/// gathers profile management, font-size preferences, presentation import
/// and database maintenance.
///
/// The top app bar (profile name, network status, `+` and Settings) can be
/// collapsed with the discreet eye icon in its leading corner, freeing the
/// vertical space for the songbook. While hidden, a semi-transparent eye
/// icon and a downward drag from the top screen edge bring it back.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Whether the top app bar is expanded.
  bool _appBarVisible = true;

  /// Local Y of the pointer when a pull-down gesture started, used to
  /// re-show the collapsed app bar by dragging down from the top edge.
  double? _pullStartDy;

  /// Height of the top zone whose downward drag re-opens the app bar.
  static const double _topPullZone = 36.0;

  /// Travel distance (px) of the downward drag that re-opens the app bar.
  static const double _pullThreshold = 48.0;

  void _hideAppBar() => setState(() => _appBarVisible = false);

  void _showAppBar() => setState(() => _appBarVisible = true);

  /// Local Y coordinate of [position] inside the render box of [context],
  /// or `null` when the layout has no box yet.
  double? _localDy(BuildContext context, Offset position) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox) return null;
    return renderObject.globalToLocal(position).dy;
  }

  /// Re-opens the collapsed app bar when a drag that started near the top
  /// edge travels far enough downwards.
  void _handlePullMove(BuildContext context, Offset position) {
    if (_appBarVisible) return;
    final start = _pullStartDy;
    if (start == null || start >= _topPullZone) return;
    final current = _localDy(context, position);
    if (current == null || current - start < _pullThreshold) return;
    _pullStartDy = null;
    _showAppBar();
  }

  @override
  Widget build(BuildContext context) {
    // Seed the database with sample songs on first launch (no-op afterwards).
    ref.listen(seedDatabaseProvider, (previous, next) {
      // Listening triggers the provider evaluation.
    });

    final profileAsync = ref.watch(activeMusicianProfileProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Builder(
          builder: (rootContext) => Listener(
            // Pass-through touch tracking: a downward drag from the top
            // edge re-opens the collapsed app bar without blocking the
            // songbook underneath.
            onPointerDown: _appBarVisible
                ? null
                : (event) =>
                      _pullStartDy = _localDy(rootContext, event.position),
            onPointerMove: (event) => _handlePullMove(rootContext, event.position),
            onPointerUp: (_) => _pullStartDy = null,
            onPointerCancel: (_) => _pullStartDy = null,
            child: Stack(
              children: [
                Column(
                  children: [
                    // Smooth collapse/expand of the whole top app bar.
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      alignment: Alignment.topCenter,
                      child: _appBarVisible
                          ? _buildAppBar(profileAsync)
                          : const SizedBox.shrink(),
                    ),
                    const Expanded(child: SongbookScreen()),
                  ],
                ),
                // Discreet semi-transparent restore icon while collapsed.
                if (!_appBarVisible)
                  Positioned(
                    top: 0.0,
                    left: 0.0,
                    child: IconButton(
                      tooltip: 'Pokaż górny pasek',
                      visualDensity: VisualDensity.compact,
                      onPressed: _showAppBar,
                      icon: const Icon(
                        Icons.visibility,
                        size: 18,
                        color: Color(0x99EDEDED),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The collapsible top app bar: profile title, network badge, `+` and
  /// Settings actions plus the eye icon that hides it.
  Widget _buildAppBar(AsyncValue<MusicianProfileEntity?> profileAsync) {
    return AppBar(
      centerTitle: true,
      leading: IconButton(
        tooltip: 'Zwiń górny pasek',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.visibility_off, size: 18),
        onPressed: _hideAppBar,
      ),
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
        const _NetworkBadgeAction(),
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
    );
  }
}

/// Small app-bar badge showing the live network status (master or connected
/// client). Renders nothing in solo/offline mode.
class _NetworkBadgeAction extends ConsumerWidget {
  const _NetworkBadgeAction();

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
