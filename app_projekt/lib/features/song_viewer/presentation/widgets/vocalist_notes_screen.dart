import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/own_notes_card.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';

/// The Vocalist's NOTATKI screen — the second page of the vertical stage
/// navigation, reached by swiping up from the slides. It has a top handle bar
/// (a return button + a swipe-down grabber) and two horizontal tabs: the
/// vocalist's own editable notes (default, left) and the band's team notes
/// (right), switched by swiping horizontally or tapping the bottom tab bar.
class VocalistNotesScreen extends ConsumerStatefulWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  /// Called to return to the slides page (the vertical PageView's page 0).
  final VoidCallback onBack;

  const VocalistNotesScreen({
    super.key,
    required this.song,
    required this.activeProfile,
    required this.onBack,
  });

  @override
  ConsumerState<VocalistNotesScreen> createState() => _VocalistNotesScreenState();
}

class _VocalistNotesScreenState extends ConsumerState<VocalistNotesScreen> {
  final PageController _pageController = PageController();

  /// Whether the font-size selector popup is open. The control was moved
  /// here from the fullscreen slide view (which must stay free of any UI so
  /// it can be projected); changing the mode still drives the slide text,
  /// because both screens share [songFontSizeModeProvider].
  bool _fontMenuOpen = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            _buildTopHandle(),
            Expanded(
              child: DraggablePageView(
                controller: _pageController,
                children: [
                  // Left tab (default): the vocalist's own editable notes — the
                  // same shared card every role uses for its NOTATKI page.
                  OwnNotesCard(
                    song: widget.song,
                    activeProfile: widget.activeProfile,
                    headerLabel: 'NOTATKI WOKALISTY',
                    emptyHint:
                        'Brak notatek. Przytrzymaj palcem lub dotknij ikony edycji, '
                        'aby dodać notatki wokalisty.',
                    editTooltip: 'Edytuj notatki wokalisty',
                    sheetTitle: 'EDYCJA NOTATKI WOKALISTY',
                    sheetHint: 'Twoje notatki wokalisty do tego utworu…',
                  ),
                  // Right tab: the band's team notes (the shared preview card).
                  TeamNotesView(
                    songId: widget.song.id,
                    activeProfile: widget.activeProfile,
                  ),
                ],
              ),
            ),
            PageTabBar(
              controller: _pageController,
              labels: const ['Notatki wokalisty', 'Notatki zespołu'],
              pageCount: 2,
            ),
          ],
        ),
        // Font-size popup on top of everything: the notes cards (a later
        // Column child) would otherwise paint over a popup anchored in the top
        // handle. It is a screen-level overlay, so it always stays tappable.
        if (_fontMenuOpen) _buildFontPopup(),
      ],
    );
  }

  /// The top handle bar: a return button (tap → back to slides), the font-size
  /// control (moved here from the fullscreen slide view) and a grabber pill
  /// hinting at the swipe-down gesture. A downward drag starting on this bar
  /// is taken by the outer vertical PageView, which returns to the slides page.
  Widget _buildTopHandle() {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 48,
        color: const Color(0xFF1A1A1A),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Wróć do slajdów',
              icon: const Icon(Icons.arrow_upward, size: 24),
              color: const Color(0xFFEDEDED),
              onPressed: widget.onBack,
            ),
            _buildFontButton(),
            const Expanded(child: SizedBox()),
            // Grabber pill — a visual hint that the screen can be swiped down.
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(right: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF4E4E4E),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The font-size icon button (the `tT` control moved from the slide view).
  /// Tapping it opens the mode selector; choosing a mode persists it and
  /// re-fits the slide text on the page behind.
  Widget _buildFontButton() {
    return IconButton(
      onPressed: () => setState(() => _fontMenuOpen = true),
      icon: const Icon(
        Icons.format_size,
        color: Color(0x66EDEDED),
        size: 20,
      ),
      tooltip: 'Rozmiar czcionki',
    );
  }

  /// The font-size popup, anchored just below the font button in the top bar.
  /// It is a child of the screen-level [Stack] (not the top handle) so it
  /// paints on top of the notes cards. The bar's top edge sits at the status-
  /// bar inset (the handle is wrapped in a SafeArea), so the offset accounts
  /// for it; on a test surface (no insets) the popup lands at y = 52.
  Widget _buildFontPopup() {
    final topInset = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topInset + 52,
      left: 48,
      child: _FontSelectorPopup(
        modeAsync: ref.watch(songFontSizeModeProvider),
        onClose: () => setState(() => _fontMenuOpen = false),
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
