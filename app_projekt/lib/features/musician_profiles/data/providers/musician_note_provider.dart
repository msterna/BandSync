import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/musician_profiles/data/models/musician_note_model.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_note_repository.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

/// The note for a `(songId, profileId)` pair — an empty string when none.
final noteForProfileProvider =
    FutureProvider.family<String, (String songId, String profileId)>((
      ref,
      key,
    ) {
      final repository = ref.watch(musicianNoteRepositoryProvider);
      return repository.getNoteForProfile(key.$1, key.$2);
    });

/// All band members' notes for a song (for the "other profiles" preview).
/// Refreshes automatically whenever the `musician_notes` table changes.
final notesForSongProvider =
    FutureProvider.family<List<MusicianNoteModel>, String>((ref, songId) {
      ref.watch(songDatabaseRevisionProvider);
      final repository = ref.watch(musicianNoteRepositoryProvider);
      return repository.getNotesForSong(songId);
    });

/// Persists the note of a `(songId, profileId)` pair. After a successful
/// save [notesForSongProvider] invalidates itself reactively, because the
/// Drift table-update stream behind `songDatabaseRevisionProvider` emits.
class SaveMusicianNoteNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> save({
    required String songId,
    required String profileId,
    required String note,
  }) async {
    final repository = ref.read(musicianNoteRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => repository.saveNote(songId, profileId, note),
    );
  }
}

final saveMusicianNoteProvider =
    NotifierProvider<SaveMusicianNoteNotifier, AsyncValue<void>>(
      SaveMusicianNoteNotifier.new,
    );
