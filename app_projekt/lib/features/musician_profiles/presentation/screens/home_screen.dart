import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/presentation/providers/song_selection_provider.dart';
import 'package:app_projekt/features/songs/presentation/screens/songbook_screen.dart';

/// Main app screen: hosts the [SongbookScreen] and shows the Settings,
/// `+` (new song) and network badge actions on the left side of the app bar.
/// The settings screen gathers profile management, font-size preferences,
/// presentation import and database maintenance.
///
/// The top app bar (Settings, `+` and network badge on the left, profile
/// title in the center) can be collapsed with the discreet eye icon — the
/// only action on the right — freeing the vertical space for the songbook.
/// The songbook itself always starts at the very top of the safe area, so
/// collapsing the app bar moves the search bar to the top edge. While
/// hidden, a semi-transparent eye icon sits at the top of the songbook's
/// alphabet-bar column (above letter A) and a downward drag from the top
/// screen edge brings the app bar back.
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

  /// Width reserved for the leading actions row: the Settings and `+` icon
  /// buttons (48 px each) plus the network badge (up to ~113 px with the
  /// widest "Master (n)" label on device fonts). The extra headroom also
  /// fits the test font, where every glyph is a full em wide. AppBar clamps
  /// `leading` to this width, so it must fit the whole row or the rightmost
  /// icon gets clipped.
  static const double _leadingActionsWidth = 240.0;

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
    final selection = ref.watch(songbookSelectionProvider);

    // Entering the multi-select mode always (re-)expands the app bar and
    // keeps it open: the selection bar replaces the normal one below and
    // has no hide (eye) action, so it cannot be collapsed until the user
    // cancels or deletes.
    ref.listen<bool>(
      songbookSelectionProvider.select((state) => state.active),
      (previous, next) {
        if (next && !(previous ?? false)) _showAppBar();
      },
    );

    // The system back gesture / button exits the selection mode instead of
    // popping the screen while it is active.
    return PopScope(
      canPop: !selection.active,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          ref.read(songbookSelectionProvider.notifier).exit();
        }
      },
      child: Scaffold(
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
            child: Column(
              children: [
                // Smooth collapse/expand of the whole top app bar.
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: _appBarVisible
                      ? (selection.active
                            ? _buildSelectionAppBar()
                            : _buildAppBar(profileAsync))
                      : const SizedBox.shrink(),
                ),
                // The songbook always fills the remaining space from the
                // very top: collapsing the app bar moves the search bar to
                // the top edge. The restore eye lives inside the songbook's
                // alphabet-bar column (top-right), shown only while hidden.
                Expanded(
                  child: SongbookScreen(
                    showRestoreButton: !_appBarVisible,
                    onRestoreButtonPressed: _showAppBar,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  /// The collapsible top app bar: Settings, `+` and the network badge on
  /// the left, the profile title in the center and the hide (eye) action
  /// alone on the right.
  Widget _buildAppBar(AsyncValue<MusicianProfileEntity?> profileAsync) {
    return AppBar(
      centerTitle: true,
      // AppBar clamps `leading` to a fixed-width box; reserve enough room
      // for the whole row so no action gets clipped.
      leadingWidth: _leadingActionsWidth,
      leading: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Profile switching, font size, import and song deletion all live
          // in the settings screen now.
          _SettingsAction(),
          // Create a new song from scratch; the editor opens on '/song/new'.
          _NewSongAction(),
          // Discreet network badge: green while hosting ("Master (n)") or
          // connected to a master, muted gray "Offline" otherwise; tapping
          // always opens the network screen.
          _NetworkBadgeAction(),
        ],
      ),
      title: profileAsync.when(
        data: (profile) => Text(
          profile == null
              ? 'Śpiewnik'
              : '${profile.name} • ${MusicianRole.displayName(profile.role)}',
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

  /// App bar shown while the songbook multi-select mode is active: a bare
  /// tri-state checkbox on the left (acting on the visible, search-filtered
  /// songs — its tooltip carries the "Zaznacz/odznacz wszystko" label so no
  /// visible text eats the bar width), the selected counter in the title and
  /// the "Skasuj" / "Anuluj" actions on the right. There is no hide (eye)
  /// action, so the bar stays expanded until the mode ends.
  Widget _buildSelectionAppBar() {
    final selection = ref.watch(songbookSelectionProvider);
    final visibleIds = selection.visibleSongIds;
    final selectedCount = selection.selectedIds.length;
    final someVisibleSelected =
        visibleIds.any(selection.selectedIds.contains);
    // Count first, so the number is never clipped from the right: on very
    // narrow screens only the minimal "($count)" variant fits, while standard
    // widths show "$count zaznaczone" with a single ellipsizable line.
    final isNarrow = MediaQuery.sizeOf(context).width < 360;
    final counterText =
        isNarrow ? '($selectedCount)' : '$selectedCount zaznaczone';

    return AppBar(
      // Left-align the counter so it sits right next to the select-all
      // checkbox instead of floating in the middle of the bar.
      centerTitle: false,
      titleSpacing: 4.0,
      title: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          counterText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      leading: Tooltip(
        message: 'Zaznacz/odznacz wszystko',
        child: Checkbox(
          // Tri-state: checked when every visible song is selected,
          // indeterminate while only some are.
          value: selection.allVisibleSelected
              ? true
              : (someVisibleSelected ? null : false),
          tristate: true,
          onChanged: visibleIds.isEmpty
              ? null
              : (_) => ref
                    .read(songbookSelectionProvider.notifier)
                    .toggleAllVisible(),
        ),
      ),
      leadingWidth: 72.0,
      actions: [
        // Greyed out while nothing is selected.
        TextButton.icon(
          onPressed: selectedCount == 0
              ? null
              : () => _confirmDeleteSelectedSongs(selection.selectedIds),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Skasuj'),
        ),
        TextButton(
          onPressed: () =>
              ref.read(songbookSelectionProvider.notifier).exit(),
          child: const Text('Anuluj'),
        ),
      ],
    );
  }

  /// Confirmation dialog for the bulk delete; on confirm every selected
  /// song is removed from the database and the selection mode ends.
  Future<void> _confirmDeleteSelectedSongs(Set<String> songIds) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Skasuj zaznaczone utwory'),
        content: Text(
          'Czy na pewno chcesz usunąć zaznaczone utwory (${songIds.length})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Skasuj'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final deletedIds = songIds.toList();
    await ref.read(songRepositoryProvider).deleteSongsByIds(deletedIds);
    invalidateSongbookProviders(ref);
    ref.read(songbookSelectionProvider.notifier).exit();
    // The songs are gone locally: tell the band as a live deletion (no full
    // sync round) when a session is active — a no-op offline or before the
    // initial sync completed.
    unawaitedGuarded(
      ref
          .read(liveSongPublisherProvider.notifier)
          .broadcastLiveSongDelete(deletedIds),
    );
  }
}

/// Small app-bar badge showing the live network status: green "Master (n)"
/// while hosting, green "Połączono" as a connected client and a muted gray
/// "Offline" otherwise. Tapping always opens the network screen, so the
/// user can reach it even without an active session.
class _NetworkBadgeAction extends ConsumerWidget {
  const _NetworkBadgeAction();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badge = ref.watch(networkBadgeProvider);
    final offline = badge == null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: offline
              ? const Color(0xFF9E9E9E)
              : const Color(0xFFEDEDED),
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => context.push('/network'),
        icon: Icon(
          offline ? Icons.wifi_off : (badge.isMaster ? Icons.dns : Icons.wifi),
          size: 16.0,
          color: offline ? const Color(0xFF9E9E9E) : const Color(0xFF66BB6A),
        ),
        label: Text(
          offline ? 'Offline' : badge.label,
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
