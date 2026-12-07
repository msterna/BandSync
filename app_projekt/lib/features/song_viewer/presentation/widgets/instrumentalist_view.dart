import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/musician_notes_view.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';

/// Instrumentalist layout: three swipeable cards —
/// 0. Continuous lyrics, 1. Chords (the default page on open),
/// 2. Musician notes.
class InstrumentalistView extends ConsumerStatefulWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  const InstrumentalistView({
    super.key,
    required this.song,
    required this.chordSets,
    required this.activeProfile,
  });

  @override
  ConsumerState<InstrumentalistView> createState() =>
      _InstrumentalistViewState();
}

class _InstrumentalistViewState extends ConsumerState<InstrumentalistView> {
  // The middle card (chords) is the landing page when a song is opened.
  final PageController _pageController = PageController(initialPage: 1);

  static const _labels = ['Tekst', 'Akordy', 'Notatki'];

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
              ContinuousLyricsView(
                lyrics: widget.song.lyrics,
                onLongPress: _openSongEditor,
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: _openSongEditor,
                child: _ChordsCard(
                  song: widget.song,
                  chordSets: widget.chordSets,
                  activeProfile: widget.activeProfile,
                ),
              ),
              MusicianNotesView(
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

/// The middle card: the selected chord set rendered in monospace with all original
/// whitespace preserved. Shows an empty state (never raw `---` lyrics) when
/// the song has no saved chord sets yet.
class _ChordsCard extends ConsumerStatefulWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  const _ChordsCard({
    required this.song,
    required this.chordSets,
    this.activeProfile,
  });

  @override
  ConsumerState<_ChordsCard> createState() => _ChordsCardState();
}

class _ChordsCardState extends ConsumerState<_ChordsCard> {
  int _selectedSet = 0;

  @override
  void initState() {
    super.initState();
    _selectedSet = _initialSetIndex();
  }

  @override
  void didUpdateWidget(covariant _ChordsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the chord-set-to-profile assignment when the profile changes.
    if (oldWidget.activeProfile?.profileId !=
        widget.activeProfile?.profileId) {
      _selectedSet = _initialSetIndex();
    }
  }

  /// Index of the chord set assigned as the default for the active profile
  /// (`defaultProfileIds`), or the first set when none matches.
  int _initialSetIndex() {
    final profileId = widget.activeProfile?.profileId;
    if (profileId == null) return 0;
    final index = widget.chordSets.indexWhere(
      (set) => set.defaultProfileIds.contains(profileId),
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    final sets = widget.chordSets;

    if (sets.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.music_note_outlined,
                size: 48,
                color: Color(0xFFB0B0B0),
              ),
              SizedBox(height: 16),
              Text(
                'Brak zapisanych akordów dla tego utworu',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Dodaj akordy w Edytorze utworu, aby zobaczyć je w tej karcie.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 14),
              ),
              SizedBox(height: 20),
              // The song editor arrives in a later step.
              TextButton(
                onPressed: null,
                child: Text('Dodaj akordy w Edytorze'),
              ),
            ],
          ),
        ),
      );
    }

    // Keep the selection valid when the chord sets change under us.
    final index = _selectedSet.clamp(0, sets.length - 1);
    final set = sets[index];

    // "Pokaż tonację" / "Pokaż kapodaster (Capo)" settings toggles,
    // scoped to the active musician profile.
    final profileId = widget.activeProfile?.profileId ?? 'default';
    final showKey =
        ref.watch(chordsShowKeyProvider(profileId)).value ?? true;
    final showCapo =
        ref.watch(chordsShowCapoProvider(profileId)).value ?? true;
    final metaParts = <String>[
      if (showKey) 'Tonacja: ${set.key}',
      if (showCapo) 'Capo: ${set.capo}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.song.title,
                style: const TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  metaParts.join('   •   '),
                  style: const TextStyle(
                    color: Color(0xFFFFB74D),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (sets.length > 1)
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: sets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == index;
                return ChoiceChip(
                  label: Text('Zestaw ${i + 1}: ${sets[i].key}'),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedSet = i),
                  backgroundColor: const Color(0xFF1A1A1A),
                  selectedColor: const Color(0xFFFFB74D),
                  labelStyle: TextStyle(
                    color: selected ? Colors.black : const Color(0xFFEDEDED),
                    fontSize: 13,
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 4),
        Expanded(
          child: LyricsText(
            text: set.chords,
            horizontal: true,
            monospace: true,
            color: const Color(0xFFF5F5F5),
            padding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }
}
