import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/transposition_control.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

/// Middle card of the Guitarist and Instrumentalist layouts: the selected
/// chord set rendered in monospace with all original whitespace preserved.
///
/// The key and every chord are displayed **exactly as stored** — the app
/// never re-derives them. When [withTransposition] is set (Instrumentalist
/// layout only) and the active profile's "Pokaż transpozycję" flag is on
/// (default on), the card additionally shows the semitone transposition
/// control (-12..+12): an informational value the player dials into the
/// instrument's Transpose setting, persisted per song + profile. The
/// Guitarist layout shows only the key and the capo.
///
/// Shows an empty state (never raw `---` lyrics) when the song has no saved
/// chord sets yet.
class ChordsCard extends ConsumerStatefulWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  /// Show the "Capo" line from the chord set (Guitarist layout only — the
  /// Instrumentalist layout has no capo at all).
  final bool withCapo;

  /// Show the semitone transposition control (-12..+12) under the key/capo
  /// header (Instrumentalist layout only — the Guitarist layout has no
  /// transposition at all).
  final bool withTransposition;

  const ChordsCard({
    super.key,
    required this.song,
    required this.chordSets,
    required this.activeProfile,
    this.withCapo = false,
    this.withTransposition = false,
  });

  @override
  ConsumerState<ChordsCard> createState() => _ChordsCardState();
}

class _ChordsCardState extends ConsumerState<ChordsCard> {
  int _selectedSet = 0;

  @override
  void initState() {
    super.initState();
    _selectedSet = _initialSetIndex();
  }

  @override
  void didUpdateWidget(covariant ChordsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the chord-set-to-profile assignment when the profile changes.
    if (oldWidget.activeProfile?.profileId !=
        widget.activeProfile?.profileId) {
      _selectedSet = _initialSetIndex();
    }
  }

  /// The chord sets visible to the active profile. A set is shown only when it
  /// explicitly lists the active profile id in `visibleProfileIds`; a set
  /// assigned to nobody (empty list) is hidden from every profile, as are sets
  /// assigned exclusively to other musicians.
  List<ChordSetModel> get _visibleSets {
    final profileId = widget.activeProfile?.profileId;
    if (profileId == null) return const [];
    return widget.chordSets
        .where((set) => set.visibleProfileIds.contains(profileId))
        .toList();
  }

  /// Index (into [_visibleSets]) of the chord set assigned as the default
  /// for the active profile (`defaultProfileIds`), or the first visible set
  /// when none matches.
  int _initialSetIndex() {
    final profileId = widget.activeProfile?.profileId;
    if (profileId == null) return 0;
    final visible = _visibleSets;
    if (visible.isEmpty) return 0;
    final index = visible.indexWhere(
      (set) => set.defaultProfileIds.contains(profileId),
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    final sets = _visibleSets;

    if (widget.chordSets.isEmpty) {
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

    // Chord sets exist, but none is visible for the active profile: show a
    // readable empty state instead of leaking another musician's sets.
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
                'Brak zestawów akordów przypisanych do tego profilu',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Ten utwór ma akordy, ale żaden zestaw nie jest wyświetlany dla tego profilu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    // Keep the selection valid when the chord sets change under us.
    final index = _selectedSet.clamp(0, sets.length - 1);
    final set = sets[index];

    // "Pokaż tonację" / "Pokaż kapodaster (Capo)" / "Pokaż transpozycję"
    // settings toggles, scoped to the active musician profile. The capo
    // and transposition lines are layout-specific (guitarist /
    // instrumentalist) and never render outside their own layout.
    final profileId = widget.activeProfile?.profileId ?? 'default';
    final showKey =
        ref.watch(chordsShowKeyProvider(profileId)).value ?? true;
    final showCapo = widget.withCapo &&
        (ref.watch(chordsShowCapoProvider(profileId)).value ?? true);
    final showTransposition = widget.withTransposition &&
        (ref.watch(chordsShowTranspositionProvider(profileId)).value ?? true);

    // The key and chords are shown exactly as stored — the transposition
    // value (shown by the control below) is informational only.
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
              if (showTransposition) ...[
                const SizedBox(height: 8),
                TranspositionControl(
                  songId: widget.song.id,
                  profileId: profileId,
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
                final keyLabel = sets[i].key.trim();
                return ChoiceChip(
                  label: Text(keyLabel.isEmpty ? 'Zestaw ${i + 1}' : keyLabel),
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
            // Chord sheets only: `^`/`_` markers become reduced-size
            // superscript / subscript runs (stacked pairs as one column);
            // lyrics and notes never parse them.
            parseChordScript: true,
          ),
        ),
      ],
    );
  }
}
