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
/// (a return button, two font-size controls and a swipe-down grabber) and two
/// horizontal tabs: the vocalist's own editable notes (default, left) and the
/// band's team notes (right), switched by swiping horizontally or tapping the
/// bottom tab bar.
///
/// The two font-size controls are independent: "Slajdy" drives the projected
/// slide text ([songFontSizeModeProvider]) and "Notatki" drives both notes
/// tabs on this screen ([notesFontSizeModeProvider]) — changing one never
/// affects the other. The controls live here (not on the fullscreen slide
/// view) so the projected slide stays free of any UI.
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

/// The two font-size popups of the notes screen's top bar.
enum _FontMenu { slides, notes }

class _VocalistNotesScreenState extends ConsumerState<VocalistNotesScreen> {
  final PageController _pageController = PageController();

  /// Which font-size popup is open (if any). The controls were moved here
  /// from the fullscreen slide view, which must stay free of any UI so it can
  /// be projected; choosing a mode still drives the text on the page behind,
  /// because both screens share their provider. Only one popup can be open at
  /// a time; opening one closes the other, and any tap outside the popup
  /// dismisses it.
  _FontMenu? _openFontMenu;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watched once and shared by both notes tabs (and the popup below): the
    // NOTES font-size setting, independent of the projected slide size.
    final notesFontMode = ref.watch(notesFontSizeModeProvider);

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
                  // same shared card every role uses for its NOTATKI page, but
                  // driven by the NOTES font-size setting (independent of the
                  // projected slide size).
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
                    fontModeAsync: notesFontMode,
                  ),
                  // Right tab: the band's team notes (the shared preview card),
                  // following the same NOTES font-size setting.
                  TeamNotesView(
                    songId: widget.song.id,
                    activeProfile: widget.activeProfile,
                    fontModeAsync: notesFontMode,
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
        if (_openFontMenu != null) ...[
          // Transparent barrier under the popup: a tap anywhere outside it
          // closes the menu. It claims taps only (no drag handlers), so a
          // swipe down through it still returns to the slides.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _openFontMenu = null),
            ),
          ),
          // The popup itself is a screen-level overlay (a later Stack child),
          // so it paints on top of the notes cards and always stays tappable.
          _buildFontPopup(),
        ],
      ],
    );
  }

  /// The top handle bar: a return button (tap → back to slides), the two
  /// font-size controls (moved here from the fullscreen slide view) and a
  /// grabber pill hinting at the swipe-down gesture. A downward drag starting
  /// on this bar is taken by the outer vertical PageView, which returns to
  /// the slides page.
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
            _buildFontModeButton(
              icon: Icons.slideshow,
              label: 'Slajdy',
              tooltip: 'Rozmiar czcionki slajdów (prezentacja)',
              onPressed: () => setState(
                () => _openFontMenu =
                    _openFontMenu == _FontMenu.slides ? null : _FontMenu.slides,
              ),
            ),
            _buildFontModeButton(
              icon: Icons.notes,
              label: 'Notatki',
              tooltip: 'Rozmiar czcionki notatek (wokalisty i zespołu)',
              onPressed: () => setState(
                () => _openFontMenu =
                    _openFontMenu == _FontMenu.notes ? null : _FontMenu.notes,
              ),
            ),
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

  /// Fixed width of a font-size button in the top bar; it keeps the two
  /// popups' anchor offsets stable (see [_buildFontPopup]). Sized for the
  /// widest label ("Notatki") under the square Ahem test font, where every
  /// glyph is as wide as its fontSize.
  static const double _fontButtonWidth = 120;

  /// A compact icon + label button for one font-size control (the `tT`
  /// controls moved from the slide view, now split into slides and notes).
  /// Tapping it toggles the matching mode selector; choosing a mode persists
  /// it and re-fits the text on the page behind.
  Widget _buildFontModeButton({
    required IconData icon,
    required String label,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: _fontButtonWidth,
        height: 48,
        child: InkWell(
          onTap: onPressed,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: const Color(0xFFEDEDED)),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFEDEDED),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The open font-size popup, anchored just below the button that opened it.
  /// It is a child of the screen-level [Stack] (not the top handle) so it
  /// paints on top of the notes cards. The bar's top edge sits at the status-
  /// bar inset (the handle is wrapped in a SafeArea), so the offset accounts
  /// for it; on a test surface (no insets) the popup lands at y = 52.
  Widget _buildFontPopup() {
    final topInset = MediaQuery.of(context).padding.top;
    final menu = _openFontMenu!;
    return Positioned(
      top: topInset + 52,
      // Below the button that opened it: the back button is 48 px wide and
      // each font button is [_fontButtonWidth] wide.
      left: menu == _FontMenu.slides ? 48 : 48 + _fontButtonWidth,
      child: menu == _FontMenu.slides
          ? _FontSelectorPopup(
              modeAsync: ref.watch(songFontSizeModeProvider),
              onSelect: (mode) {
                ref.read(songFontSizeModeProvider.notifier).setMode(mode);
                setState(() => _openFontMenu = null);
              },
            )
          : _FontSelectorPopup(
              modeAsync: ref.watch(notesFontSizeModeProvider),
              onSelect: (mode) {
                ref.read(notesFontSizeModeProvider.notifier).setMode(mode);
                setState(() => _openFontMenu = null);
              },
            ),
    );
  }
}

/// Small popup listing all font-size modes; the active one is highlighted.
/// Purely presentational: the parent watches the matching provider and
/// persists the choice through [onSelect].
class _FontSelectorPopup extends StatelessWidget {
  final AsyncValue<SongFontSizeMode> modeAsync;

  /// Called with the chosen mode (the parent persists it and closes).
  final void Function(SongFontSizeMode mode) onSelect;

  const _FontSelectorPopup({required this.modeAsync, required this.onSelect});

  @override
  Widget build(BuildContext context) {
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
                onTap: () => onSelect(mode),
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
