import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/team_notes_view.dart';

/// Sound engineer layout ("Realizator" role): three swipeable cards —
/// 0. Continuous lyrics, 1. Engineer notes (the default page on open),
/// 2. Team notes (read-only, session-aggregated).
///
/// The notes card shows a large song title on top and the engineer's note
/// for this song + profile below it, editable via a long press or the
/// discreet edit button. Both cards follow the shared font-size modes:
/// manual sizes scale the note text and title proportionally, AUTO fits
/// the whole notes card (title + note) to the available area inside the
/// SafeArea in 2D with a 14 px legibility floor for the note text.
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
              GestureDetector(
                // Long press on the notes card edits the engineer's note —
                // or falls back to the song editor without an active profile.
                behavior: HitTestBehavior.opaque,
                onLongPress: () {
                  final profileId = widget.activeProfile?.profileId;
                  if (profileId == null) {
                    _openSongEditor();
                    return;
                  }
                  final initialNote = ref
                      .read(noteForProfileProvider((widget.song.id, profileId)))
                      .value ??
                      '';
                  _showNoteEditor(
                    context: context,
                    ref: ref,
                    songId: widget.song.id,
                    profileId: profileId,
                    initialNote: initialNote,
                  );
                },
                child: _EngineerNotesCard(
                  song: widget.song,
                  activeProfile: widget.activeProfile,
                ),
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

/// The notes card: a large song title on top and the engineer's note for
/// this song + profile below it (reactive via `noteForProfileProvider`,
/// which tracks `songDatabaseRevisionProvider`).
///
/// Font-size modes: manual sizes use the mode's fixed size for the note
/// text and scale the title proportionally ([_titleRatio]); AUTO fits the
/// whole card (title + note) to the available area in 2D — the largest note
/// size (floor: [_minAutoNoteSize] px) for which both dimensions fit, so
/// long notes stay legible and scroll vertically instead of shrinking below
/// readability. The measure/render contract mirrors [LyricsText]: identical
/// pinned styles (`inherit: false`, fixed `letterSpacing: 0.0`) and
/// `TextScaler.noScaling` on both the [TextPainter] measurement and the
/// rendered text in AUTO mode.
class _EngineerNotesCard extends ConsumerWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  /// Card padding (all sides) reserved around the title/note block.
  static const double _cardPadding = 24.0;

  /// Base (design) sizes of the card: the note text and the title.
  static const double _baseNoteSize = 16.0;
  static const double _baseTitleSize = 28.0;

  /// The title always renders [_titleRatio] times the note text size, in
  /// every font-size mode.
  static const double _titleRatio = _baseTitleSize / _baseNoteSize;

  /// Legibility floor for the AUTO note text (same as continuous lyrics).
  static const double _minAutoNoteSize = 14.0;

  /// Vertical gaps inside the card (title -> header, header -> note).
  static const double _gapTitle = 24.0;
  static const double _gapHeader = 8.0;

  /// Height reserved for the "NOTATKI REALIZATORA" header row (label +
  /// compact edit icon button) in the AUTO fit — fixed chrome, not fitted.
  static const double _headerRowHeight = 40.0;

  /// The empty-state hint rendered when the profile has no note for the
  /// song.
  static const String _emptyHint =
      'Brak notatek. Przytrzymaj palcem lub dotknij ikony edycji, '
      'aby dodać notatki realizatora.';

  const _EngineerNotesCard({
    required this.song,
    required this.activeProfile,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileId = activeProfile?.profileId;
    final hasProfile = profileId != null;
    // The engineer's note is keyed by (songId, profileId); without an
    // active profile there is no note to show.
    final notesAsync = hasProfile
        ? ref.watch(noteForProfileProvider((song.id, profileId)))
        : const AsyncValue<String>.data('');

    final mode = ref.watch(songFontSizeModeProvider).when(
          data: (mode) => mode,
          loading: () => SongFontSizeMode.medium,
          error: (_, _) => SongFontSizeMode.medium,
        );

    return notesAsync.when(
      data: (note) => LayoutBuilder(
        builder: (context, constraints) {
          // Rebuilds directly on window resizes, like [LyricsText]. The fit
          // box is the smaller of the finite parent constraint and the SAFE
          // area — in landscape the left/right media padding is the Dynamic
          // Island / notch and must not be counted as usable space, and the
          // unbounded fallback is the safe area, never the raw screen size.
          final mediaQuery = MediaQuery.of(context);
          final mediaPadding = mediaQuery.padding;
          final safeWidth = mediaQuery.size.width -
              math.max(0.0, mediaPadding.left + mediaPadding.right);
          final safeHeight = mediaQuery.size.height -
              math.max(0.0, mediaPadding.top + mediaPadding.bottom);

          final viewportWidth = math.min(
            constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : double.infinity,
            safeWidth,
          );
          final viewportHeight = math.min(
            constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : double.infinity,
            safeHeight,
          );

          final boxWidth = math.max(
            0.0,
            viewportWidth - _cardPadding * 2 - LyricsText.autoFitSlackPx,
          );
          final boxHeight = math.max(
            0.0,
            viewportHeight - _cardPadding * 2 - LyricsText.autoFitSlackPx,
          );

          // What the note area renders: the stored note, or the hint. The
          // fit measures exactly this text in exactly this style.
          final isHint = note.trim().isEmpty;
          final displayNote = isHint ? _emptyHint : note;

          TextStyle noteStyleFor(double size) => TextStyle(
                inherit: false,
                fontSize: size,
                height: 1.4,
                letterSpacing: 0.0,
                color: isHint
                    ? const Color(0xFFB0B0B0)
                    : const Color(0xFFEDEDED),
                fontStyle: isHint ? FontStyle.italic : null,
              );

          TextStyle titleStyleFor(double size) => TextStyle(
                inherit: false,
                fontSize: size,
                height: 1.3,
                letterSpacing: 0.0,
                fontWeight: FontWeight.bold,
                color: const Color(0xFFEDEDED),
              );

          final fixedSize = mode.fixedSize;
          final double noteFontSize;
          if (fixedSize != null) {
            // Manual mode: the mode's fixed size IS the note text size; the
            // title scales proportionally.
            noteFontSize = fixedSize;
          } else {
            // AUTO: the largest note size (down to the legibility floor) for
            // which title + header + note fit BOTH dimensions of the card.
            noteFontSize = LyricsText.autoFitFontSize(
              maxWidth: boxWidth,
              maxHeight: boxHeight,
              minAutoSize: _minAutoNoteSize,
              fits: (size) {
                // Both painters pin `textScaler: TextScaler.noScaling` — the
                // same unscaled measure/render contract as [LyricsText] (the
                // AUTO render below is unscaled too, so the iOS system
                // Dynamic Type scaler must never multiply the fitted size).
                final titlePainter = TextPainter(
                  text: TextSpan(
                    text: song.title,
                    style: titleStyleFor(size * _titleRatio),
                  ),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.noScaling,
                )..layout(maxWidth: boxWidth);

                final notePainter = TextPainter(
                  text: TextSpan(text: displayNote, style: noteStyleFor(size)),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.noScaling,
                )..layout(maxWidth: boxWidth);

                return titlePainter.height +
                        _gapTitle +
                        _headerRowHeight +
                        _gapHeader +
                        notePainter.height <=
                    boxHeight;
              },
            );
          }

          final titleFontSize = noteFontSize * _titleRatio;

          // Same contract as [LyricsText]: the AUTO size is fitted with the
          // unscaled painter, so the iOS system Dynamic Type scaler must not
          // be applied on top of it at render time. Manual modes keep the
          // system scaler.
          final TextScaler? textScaler =
              fixedSize == null ? TextScaler.noScaling : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(_cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  song.title,
                  style: titleStyleFor(titleFontSize),
                  textScaler: textScaler,
                ),
                const SizedBox(height: _gapTitle),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'NOTATKI REALIZATORA',
                        style: const TextStyle(
                          inherit: false,
                          color: Color(0xFFFFB74D),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                        textScaler: textScaler,
                      ),
                    ),
                    if (hasProfile)
                      IconButton(
                        tooltip: 'Edytuj notatki realizatora',
                        icon: const Icon(Icons.edit_note_outlined, size: 20),
                        color: const Color(0xFFB0B0B0),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _showNoteEditor(
                          context: context,
                          ref: ref,
                          songId: song.id,
                          profileId: profileId,
                          initialNote: note,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: _gapHeader),
                Text(
                  displayNote,
                  style: noteStyleFor(noteFontSize),
                  textScaler: textScaler,
                ),
              ],
            ),
          );
        },
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Text(
          'Błąd: $error',
          style: const TextStyle(color: Color(0xFFEDEDED)),
        ),
      ),
    );
  }
}

