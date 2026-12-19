import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/live_follow_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

/// The system UI mode restored when leaving the Vocalist slide view: the
/// standard edge-to-edge mode used by the rest of the app (status bar and
/// navigation bar visible).
const SystemUiMode _restoredSystemUiMode = SystemUiMode.edgeToEdge;

/// The immersive mode entered when the Vocalist slide view is shown: both
/// system bars are hidden so the slide fills the whole tablet screen. The
/// "sticky" variant lets a quick edge-swipe temporarily reveal the bars
/// (to check the time or battery) without permanently leaving fullscreen.
const SystemUiMode _immersiveSystemUiMode = SystemUiMode.immersiveSticky;

/// Splits raw lyrics into slides on the `---` separator, dropping empty
/// slides. Returns an empty list when there is no usable lyrics content.
List<String> splitSlides(String lyrics) {
  return lyrics
      .split('---')
      .map((slide) => slide.trim())
      .where((slide) => slide.isNotEmpty)
      .toList();
}

/// Vocalist view: one slide at a time with five touch zones overlaid on top
/// of the slide content, split vertically as 1/4 | 1/2 | 1/4.
///
/// Zones (song view):
/// 1. Top band, left half   -> back to the songbook.
/// 2. Top band, right half  -> jump to slide 1.
/// 3. Middle band, left half  -> previous slide; long press opens the editor.
/// 4. Middle band, right half -> next slide; long press opens the editor.
/// 5. Bottom band (full width) -> enable the black screen.
///
/// Zones (blackout): the screen splits into two equal halves — the left one
/// goes back to the songbook, the right one restores the current song.
///
/// A fast horizontal swipe over the slide performs the same navigation as
/// the middle zones: a left swipe goes to the next slide, a right swipe
/// goes back (same haptics and master-side live sync). While the blackout
/// is on the two tap halves keep their plain behavior — no slide swiping
/// in the background.
class VocalistSlidesView extends ConsumerStatefulWidget {
  final List<String> slides;

  /// Id of the song being presented; the editor opens for this song.
  final String songId;

  const VocalistSlidesView({
    super.key,
    required this.slides,
    required this.songId,
  });

  @override
  ConsumerState<VocalistSlidesView> createState() => _VocalistSlidesViewState();
}

class _VocalistSlidesViewState extends ConsumerState<VocalistSlidesView> {
  /// Vertical share of the screen taken by the top and bottom touch bands
  /// (the middle band gets the remaining half).
  static const int _bandFlex = 1;
  static const int _middleFlex = 2;

  /// Minimum absolute horizontal release speed (logical px/s) that counts
  /// as a slide swipe; slower releases (finger micro-jitters while tapping
  /// a touch zone) must not switch slides.
  static const double _swipeVelocityThreshold = 200;

  int _currentSlideIndex = 0;
  bool _isBlackout = false;
  bool _fontMenuOpen = false;

  @override
  void initState() {
    super.initState();
    // Fullscreen for the stage: hide both system bars so the slide fills the
    // whole tablet screen. The layout is NOT shifted (the SafeArea insets are
    // already handled by the slide content), and the "sticky" variant lets a
    // quick edge-swipe temporarily reveal the bars without permanently
    // leaving fullscreen.
    SystemChrome.setEnabledSystemUIMode(_immersiveSystemUiMode);
  }

  @override
  void dispose() {
    // Restore the standard system bars when leaving the Vocalist view so the
    // status bar returns on every other screen.
    SystemChrome.setEnabledSystemUIMode(_restoredSystemUiMode);
    super.dispose();
  }

  void _goToFirstSlide() {
    HapticFeedback.selectionClick();
    if (_currentSlideIndex != 0) {
      setState(() => _currentSlideIndex = 0);
      _publishSlideIfMaster(0);
    }
  }

  void _previousSlide() {
    if (_currentSlideIndex > 0) {
      setState(() => _currentSlideIndex--);
      _publishSlideIfMaster(_currentSlideIndex);
      HapticFeedback.selectionClick();
    }
  }

  void _nextSlide() {
    if (_currentSlideIndex < widget.slides.length - 1) {
      setState(() => _currentSlideIndex++);
      _publishSlideIfMaster(_currentSlideIndex);
      HapticFeedback.selectionClick();
    }
  }

