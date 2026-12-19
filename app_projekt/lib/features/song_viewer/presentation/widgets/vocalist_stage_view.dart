import 'package:material_ui/material_ui.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/vocalist_notes_screen.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/vocalist_slides_view.dart';

/// The Vocalist's full stage view: a vertical two-page navigation.
///
/// Page 0 is the existing [VocalistSlidesView] (the fullscreen slide deck,
/// swiped horizontally). Swiping UP from the slides reveals page 1 — the
/// [VocalistNotesScreen] (the vocalist's own notes + team notes tabs). Swiping
/// DOWN from the notes screen, or tapping its top return handle, returns to
/// the slides. The two axes never conflict: horizontal swipes navigate within
/// a page (slides / notes tabs), vertical swipes switch between the two pages.
class VocalistStageView extends StatefulWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  const VocalistStageView({
    super.key,
    required this.song,
    required this.activeProfile,
  });

  @override
  State<VocalistStageView> createState() => _VocalistStageViewState();
}

class _VocalistStageViewState extends State<VocalistStageView> {
  final PageController _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Returns to the slides page (page 0) — used by the notes screen's top
  /// return handle. A downward swipe from the notes page does this too, via
  /// the [PageView] itself.
  void _goToSlides() {
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      children: [
        VocalistSlidesView(
          slides: splitSlides(widget.song.lyrics),
          songId: widget.song.id,
        ),
        VocalistNotesScreen(
          song: widget.song,
          activeProfile: widget.activeProfile,
          onBack: _goToSlides,
        ),
      ],
    );
  }
}
