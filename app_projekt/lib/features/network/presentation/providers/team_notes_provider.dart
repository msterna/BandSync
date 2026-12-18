import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/network/domain/entities/team_note_entry.dart';

/// Session state of the aggregated "Notatki zespołu" (team notes), shared by
/// both sides of a BandSync session:
///
/// - the client receives `team_notes` broadcasts from the master and feeds
///   them in through [TeamNotesNotifier.setForSong];
/// - the device hosting the master gets its own aggregation through the
///   `MasterServerService.onTeamNotesChanged` callback, wired to the same
///   notifier.
///
/// The map is keyed by `songId`; entries are read-only for the UI — a device
/// edits only its own note on the `NOTATKI` card. The state is cleared when
/// the session ends (disconnect / server stop), so a stale aggregation never
/// leaks into the next session.
class TeamNotesNotifier extends Notifier<Map<String, List<TeamNoteEntry>>> {
  @override
  Map<String, List<TeamNoteEntry>> build() => const {};

  /// Replaces the aggregated notes of [songId] (an empty list removes the
  /// song from the map).
  void setForSong(String songId, List<TeamNoteEntry> notes) {
    final next = Map<String, List<TeamNoteEntry>>.from(state);
    if (notes.isEmpty) {
      next.remove(songId);
    } else {
      next[songId] = notes;
    }
    state = next;
  }

  /// Drops every song's aggregation (session ended).
  void clearAll() {
    if (state.isNotEmpty) state = const {};
  }
}

final teamNotesProvider = NotifierProvider<TeamNotesNotifier, Map<String, List<TeamNoteEntry>>>(
  TeamNotesNotifier.new,
);

/// The aggregated team notes of one song (empty when nobody contributed or
/// the session is not active).
final teamNotesForSongProvider = Provider.family<List<TeamNoteEntry>, String>(
  (ref, songId) => ref.watch(teamNotesProvider)[songId] ?? const [],
);
