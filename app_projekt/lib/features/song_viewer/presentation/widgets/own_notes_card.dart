import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/note_editor_sheet.dart';

/// The shared "own notes" card used by every role's editable NOTATKI page:
/// a song title on top, a role-specific header row (label + compact edit
/// icon) and the profile's note for this song below it. The note is editable
/// via a long press on the card or the edit icon — both open the shared
/// [showNoteEditorSheet].
///
/// Font-size modes drive ONLY the note text: manual sizes use the mode's
/// fixed size; AUTO fits the note to the area left after the fixed title,
/// the header row and the gaps inside the SafeArea in 2D with a 14 px
/// legibility floor. The song title is fixed chrome ([_titleSize], bold,
/// max two lines with an ellipsis): it never scales with the mode and never
/// with the iOS system scaler, so it looks identical in every profile and
/// never eats the note's space. The measure/render contract mirrors
/// [LyricsText]: identical pinned styles (`inherit: false`, fixed
/// `letterSpacing: 0.0`) and `TextScaler.noScaling` on both the [TextPainter]
/// measurement and the rendered text in AUTO mode.
///
/// The driving font-size setting is injectable via [fontModeAsync]: by
/// default (null) the shared [songFontSizeModeProvider] applies — in the
/// close-range role views the app-bar `tT` control drives every card. The
/// vocalist notes screen passes its watched [notesFontSizeModeProvider] so
/// its note size stays independent of the projected slide size.
class OwnNotesCard extends ConsumerWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  /// Uppercase header label, e.g. "NOTATKI REALIZATORA" / "NOTATKI WOKALISTY".
  final String headerLabel;

  /// The empty-state hint rendered when the profile has no note for the song.
  final String emptyHint;

  /// Tooltip of the compact edit icon button next to the header.
  final String editTooltip;

  /// Role-specific title of the note-edit sheet ("EDYCJA NOTATKI …").
  final String sheetTitle;

  /// Role-specific hint of the note-edit sheet's text field.
  final String sheetHint;

  /// Optional fallback for a long press when there is no active profile. The
  /// sound engineer opens the song editor in that case; other roles leave it
  /// null (a long press without a profile is a no-op).
  final VoidCallback? onLongPressWithoutProfile;

  /// The font-size mode driving the note text, already watched by the parent.
  /// Null (the default) keeps the shared [songFontSizeModeProvider]; see the
  /// class docs.
  final AsyncValue<SongFontSizeMode>? fontModeAsync;

  /// Card padding (all sides) reserved around the title/note block.
  static const double _cardPadding = 24.0;

  /// Fixed size of the song title — chrome that never scales with the
  /// font-size mode (see the class docs). Bold, capped at [_titleMaxLines]
  /// lines with an ellipsis.
  static const double _titleSize = 20.0;
  static const int _titleMaxLines = 2;

  /// Pinned style of the fixed title — the same measure/render contract as
  /// the note style (`inherit: false`, fixed `letterSpacing: 0.0`).
  static const TextStyle _titleStyle = TextStyle(
    inherit: false,
    fontSize: _titleSize,
    height: 1.3,
    letterSpacing: 0.0,
    fontWeight: FontWeight.bold,
    color: Color(0xFFEDEDED),
  );

  /// Legibility floor for the AUTO note text (same as continuous lyrics).
  static const double _minAutoNoteSize = 14.0;

  /// Vertical gaps inside the card (title -> header, header -> note).
  static const double _gapTitle = 24.0;
  static const double _gapHeader = 8.0;

  /// Height reserved for the header row (label + compact edit icon button) in
  /// the AUTO fit — fixed chrome, not fitted.
  static const double _headerRowHeight = 40.0;

  const OwnNotesCard({
    super.key,
    required this.song,
    required this.activeProfile,
    required this.headerLabel,
    required this.emptyHint,
    required this.editTooltip,
    required this.sheetTitle,
    required this.sheetHint,
    this.onLongPressWithoutProfile,
    this.fontModeAsync,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileId = activeProfile?.profileId;
    final hasProfile = profileId != null;
    // The note is keyed by (songId, profileId); without an active profile
    // there is no note to show.
    final notesAsync = hasProfile
        ? ref.watch(noteForProfileProvider((song.id, profileId)))
        : const AsyncValue<String>.data('');

    // The driving setting is injectable (see [fontModeAsync]); null keeps the
    // shared song mode, so every close-range role view is unchanged. The
    // injected value is already watched by the parent, so it is used as-is
    // (falling back to medium while its provider has no value yet).
    final injectedMode = fontModeAsync;
    final mode = injectedMode == null
        ? ref.watch(songFontSizeModeProvider).when(
            data: (mode) => mode,
            loading: () => SongFontSizeMode.medium,
            error: (_, _) => SongFontSizeMode.medium,
          )
        : (injectedMode.value ?? SongFontSizeMode.medium);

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
          final displayNote = isHint ? emptyHint : note;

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

          final fixedSize = mode.fixedSize;
          final double noteFontSize;
          if (fixedSize != null) {
            // Manual mode: the mode's fixed size IS the note text size; the
            // title stays at its fixed chrome size.
            noteFontSize = fixedSize;
          } else {
            // AUTO: the largest note size (down to the legibility floor) for
            // which the FIXED title + header + note fit BOTH dimensions of
            // the card. The title never scales, so its height is measured
            // once (at the fixed size) and subtracted from the available
            // height before fitting the note text.
            final titlePainter = TextPainter(
              text: TextSpan(text: song.title, style: _titleStyle),
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              maxLines: _titleMaxLines,
            )..layout(maxWidth: boxWidth);
            final titleHeight = titlePainter.height;

            noteFontSize = LyricsText.autoFitFontSize(
              maxWidth: boxWidth,
              maxHeight: boxHeight,
              minAutoSize: _minAutoNoteSize,
              fits: (size) {
                // The painter pins `textScaler: TextScaler.noScaling` — the
                // same unscaled measure/render contract as [LyricsText] (the
                // AUTO render below is unscaled too, so the iOS system
                // Dynamic Type scaler must never multiply the fitted size).
                final notePainter = TextPainter(
                  text: TextSpan(text: displayNote, style: noteStyleFor(size)),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.noScaling,
                )..layout(maxWidth: boxWidth);

                return titleHeight +
                        _gapTitle +
                        _headerRowHeight +
                        _gapHeader +
                        notePainter.height <=
                    boxHeight;
              },
            );
          }

          // Same contract as [LyricsText]: the AUTO size is fitted with the
          // unscaled painter, so the iOS system Dynamic Type scaler must not
          // be applied on top of it at render time. Manual modes keep the
          // system scaler.
          final TextScaler? textScaler =
              fixedSize == null ? TextScaler.noScaling : null;

          return GestureDetector(
            // Long press anywhere on the card opens the note editor for the
            // active profile; without a profile it falls back to
            // [onLongPressWithoutProfile] (a no-op when that is null).
            behavior: HitTestBehavior.opaque,
            onLongPress: () {
              if (!hasProfile) {
                onLongPressWithoutProfile?.call();
                return;
              }
              _openEditor(context, ref);
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(_cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Fixed-size chrome: never scales with the note font-size
                  // mode and never with the iOS system scaler; a long title
                  // ellipsizes after two lines instead of eating the note.
                  Text(
                    song.title,
                    style: _titleStyle,
                    maxLines: _titleMaxLines,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                  ),
                  const SizedBox(height: _gapTitle),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          headerLabel,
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
                          tooltip: editTooltip,
                          icon: const Icon(Icons.edit_note_outlined, size: 20),
                          color: const Color(0xFFB0B0B0),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _openEditor(context, ref),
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
            ),
          );
        },
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Text('Błąd: $error'),
      ),
    );
  }

  /// Opens the shared note-edit sheet prefilled with this profile's note.
  void _openEditor(BuildContext context, WidgetRef ref) {
    final profileId = activeProfile?.profileId;
    if (profileId == null) return;
    final initialNote = ref
        .read(noteForProfileProvider((song.id, profileId)))
        .value ??
        '';
    showNoteEditorSheet(
      context: context,
      ref: ref,
      songId: song.id,
      profileId: profileId,
      initialNote: initialNote,
      title: sheetTitle,
      hint: sheetHint,
    );
  }
}
