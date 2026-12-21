import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/own_notes_card.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';

/// Sound engineer layout ("Realizator" role): three swipeable cards —
/// 0. Continuous lyrics, 1. Engineer notes (the default page on open),
/// 2. Team notes (read-only, session-aggregated).
///
/// The notes card shows the song title on top and the engineer's note
/// for this song + profile below it, editable via a long press or the
/// discreet edit button. The shared font-size modes drive only the note
/// text (manual sizes use the mode's fixed size; AUTO fits the note to
/// the area inside the SafeArea in 2D with a 14 px legibility floor) —
/// the song title is fixed chrome: the same compact size in every mode
/// and profile, never scaled (see [OwnNotesCard]).
class SoundEngineerView extends ConsumerStatefulWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  const SoundEngineerView({
    super.key,
    required this.song,
    required this.activeProfile,
  });

  @override
  ConsumerState<SoundEngineerView> createState() => _SoundEngineerViewState();
}

class _SoundEngineerViewState extends ConsumerState<SoundEngineerView> {
  // The notes card (right) is the landing page when a song is opened.
  final PageController _pageController = PageController(initialPage: 1);

  static const _labels = ['Tekst', 'Notatki', 'Notatki zespołu'];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Long press on the lyrics card (or on the notes card without an active
  /// profile) opens the song editor for this song (blocked while the stage
  /// edit lock is on).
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
              ContinuousLyricsView(
                lyrics: widget.song.lyrics,
                onLongPress: _openSongEditor,
              ),
              // Long press on the notes card edits the engineer's note — or
              // falls back to the song editor without an active profile.
              OwnNotesCard(
                song: widget.song,
                activeProfile: widget.activeProfile,
                headerLabel: 'NOTATKI REALIZATORA',
                emptyHint:
                    'Brak notatek. Przytrzymaj palcem lub dotknij ikony edycji, '
                    'aby dodać notatki realizatora.',
                editTooltip: 'Edytuj notatki realizatora',
                sheetTitle: 'EDYCJA NOTATKI REALIZATORA',
                sheetHint: 'Twoje notatki realizatora do tego utworu…',
                onLongPressWithoutProfile: _openSongEditor,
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
            pageCount: 3,
          ),
      ],
    );
  }
}
