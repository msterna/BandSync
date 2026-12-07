import 'package:uuid/uuid.dart';

import 'package:app_projekt/core/database/app_database.dart';

/// A song ready to be stored in the database: one main title plus optional
/// alternative titles.
class ImportSongEntry {
  final String title;
  final List<String> altTitles;
  final String lyrics;

  const ImportSongEntry({
    required this.title,
    required this.altTitles,
    required this.lyrics,
  });
}

/// Persists imported songs into Drift inside a single transaction.
class PresentationImportRepository {
  final AppDatabase database;

  const PresentationImportRepository(this.database);

  /// Inserts [entries] as songs (with fresh UUIDs) and their alternative
  /// titles, atomically. Returns the number of imported songs.
  Future<int> importSongs(List<ImportSongEntry> entries) {
    return database.transaction(() async {
      final now = DateTime.now();
      for (final entry in entries) {
        final songId = const Uuid().v4();
        await database.into(database.songs).insert(
              SongsCompanion.insert(
                id: songId,
                title: entry.title,
                lyrics: entry.lyrics,
                createdAt: now,
                updatedAt: now,
              ),
            );
        for (final altTitle in entry.altTitles) {
          await database.into(database.altTitles).insert(
                AltTitlesCompanion.insert(
                  songId: songId,
                  altTitle: altTitle,
                ),
              );
        }
      }
      return entries.length;
    });
  }
}