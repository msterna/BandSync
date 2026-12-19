import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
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

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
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
    );
  }

  /// The top handle bar: a return button (tap → back to slides) and a
  /// centered grabber pill hinting at the swipe-down gesture. A downward drag
  /// starting on this bar is taken by the outer vertical PageView, which
  /// returns to the slides page.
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
}
