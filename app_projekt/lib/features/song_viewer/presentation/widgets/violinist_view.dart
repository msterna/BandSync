import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/musician_notes_view.dart';

/// Violinist layout ("Skrzypce" role): three swipeable cards —
/// 0. Continuous lyrics, 1. Title (the default page on open),
/// 2. Musician notes.
///
/// The middle card is optimized for weak eyesight: no chords at all, an
/// optionally large key line on top (the "Pokaż tonację" toggle of the
/// active profile) and the song title in the main area with every word on
/// its own line, scaled (2D AUTO) so the longest word fills the card width
/// and all lines fit without scrolling.
class ViolinistView extends ConsumerStatefulWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  const ViolinistView({
    super.key,
    required this.song,
    required this.chordSets,
    required this.activeProfile,
  });

  @override
  ConsumerState<ViolinistView> createState() => _ViolinistViewState();
}

class _ViolinistViewState extends ConsumerState<ViolinistView> {
  // The middle card (title) is the landing page when a song is opened.
  final PageController _pageController = PageController(initialPage: 1);

  static const _labels = ['Tekst', 'Tytuł', 'Notatki'];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Long press on the lyrics / title cards opens the song editor for this
  /// song (blocked while the stage edit lock is on).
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
                child: _ViolinistTitleCard(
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

/// The middle card: the song title, one word per line, scaled so the
/// longest word fills the available width. Above it — when the profile's
/// "Pokaż tonację" toggle is on — the key of the chord set assigned to
/// this profile, rendered large and clearly.
class _ViolinistTitleCard extends ConsumerWidget {
  final SongModel song;
  final List<ChordSetModel> chordSets;
  final MusicianProfileEntity? activeProfile;

  const _ViolinistTitleCard({
    required this.song,
    required this.chordSets,
    required this.activeProfile,
  });

  /// Index of the chord set assigned as the default for the active profile
  /// (`defaultProfileIds`), or the first set when none matches.
  int _selectedSetIndex() {
    final profileId = activeProfile?.profileId;
    if (profileId == null) return 0;
    final index = chordSets.indexWhere(
      (set) => set.defaultProfileIds.contains(profileId),
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // "Pokaż tonację" settings toggle, scoped to the active profile.
    final profileId = activeProfile?.profileId ?? 'default';
    final showKey = ref.watch(chordsShowKeyProvider(profileId)).value ?? true;

    String? key;
    if (showKey && chordSets.isNotEmpty) {
      final index = _selectedSetIndex().clamp(0, chordSets.length - 1);
      key = chordSets[index].key;
    }

    // One word per line, centered; empty title yields an empty card.
    final words = song.title
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    String? longestWord;
    for (final word in words) {
      if (longestWord == null || word.length > longestWord.length) {
        longestWord = word;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          if (key != null)
            Padding(
              padding: const EdgeInsets.only(top: 16.0),
              child: Text(
                'Tonacja: $key',
                style: const TextStyle(
                  color: Color(0xFFFFB74D),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          Expanded(
            child: _AutoSizedTitle(
              text: words.join('\n'),
              longestWord: longestWord,
            ),
          ),
        ],
      ),
    );
  }
}

/// The song title scaled to its visible area, one word per line.
///
/// In AUTO mode the font is the largest size where BOTH the natural
/// (unwrapped) width of the longest word fits the width AND the stacked
/// words fit the height — the longest word therefore fills the card width.
/// Manual font-size modes use their fixed size instead.
class _AutoSizedTitle extends ConsumerWidget {
  final String text;
  final String? longestWord;

  const _AutoSizedTitle({required this.text, required this.longestWord});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref
        .watch(songFontSizeModeProvider)
        .when(
          data: (mode) => mode,
          loading: () => SongFontSizeMode.medium,
          error: (_, _) => SongFontSizeMode.medium,
        );

    // Rebuilds directly on window resizes, like [LyricsText]. The fallback
    // box is the SAFE area, never the raw screen size: in landscape the
    // left/right padding is the Dynamic Island / notch and must not be
    // counted as usable space.
    final mediaQuery = MediaQuery.of(context);
    final mediaPadding = mediaQuery.padding;
    final safeWidth = mediaQuery.size.width -
        math.max(0.0, mediaPadding.left + mediaPadding.right);
    final safeHeight = mediaQuery.size.height -
        math.max(0.0, mediaPadding.top + mediaPadding.bottom);
    final word = longestWord ?? '';

    return LayoutBuilder(
      builder: (context, constraints) {
        // The constraints already come from inside the surrounding
        // SafeArea, so the Dynamic Island insets are excluded.
        final viewportWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : safeWidth;
        final viewportHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : safeHeight;

        final fixedSize = mode.fixedSize;
        final fontSize = fixedSize ??
            (word.isEmpty
                ? 14.0
                : LyricsText.autoFitFontSize(
                    maxWidth: viewportWidth,
                    maxHeight: viewportHeight,
                    fits: (size) {
                      final style = TextStyle(fontSize: size, height: 1.35);

                      // Every word sits on its own line, so no wrapping can
                      // happen: the natural width of the longest word must
                      // fit the available width.
                      final natural = TextPainter(
                        text: TextSpan(text: word, style: style),
                        textDirection: TextDirection.ltr,
                      )..layout(maxWidth: double.infinity);
                      if (natural.width > viewportWidth) return false;

                      // All stacked words must fit the card height.
                      final block = TextPainter(
                        text: TextSpan(text: text, style: style),
                        textDirection: TextDirection.ltr,
                      )..layout(maxWidth: double.infinity);
                      return block.height <= viewportHeight;
                    },
                  ));

        return Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            softWrap: false,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.35,
              color: const Color(0xFFEDEDED),
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      },
    );
  }
}
