import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/providers/team_notes_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';

/// The rightmost card of every role layout — a stage-friendly, read-only
/// list of the other band members' notes for this song, aggregated by the
/// session master and shared over the BandSync protocol (`team_notes`).
///
/// The active profile's own note is filtered out: it belongs to the editable
/// `NOTATKI` card and must not be duplicated here. Edge states:
/// - offline / no active session — a hint that team notes are visible only
///   while connected to a Master/Slave session;
/// - active session, nobody else contributed — an explicit empty state.
///
/// The note text size is injectable via [fontModeAsync]: by default (null) it
/// stays fixed at [_baseNoteFontSize]; the vocalist notes screen passes its
/// watched [notesFontSizeModeProvider] so team notes follow the same setting
/// as the vocalist's own notes. In AUTO mode the list keeps its base size —
/// it is a scrollable multi-card list, not a single fitted block. The author
/// line and the edge-state hints are chrome and never scale.
class TeamNotesView extends ConsumerWidget {
  final String songId;
  final MusicianProfileEntity? activeProfile;

  /// The font-size mode driving the note text, already watched by the parent.
  /// Null (the default) keeps the fixed base size; see the class docs.
  final AsyncValue<SongFontSizeMode>? fontModeAsync;

  /// Fixed size of the note text when no [fontModeAsync] is given (and
  /// the base size in AUTO mode).
  static const double _baseNoteFontSize = 16.0;

  const TeamNotesView({
    super.key,
    required this.songId,
    required this.activeProfile,
    this.fontModeAsync,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(teamNotesForSongProvider(songId));
    final masterRunning =
        ref.watch(masterServerProvider).value?.isRunning ?? false;
    final clientConnected =
        ref.watch(clientConnectionProvider).value?.state ==
        ClientConnectionState.connected;
    final inSession = masterRunning || clientConnected;

    if (!inSession) {
      return const _OfflinePlaceholder();
    }

    final ownProfileId = activeProfile?.profileId;
    final otherNotes = notes
        .where(
          (note) =>
              note.profileId != ownProfileId && note.note.trim().isNotEmpty,
        )
        .toList();

    if (otherNotes.isEmpty) {
      return const _EmptyPlaceholder();
    }

    // The note text follows the injectable font-size setting (already watched
    // by the parent); null keeps the fixed base size. AUTO maps to the base
    // size too (see class docs).
    final mode = fontModeAsync?.value;
    final noteFontSize = mode?.fixedSize ?? _baseNoteFontSize;

    return Center(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          for (final note in otherNotes)
            _TeamNoteCard(
              name: note.name,
              role: note.role,
              note: note.note,
              noteFontSize: noteFontSize,
            ),
        ],
      ),
    );
  }
}

/// One band member's note: the author (profile name + role) on top, the
/// note text below — same card language as `MusicianNotesView`. The author
/// line is chrome (fixed 14 px); only the note text follows [noteFontSize].
class _TeamNoteCard extends StatelessWidget {
  final String name;
  final String role;
  final String note;

  /// Font size of the note text (see [TeamNotesView.fontModeAsync]).
  final double noteFontSize;

  const _TeamNoteCard({
    required this.name,
    required this.role,
    required this.note,
    required this.noteFontSize,
  });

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
          Text(
            role.isEmpty ? name : '$name ($role)',
            style: const TextStyle(
              color: Color(0xFFFFB74D),
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            note,
            style: TextStyle(
              color: const Color(0xFFEDEDED),
              fontSize: noteFontSize,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Offline state: team notes exist only inside an active Master/Slave session.
class _OfflinePlaceholder extends StatelessWidget {
  const _OfflinePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Notatki zespołu są widoczne podczas połączenia w sesji '
          'Master/Slave.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 16, height: 1.4),
        ),
      ),
    );
  }
}

/// Active session, but no other member has a note for this song yet.
class _EmptyPlaceholder extends StatelessWidget {
  const _EmptyPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Brak notatek od pozostałych członków zespołu dla tego utworu.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 16, height: 1.4),
        ),
      ),
    );
  }
}
