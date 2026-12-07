import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/models/musician_note_model.dart';

final musicianNoteRepositoryProvider = Provider<MusicianNoteRepository>(
  (ref) => MusicianNoteRepositoryImpl(database: ref.watch(appDatabaseProvider)),
);

abstract class MusicianNoteRepository {
  /// Returns the note for a `(songId, profileId)` pair (`''` when none).
  Future<String> getNoteForProfile(String songId, String profileId);

  /// Upserts the note for a `(songId, profileId)` pair; an empty note removes it.
  Future<void> saveNote(String songId, String profileId, String note);

  /// All band members' notes for a song, joined with their profile names.
  Future<List<MusicianNoteModel>> getNotesForSong(String songId);
}

class MusicianNoteRepositoryImpl implements MusicianNoteRepository {
  final AppDatabase database;

  MusicianNoteRepositoryImpl({required this.database});

  @override
  Future<String> getNoteForProfile(String songId, String profileId) async {
    final note =
        await (database.select(database.musicianNotes)..where(
              (n) => n.songId.equals(songId) & n.profileId.equals(profileId),
            ))
            .getSingleOrNull();
    return note?.note ?? '';
  }

  @override
  Future<void> saveNote(String songId, String profileId, String note) async {
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      await (database.delete(database.musicianNotes)..where(
            (n) => n.songId.equals(songId) & n.profileId.equals(profileId),
          ))
          .go();
      return;
    }

    await database.musicianNotes.insertOnConflictUpdate(
      MusicianNotesCompanion(
        songId: Value(songId),
        profileId: Value(profileId),
        note: Value(trimmed),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<List<MusicianNoteModel>> getNotesForSong(String songId) async {
    final notes = await (database.select(
      database.musicianNotes,
    )..where((n) => n.songId.equals(songId))).get();
    if (notes.isEmpty) return const [];

    final profileIds = notes.map((n) => n.profileId).toSet().toList();
    final profiles = await (database.select(
      database.musicianProfiles,
    )..where((p) => p.profileId.isIn(profileIds))).get();
    final profilesById = {
      for (final profile in profiles) profile.profileId: profile,
    };

    return [
      for (final note in notes)
        MusicianNoteModel(
          songId: note.songId,
          profileId: note.profileId,
          note: note.note,
          updatedAt: note.updatedAt,
          profileName: profilesById[note.profileId]?.name,
          profileRole: profilesById[note.profileId]?.role,
        ),
    ];
  }
}
