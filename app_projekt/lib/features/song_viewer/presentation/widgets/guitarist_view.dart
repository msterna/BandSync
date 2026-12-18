import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/chords_card.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/musician_notes_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';

/// Guitarist layout: four swipeable cards —
/// 0. Continuous lyrics, 1. Chords (the default page on open),
/// 2. Musician notes, 3. Team notes (read-only, session-aggregated).
///
/// The chords card shows the original key and the capo from the profile's
/// default chord set, exactly as stored — no transposition control (that
/// one belongs to the Instrumentalist layout).
class GuitaristView extends ConsumerStatefulWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  const GuitaristView({
    super.key,
    required this.song,
    required this.chordSets,
    required this.activeProfile,
  });

  @override
  ConsumerState<GuitaristView> createState() => _GuitaristViewState();
}

class _GuitaristViewState extends ConsumerState<GuitaristView> {
  // The middle card (chords) is the landing page when a song is opened.
  final PageController _pageController = PageController(initialPage: 1);

  static const _labels = ['Tekst', 'Akordy', 'Notatki', 'Notatki zespołu'];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Long press on the Chords / Continuous lyrics cards opens the song
  /// editor for this song (blocked while the stage edit lock is on).
  void _openSongEditor() {
    HapticFeedback.mediumImpact();
    openSongEditorOrShowLocked(context, ref, widget.song.id);
  }

  @override
  Widget build(BuildContext context) {
    final profileId = widget.activeProfile?.profileId ?? 'default';
    final showBottomTabs =
        ref.watch(chordsShowBottomTabsProvider(profileId)).value ?? true;

    return Column(
      children: [
        Expanded(
          child: DraggablePageView(
            controller: _pageController,
            children: [
              // Left-aligned: the text stays pinned to the left edge, matching
              // the chord card (chords sit above their syllables with exact
              // whitespace and must never be re-aligned).
              ContinuousLyricsView(
                lyrics: widget.song.lyrics,
                onLongPress: _openSongEditor,
                alignment: LyricsAlignment.left,
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: _openSongEditor,
                child: ChordsCard(
                  song: widget.song,
                  chordSets: widget.chordSets,
                  activeProfile: widget.activeProfile,
                  withCapo: true,
                  // The guitarist has no transposition at all.
                  withTransposition: false,
                ),
              ),
              MusicianNotesView(
                songId: widget.song.id,
                activeProfile: widget.activeProfile,
              ),
              TeamNotesView(
                songId: widget.song.id,
                activeProfile: widget.activeProfile,
              ),
            ],
          ),
        ),
        // Hidden when the profile disabled the bottom tab bar; pages are
        // then switched by dragging only.
        if (showBottomTabs)
          PageTabBar(
            controller: _pageController,
            labels: _labels,
            pageCount: 4,
          ),
      ],
    );
  }
}