/// Opens the engineer-note edit sheet: a multi-line field prefilled with
/// the note for this song and profile plus Anuluj / Zapisz buttons. Saving
/// writes through `saveMusicianNoteProvider` into the `musician_notes`
/// table (keyed by songId + profileId).
Future<void> _showNoteEditor({
  required BuildContext context,
  required WidgetRef ref,
  required String songId,
  required String profileId,
  required String initialNote,
}) async {
  HapticFeedback.mediumImpact();

  // The controller lives in [_NoteEditorSheetState] (disposed with the
  // sheet's state, i.e. after the exit animation) — disposing it here in a
  // `finally` would race the animation and crash with "TextEditingController
  // was used after being disposed".
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1A1A1A),
    builder: (sheetContext) => Padding(
      // Lift the sheet above the keyboard.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: _NoteEditorSheet(
        initialNote: initialNote,
        onCancel: () => Navigator.of(sheetContext).pop(),
        onSave: (note) async {
          final trimmed = note.trim();
          if (trimmed.isEmpty && initialNote.trim().isEmpty) {
            Navigator.of(sheetContext).pop();
            return;
          }
          await ref
              .read(saveMusicianNoteProvider.notifier)
              .save(songId: songId, profileId: profileId, note: trimmed);
          // The note was saved locally: share it with the active BandSync
          // session so the other members' "Notatki zespołu" cards refresh.
          unawaitedGuarded(
            ref.read(noteUpdatePublisherProvider.notifier).publishOwnNote(
              songId,
              profileId: profileId,
            ),
          );
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
        },
      ),
    ),
  );
}

/// The sheet content: multi-line note field with Anuluj / Zapisz actions.
/// Owns its [TextEditingController] so the controller is disposed exactly
/// when the sheet leaves the tree, after the bottom-sheet exit animation.
class _NoteEditorSheet extends StatefulWidget {
  final String initialNote;
  final VoidCallback onCancel;
  final ValueChanged<String> onSave;

  const _NoteEditorSheet({
    required this.initialNote,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<_NoteEditorSheet> {
  late final TextEditingController controller =
      TextEditingController(text: widget.initialNote);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'EDYCJA NOTATKI REALIZATORA',
              style: TextStyle(
                color: Color(0xFFFFB74D),
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 6,
              minLines: 3,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Twoje notatki realizatora do tego utworu…',
              ),
              style: const TextStyle(
                color: Color(0xFFEDEDED),
                fontSize: 16,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: widget.onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEDEDED),
                      side: const BorderSide(color: Color(0xFF4E4E4E)),
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Anuluj'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => widget.onSave(controller.text),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Zapisz'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
