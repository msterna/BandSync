import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/song_viewer/presentation/providers/metronome_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/musician_notes_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

/// Drummer layout: four swipeable cards —
/// 0. Continuous lyrics, 1. Stage metronome (the default page on open),
/// 2. Musician notes, 3. Team notes (read-only, session-aggregated).
class DrummerView extends ConsumerStatefulWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  const DrummerView({
    super.key,
    required this.song,
    required this.activeProfile,
  });

  @override
  ConsumerState<DrummerView> createState() => _DrummerViewState();
}

class _DrummerViewState extends ConsumerState<DrummerView> {
  // The middle card (metronome) is the landing page when a song is opened.
  final PageController _pageController = PageController(initialPage: 1);

  bool _autoStartInitialized = false;
  bool _autoStartValue = false;
  bool _autoStartLoaded = false;

  static const _labels = ['Tekst', 'Metronom', 'Notatki', 'Notatki zespołu'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoStartInitialized) return;
      _autoStartInitialized = true;
      final notifier = ref.read(metronomeProvider(widget.song.id).notifier);
      notifier.startIfAutoEnabled(widget.song.timeSignature, widget.song.bpm);
      notifier.loadAutoStart().then((value) {
        if (mounted) {
          setState(() {
            _autoStartValue = value;
            _autoStartLoaded = true;
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Long press on the Metronome / Continuous lyrics cards opens the song
  /// editor for this song.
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
                child: _MetronomeCard(
                  song: widget.song,
                  autoStartEnabled: _autoStartValue,
                  autoStartLoaded: _autoStartLoaded,
                  onAutoStartChanged: (value) {
                    setState(() => _autoStartValue = value);
                    ref
                        .read(metronomeProvider(widget.song.id).notifier)
                        .setAutoStart(value);
                  },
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

/// The middle card: big BPM/time-signature readout, a beat lamp blinking in tempo
/// (first beat of the measure highlighted), START/STOP button, quick
/// tempo buttons and the auto-start switch.
class _MetronomeCard extends ConsumerStatefulWidget {
  final SongModel song;
  final bool autoStartEnabled;
  final bool autoStartLoaded;
  final ValueChanged<bool> onAutoStartChanged;

  const _MetronomeCard({
    required this.song,
    required this.autoStartEnabled,
    required this.autoStartLoaded,
    required this.onAutoStartChanged,
  });

  @override
  ConsumerState<_MetronomeCard> createState() => _MetronomeCardState();
}

class _MetronomeCardState extends ConsumerState<_MetronomeCard>
    with AutomaticKeepAliveClientMixin {
  /// Keeps this card — and therefore the per-song [metronomeProvider] it
  /// watches — alive while the PageView shows another page. Without this,
  /// swiping away disposes the card, drops the provider's last listener and
  /// resets the tempo / running state to defaults on return.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context); // required by AutomaticKeepAliveClientMixin.
    final state = ref.watch(metronomeProvider(widget.song.id));
    final notifier = ref.read(metronomeProvider(widget.song.id).notifier);

    // Measure length from the time signature (first group before '/').
    final match = RegExp(r'(\d+)\s*/\s*(\d+)')
        .firstMatch(widget.song.timeSignature);
    final beatsPerMeasure = int.tryParse(match?.group(1) ?? '') ?? 4;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${state.bpm}',
                style: const TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 72,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'BPM',
                style: TextStyle(
                  color: Color(0xFFB0B0B0),
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            widget.song.timeSignature,
            style: const TextStyle(
              color: Color(0xFFFFB74D),
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (widget.song.bpm == null)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Utwór nie ma zapisanego tempa — używane jest domyślne.',
                style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 12),
              ),
            ),
          const SizedBox(height: 24),

          // Beat lamps: the lamp of the current beat lights up; the first
          // beat of the measure uses a bigger, accented lamp.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < beatsPerMeasure; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    width: i == 0 ? 44 : 32,
                    height: i == 0 ? 44 : 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: state.isRunning && state.beatIndex == i
                          ? (i == 0
                                ? const Color(0xFFFF7043)
                                : const Color(0xFFFFB74D))
                          : const Color(0xFF1F1F1F),
                      border: Border.all(
                        color: i == 0
                            ? const Color(0xFFFF7043)
                            : const Color(0xFF4E4E4E),
                        width: 2,
                      ),
                      boxShadow: state.isRunning && state.beatIndex == i
                          ? [
                              BoxShadow(
                                color:
                                    (i == 0
                                            ? const Color(0xFFFF7043)
                                            : const Color(0xFFFFB74D))
                                        .withValues(alpha: 0.55),
                                blurRadius: 18,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 28),

          // Big stage START/STOP button.
          SizedBox(
            width: double.infinity,
            height: 72,
            child: FilledButton(
              onPressed: () => notifier.toggle(widget.song.timeSignature),
              style: FilledButton.styleFrom(
                backgroundColor: state.isRunning
                    ? const Color(0xFFC62828)
                    : const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                textStyle: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              child: Text(state.isRunning ? 'STOP' : 'START'),
            ),
          ),
          const SizedBox(height: 20),

          // Quick tempo adjustment.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final delta in const [-5, -1, 1, 5])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: OutlinedButton(
                    onPressed: () =>
                        notifier.adjustBpm(widget.song.timeSignature, delta),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEDEDED),
                      side: const BorderSide(color: Color(0xFF4E4E4E)),
                      minimumSize: const Size(64, 48),
                    ),
                    child: Text(
                      '${delta > 0 ? '+' : ''}$delta',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          SwitchListTile(
            title: const Text(
              'Automatycznie uruchom metronom po otwarciu utworu',
              style: TextStyle(fontSize: 15),
            ),
            subtitle: const Text(
              'Zapamiętane osobno dla tego utworu',
              style: TextStyle(fontSize: 12, color: Color(0xFFB0B0B0)),
            ),
            value: widget.autoStartEnabled,
            onChanged: widget.autoStartLoaded ? widget.onAutoStartChanged : null,
            activeThumbColor: const Color(0xFFFFB74D),
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}