  /// Slide swiping on the five-zone song view: a fast left swipe advances
  /// to the next slide, a fast right swipe goes back — the same navigation,
  /// haptics and master-side live sync as tapping the middle touch zones.
  void _onSlideSwipeEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -_swipeVelocityThreshold) {
      _nextSlide();
    } else if (velocity > _swipeVelocityThreshold) {
      _previousSlide();
    }
  }

  /// While this device hosts the master server, relay manual slide changes
  /// to every connected client.
  void _publishSlideIfMaster(int slideIndex) {
    if (ref.read(masterServerProvider).value?.isRunning ?? false) {
      ref
          .read(masterServerProvider.notifier)
          .publishLiveSlide(widget.songId, slideIndex);
    }
  }

  void _enableBlackout() {
    setState(() => _isBlackout = true);
    HapticFeedback.mediumImpact();
  }

  void _disableBlackout() {
    setState(() => _isBlackout = false);
    HapticFeedback.mediumImpact();
  }

  /// Safe exit even when the master force-opened this song: with nothing to
  /// pop, fall back to the songbook at /home.
  void _goToSongbook() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  void _openEditor() {
    HapticFeedback.mediumImpact();
    openSongEditorOrShowLocked(context, ref, widget.songId);
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;

    // Follow the slide pushed by the master over the network: the request
    // is already clamped to the slide count by LiveSlideTargetNotifier.
    // The target survives in the provider until this view consumes it, so a
    // message arriving right after the song opened is still applied here
    // (first build included).
    final target = ref.watch(liveSlideTargetProvider);
    if (target != null && target.songId == widget.songId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (target.slideIndex != _currentSlideIndex) {
          setState(() => _currentSlideIndex = target.slideIndex);
        }
        ref.read(liveSlideTargetProvider.notifier).clear();
      });
    }

    if (slides.isEmpty) {
      return const Center(
        child: Text(
          'Brak tekstu dla tego utworu',
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 18),
        ),
      );
    }

    // Keep the index valid when the song changes under us.
    final index = _currentSlideIndex.clamp(0, slides.length - 1);
    final slideText = slides[index];

    // The bottom band (blackout zone) takes a quarter of the screen: AUTO
    // mode keeps the lyrics clear of it via the reserved bottom space.
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomReserve =
        screenHeight * (_bandFlex / (_bandFlex + _middleFlex + _bandFlex));

    return ColoredBox(
      color: const Color(0xFF0D0D0D),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Slide content (hidden entirely while the blackout is on). The
          // text is centered horizontally: the Vocalist reads from a distance
          // and there are no chords to align against, so the slide should sit
          // in the middle of the (now fullscreen) tablet screen.
          if (!_isBlackout) ...[
            SafeArea(
              child: Center(
                child: LyricsText(
                  text: slideText,
                  // AUTO mode fits both dimensions against the shrunken area.
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  bottomReserve: bottomReserve,
                  alignment: LyricsAlignment.center,
                ),
              ),
            ),
            // Slide counter kept well inside the safe area so the rounded
            // screen corners never clip it.
            SafeArea(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 28, bottom: 16),
                  child: Text(
                    'Slajd ${index + 1} / ${slides.length}',
                    style: const TextStyle(
                      color: Color(0xFFB0B0B0),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],

          // Touch zones: five bands in the song view, two halves in blackout.
          if (_isBlackout) _buildBlackoutZones() else _buildTouchZones(),

          // Font-size menu on top of everything so it stays tappable.
          if (!_isBlackout) _buildFontMenu(),
        ],
      ),
    );
  }

  /// Five touch zones in vertical proportions 1/4 | 1/2 | 1/4. The Column
  /// re-lays out on every window resize, so the zones always track the
  /// current screen size.
  ///
  /// The overlay also listens for a horizontal slide swipe. Quick taps and
  /// long presses still resolve in the inner zone detectors first (they win
  /// the gesture arena before a horizontal drag can be accepted), so the
  /// five zones keep working exactly as before.
  Widget _buildTouchZones() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: _onSlideSwipeEnd,
      child: Column(
        children: [
          // Top band (1/4): left half goes back to the songbook, right half
          // jumps to slide 1.
          Expanded(
            flex: _bandFlex,
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _goToSongbook,
                    child: const SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _goToFirstSlide,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
          // Middle band (1/2): previous/next slide; long press opens the
          // editor (respecting the stage-edit lock).
          Expanded(
            flex: _middleFlex,
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _previousSlide,
                    onLongPress: _openEditor,
                    child: const SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _nextSlide,
                    onLongPress: _openEditor,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
          // Bottom band (1/4, full width): enable the black screen.
          Expanded(
            flex: _bandFlex,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _enableBlackout,
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  /// Two equal touch halves shown while the blackout is on: the left one
  /// returns to the songbook, the right one restores the current song.
  Widget _buildBlackoutZones() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _goToSongbook,
            child: const SizedBox.expand(),
          ),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _disableBlackout,
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }

  /// Discrete semi-transparent font-size icon centered at the very top of
  /// the safe area, between the two top touch zones, so it never conflicts
  /// with "back to songbook" or "jump to slide 1".
  Widget _buildFontMenu() {
    final modeAsync = ref.watch(songFontSizeModeProvider);

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: _fontMenuOpen
            ? _FontSelectorPopup(
                modeAsync: modeAsync,
                onClose: () => setState(() => _fontMenuOpen = false),
              )
            : IconButton(
                onPressed: () => setState(() => _fontMenuOpen = true),
                icon: const Icon(
                  Icons.format_size,
                  color: Color(0x66EDEDED),
                  size: 20,
                ),
                tooltip: 'Rozmiar czcionki',
              ),
      ),
    );
  }
}

/// Small popup listing all font-size modes; the active one is highlighted.
class _FontSelectorPopup extends ConsumerWidget {
  final AsyncValue<SongFontSizeMode> modeAsync;
  final VoidCallback onClose;

  const _FontSelectorPopup({required this.modeAsync, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = modeAsync.value;

    return Material(
      color: const Color(0xFF1A1A1A),
      borderRadius: BorderRadius.circular(10),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in SongFontSizeMode.values)
              InkWell(
                onTap: () {
                  ref.read(songFontSizeModeProvider.notifier).setMode(mode);
                  onClose();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mode == current
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 16,
                        color: mode == current
                            ? const Color(0xFFFFB74D)
                            : const Color(0xFFB0B0B0),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        mode.label,
                        style: const TextStyle(
                          color: Color(0xFFEDEDED),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
