import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/stage_edit_gate.dart';

/// Sound engineer layout ("Realizator" role): a single screen — a large,
/// clear song title on top and, directly below it, the engineer's notes for
/// this song and profile, editable via a long press or the discreet edit
/// button. This role has no notes side card and no bottom tab bar.
class SoundEngineerView extends ConsumerWidget {
  final SongModel song;
  final MusicianProfileEntity? activeProfile;

  const SoundEngineerView({
    super.key,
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

    return GestureDetector(
      // Long press anywhere on the screen edits the engineer's note
      // (or falls back to the song editor without an active profile).
      behavior: HitTestBehavior.opaque,
      onLongPress: () {
        if (hasProfile) {
          _showNoteEditor(
            context: context,
            ref: ref,
            songId: song.id,
            profileId: profileId,
            initialNote: notesAsync.value ?? '',
          );
        } else {
          HapticFeedback.mediumImpact();
          openSongEditorOrShowLocked(context, ref, song.id);
        }
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                song.title,
                style: const TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 24.0),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'NOTATKI REALIZATORA',
                      style: TextStyle(
                        color: Color(0xFFFFB74D),
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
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
                        initialNote: notesAsync.value ?? '',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8.0),
              Expanded(
                child: notesAsync.when(
                  data: (note) => _renderNote(note),
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Center(
                    child: Text(
                      'Błąd: $error',
                      style: const TextStyle(color: Color(0xFFEDEDED)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The note body: a discreet hint when empty, an anchored scrollable
  /// text otherwise.
  Widget _renderNote(String note) {
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      return const Align(
        alignment: Alignment.topLeft,
        child: Text(
          'Brak notatek. Przytrzymaj palcem lub dotknij ikony edycji, '
          'aby dodać notatki realizatora.',
          style: TextStyle(
            color: Color(0xFFB0B0B0),
            fontSize: 16,
            height: 1.4,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topLeft,
        child: Text(
          note,
          style: const TextStyle(
            color: Color(0xFFEDEDED),
            fontSize: 16,
            height: 1.4,
          ),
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
