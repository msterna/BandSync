import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

/// Opens the shared note-edit bottom sheet used by every role's "Notatki"
/// card: a multi-line field prefilled with the profile's note plus Anuluj /
/// Zapisz buttons. Saving writes through `saveMusicianNoteProvider` into the
/// `musician_notes` table (keyed by songId + profileId) and then shares the
/// note with the active BandSync session so the other members' "Notatki
/// zespołu" cards refresh.
///
/// [title] and [hint] are role-specific ("EDYCJA NOTATKI REALIZATORA",
/// "EDYCJA NOTATKI WOKALISTY", …) so each role keeps its own wording while
/// the sheet behavior stays identical everywhere.
Future<void> showNoteEditorSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String songId,
  required String profileId,
  required String initialNote,
  required String title,
  required String hint,
}) async {
  HapticFeedback.mediumImpact();

  // The controller lives in [NoteEditorSheetState] (disposed with the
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
      child: NoteEditorSheet(
        title: title,
        hint: hint,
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

/// The sheet content: a role-specific header, a multi-line note field and the
/// Anuluj / Zapisz actions. Owns its [TextEditingController] so the controller
/// is disposed exactly when the sheet leaves the tree, after the bottom-sheet
/// exit animation.
class NoteEditorSheet extends StatefulWidget {
  final String title;
  final String hint;
  final String initialNote;
  final VoidCallback onCancel;
  final ValueChanged<String> onSave;

  const NoteEditorSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.initialNote,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<NoteEditorSheet> createState() => NoteEditorSheetState();
}

class NoteEditorSheetState extends State<NoteEditorSheet> {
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
            Text(
              widget.title,
              style: const TextStyle(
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
              decoration: InputDecoration(hintText: widget.hint),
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
