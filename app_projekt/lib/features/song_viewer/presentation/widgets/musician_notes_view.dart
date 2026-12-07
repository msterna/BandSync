import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';

/// Card 3 of the instrumentalist / drummer layout — a stage-friendly,
/// read-only view of the notes: the active profile's note as plain text and
/// the other band members' notes below it. A long press on the active
/// profile's note opens the edit sheet (saved via `saveMusicianNoteProvider`).
class MusicianNotesView extends ConsumerWidget {
  final String songId;
  final MusicianProfileEntity? activeProfile;

  const MusicianNotesView({
    super.key,
    required this.songId,
    required this.activeProfile,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(notesForSongProvider(songId));
    final activeProfileId = activeProfile?.profileId;

    return notesAsync.when(
      data: (notes) {
        // A null active profile matches no note (profileId is never null).
        final ownNotes = notes
            .where((n) => n.profileId == activeProfileId)
            .toList();
        final otherNotes = notes
            .where((n) => n.profileId != activeProfileId)
            .toList();

        final ownText = ownNotes.isEmpty ? '' : ownNotes.first.note;
        final hasActiveProfile = activeProfileId != null;
        final hasOtherNotes = otherNotes.any((n) => n.note.isNotEmpty);

        if (!hasActiveProfile && !hasOtherNotes) {
          return const _EmptyNotesPlaceholder();
        }

        return GestureDetector(
          // Long press anywhere on this card opens the note editor for the
          // active profile (disabled when no profile is active).
          onLongPress: hasActiveProfile
              ? () => _showNoteEditor(
                  context: context,
                  ref: ref,
                  songId: songId,
                  profileId: activeProfileId,
                  initialNote: ownText,
                )
              : null,
          // Centered vertically with 16 px horizontal margins; the list only
          // takes as much height as its content needs.
          child: Center(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              children: [
                if (activeProfile != null) ...[
                  _SectionHeader(
                    title: 'Notatki — ${activeProfile!.name}',
                    color: const Color(0xFFFFB74D),
                  ),
                  _OwnNoteText(note: ownText, canEdit: hasActiveProfile),
                ],
                if (otherNotes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const _SectionHeader(
                    title: 'Notatki innych muzyków',
                    color: Color(0xFFEDEDED),
                  ),
                  for (final note in otherNotes)
                    if (note.note.isNotEmpty)
                      _NoteCard(
                        title: note.profileName ?? 'Muzyk',
                        note: note.note,
                      ),
                ],
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text('Błąd: $error')),
    );
  }
}

/// Opens the note edit sheet: a multi-line field prefilled with the active
/// profile's note plus Cancel / Save buttons. Saving writes through
/// `saveMusicianNoteProvider` into the `musician_notes` table.
Future<void> _showNoteEditor({
  required BuildContext context,
  required WidgetRef ref,
  required String songId,
  required String profileId,
  required String initialNote,
}) async {
  HapticFeedback.mediumImpact();

  final controller = TextEditingController(text: initialNote);
  try {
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
          controller: controller,
          onCancel: () => Navigator.of(sheetContext).pop(),
          onSave: () async {
            final note = controller.text.trim();
            if (note.isEmpty && initialNote.trim().isEmpty) {
              Navigator.of(sheetContext).pop();
              return;
            }
            await ref
                .read(saveMusicianNoteProvider.notifier)
                .save(songId: songId, profileId: profileId, note: note);
            if (sheetContext.mounted) Navigator.of(sheetContext).pop();
          },
        ),
      ),
    );
  } finally {
    controller.dispose();
  }
}

/// The sheet content: multi-line note field with Anuluj / Zapisz actions.
class _NoteEditorSheet extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  const _NoteEditorSheet({
    required this.controller,
    required this.onCancel,
    required this.onSave,
  });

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
              'EDYCJA NOTATKI',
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
                hintText: 'Twoja notatka do tego utworu…',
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
                    onPressed: onCancel,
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
                    onPressed: onSave,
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

/// Read-only rendering of the active profile's note; shows a discreet hint
/// when the note is empty.
class _OwnNoteText extends StatelessWidget {
  final String note;
  final bool canEdit;

  const _OwnNoteText({required this.note, required this.canEdit});

  @override
  Widget build(BuildContext context) {
    if (note.isEmpty) {
      return Text(
        canEdit
            ? 'Brak notatek. Przytrzymaj palcem, aby dodać lub edytować.'
            : 'Brak notatek muzyków dla tego utworu.',
        style: const TextStyle(
          color: Color(0xFFB0B0B0),
          fontSize: 15,
          height: 1.4,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    return Text(
      note,
      style: const TextStyle(
        color: Color(0xFFEDEDED),
        fontSize: 16,
        height: 1.4,
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionHeader({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final String? title;
  final String note;

  const _NoteCard({required this.title, required this.note});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2C2C2C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                color: Color(0xFFFFB74D),
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            note,
            style: const TextStyle(
              color: Color(0xFFEDEDED),
              fontSize: 16,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyNotesPlaceholder extends StatelessWidget {
  const _EmptyNotesPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Brak notatek muzyków dla tego utworu.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 16),
        ),
      ),
    );
  }
}
