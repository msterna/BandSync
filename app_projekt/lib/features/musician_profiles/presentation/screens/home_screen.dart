import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/presentation/screens/songbook_screen.dart';

/// Main app screen: hosts the [SongbookScreen] and shows the network badge,
/// the `+` (new song) and Settings actions on the left side of the app bar.
/// The settings screen gathers profile management, font-size preferences,
/// presentation import and database maintenance.
///
/// The top app bar (network badge, `+` and Settings on the left, profile
/// title in the center) can be collapsed with the discreet eye icon — the
/// only action on the right — freeing the vertical space for the songbook.
/// While hidden, a semi-transparent eye icon in the top-right corner, aligned
/// with the alphabet bar's letters, and a downward drag from the top screen
/// edge bring it back.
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

  /// Size of the restore (eye) button shown while the app bar is collapsed.
  static const double _restoreButtonSize = 36.0;

  /// Vertical gap (px) between the restore button and the top of the
  /// alphabet bar, so the two never share a tap.
  static const double _restoreButtonGap = 12.0;

  /// Space reserved above the songbook while collapsed: the restore button
  /// sits inside it, right above the alphabet bar's top edge.
  static const double _restoreZoneHeight =
      _restoreButtonSize + _restoreButtonGap;

  /// Width of the alphabet bar strip (mirrors `_barWidth` in
  /// `alphabet_bar.dart`); the restore button spans exactly this width so
  /// its icon shares one vertical axis with the letters A-Z.
  static const double _alphabetBarWidth = 28.0;

  /// Right inset (px) of the alphabet bar from the screen edge (mirrors the
  /// right padding of its column in `songbook_screen.dart`); the restore
  /// button uses the same offset.
  static const double _alphabetBarRightInset = 6.0;

  /// Width reserved for the leading actions row: the network badge (up to
  /// ~113 px with the widest "Master (n)" label) plus the `+` and Settings
  /// icon buttons (48 px each). AppBar clamps `leading` to this width, so
  /// it must fit the whole row or the rightmost icon gets clipped.
  static const double _leadingActionsWidth = 216.0;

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
                    // While collapsed, reserve space above the songbook so
                    // the restore eye sits above the alphabet bar's top
                    // edge with a clear gap before the first letter.
                    Expanded(
                      child: _appBarVisible
                          ? const SongbookScreen()
                          : const Padding(
                              padding: EdgeInsets.only(
                                top: _restoreZoneHeight,
                              ),
                              child: SongbookScreen(),
                            ),
                    ),
                  ],
                ),
                // Discreet semi-transparent restore icon in the top-right
                // corner, right above the alphabet bar while collapsed. It
                // mirrors the bar's width and right inset so the icon sits
                // on the same vertical axis as the letters A-Z.
                if (!_appBarVisible)
                  Positioned(
                    top: 0.0,
                    right: _alphabetBarRightInset,
                    child: SizedBox(
                      width: _alphabetBarWidth,
                      height: _restoreButtonSize,
                      child: IconButton(
                        tooltip: 'Pokaż górny pasek',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: _alphabetBarWidth,
                          height: _restoreButtonSize,
                        ),
                        onPressed: _showAppBar,
                        icon: const Icon(
                          Icons.visibility,
                          size: 18,
                          color: Color(0x99EDEDED),
                        ),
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

  /// The collapsible top app bar: the network badge, `+` and Settings on the
  /// left, the profile title in the center and the hide (eye) action alone
  /// on the right.
  Widget _buildAppBar(AsyncValue<MusicianProfileEntity?> profileAsync) {
    return AppBar(
      centerTitle: true,
      // AppBar clamps `leading` to a fixed-width box; reserve enough room
      // for the whole row so no action gets clipped.
      leadingWidth: _leadingActionsWidth,
      leading: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Discreet network badge: green while hosting ("Master (n)") or
          // connected to a master; tapping opens the network screen.
          _NetworkBadgeAction(),
          // Create a new song from scratch; the editor opens on '/song/new'.
          _NewSongAction(),
          // Profile switching, font size, import and song deletion all live
          // in the settings screen now.
          _SettingsAction(),
        ],
      ),
      title: profileAsync.when(
        data: (profile) => Text(
          profile == null ? 'Śpiewnik' : '${profile.name} • ${profile.role}',
        ),
        loading: () => const Text('Śpiewnik'),
        error: (error, stack) => const Text('Śpiewnik'),
      ),
      actions: [
        // The only action on the right: hides the app bar.
        IconButton(
          tooltip: 'Zwiń górny pasek',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.visibility_off, size: 18),
          onPressed: _hideAppBar,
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

/// App-bar action that creates a new song from scratch; the editor opens on
/// '/song/new'.
class _NewSongAction extends StatelessWidget {
  const _NewSongAction();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Nowy utwór',
      icon: const Icon(Icons.add),
      onPressed: () => context.push('/song/new'),
    );
  }
}

/// App-bar action that opens the settings screen: profile switching, font
/// size, import and song deletion all live there now.
class _SettingsAction extends StatelessWidget {
  const _SettingsAction();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Ustawienia',
      icon: const Icon(Icons.settings),
      onPressed: () => context.push('/settings'),
    );
  }
}
