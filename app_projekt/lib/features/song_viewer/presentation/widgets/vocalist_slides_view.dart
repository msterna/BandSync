import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/live_follow_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

/// Vocalist view: one slide at a time with six full-screen touch zones
/// overlaid on top of the slide content.
///
/// Zones:
/// 1. Top-left corner (110x90)  -> jump to slide 1.
/// 2. Top-right corner (110x90) -> toggle the black screen.
/// 3. Bottom bar (full width, 72px high) -> back to the songbook.
/// 4. Left half (middle band)   -> previous slide.
/// 5. Right half (middle band)  -> next slide.
/// 6. Long press anywhere in the middle band -> open the song editor.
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
  static const double _cornerWidth = 110;
  static const double _cornerHeight = 90;
  static const double _bottomBarHeight = 72;

  int _currentSlideIndex = 0;
  bool _isBlackout = false;
  bool _fontMenuOpen = false;

  void _goToFirstSlide() {
    if (_currentSlideIndex != 0) {
      setState(() => _currentSlideIndex = 0);
      _publishSlideIfMaster(0);
      HapticFeedback.selectionClick();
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

  /// While this device hosts the master server, relay manual slide changes
  /// to every connected client.
  void _publishSlideIfMaster(int slideIndex) {
    if (ref.read(masterServerProvider).value?.isRunning ?? false) {
      ref
          .read(masterServerProvider.notifier)
          .publishLiveSlide(widget.songId, slideIndex);
    }
  }

  void _toggleBlackout() {
    setState(() => _isBlackout = !_isBlackout);
    HapticFeedback.mediumImpact();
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

    return ColoredBox(
      color: const Color(0xFF0D0D0D),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Slide content (hidden entirely while the blackout is on).
          if (!_isBlackout) ...[
            SafeArea(
              child: Center(
                child: LyricsText(
                  text: slideText,
                  // Bottom margin leaves room for the slide counter in the
                  // bottom-right corner; AUTO mode fits both dimensions.
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  bottomReserve: _bottomBarHeight + 28,
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: Text(
                'Slajd ${index + 1} / ${slides.length}',
                style: const TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
              ),
            ),
            _buildFontMenu(),
          ],

          // Touch zones. Always present: in blackout mode the center taps
          // restore the content.
          //
          // 1. Top-left corner -> jump back to slide 1.
          _buildCornerZone(
            alignment: Alignment.topLeft,
            onTap: _isBlackout ? _toggleBlackout : _goToFirstSlide,
          ),
          // 2. Top-right corner -> toggle the black screen.
          _buildCornerZone(
            alignment: Alignment.topRight,
            onTap: _toggleBlackout,
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _bottomBarHeight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // Safe exit even when the master force-opened this song: with
              // nothing to pop, fall back to the songbook at /home.
              onTap: () =>
                  context.canPop() ? context.pop() : context.go('/home'),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: 0,
            top: _cornerHeight,
            bottom: _bottomBarHeight,
            width: MediaQuery.sizeOf(context).width / 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _isBlackout ? _toggleBlackout : _previousSlide,
              onLongPress: _isBlackout ? null : _openEditor,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            right: 0,
            top: _cornerHeight,
            bottom: _bottomBarHeight,
            width: MediaQuery.sizeOf(context).width / 2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _isBlackout ? _toggleBlackout : _nextSlide,
              onLongPress: _isBlackout ? null : _openEditor,
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCornerZone({
    required Alignment alignment,
    required VoidCallback onTap,
  }) {
    return Align(
      alignment: alignment,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const SizedBox(width: _cornerWidth, height: _cornerHeight),
      ),
    );
  }

  /// Discrete semi-transparent font-size icon centered at the very top of
  /// the safe area, between the two corner touch zones, so it never
  /// conflicts with "back to slide 1" or the black screen.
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
