import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_note_provider.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

/// Emits an increasing revision number every time any song-related table
/// changes, based on Drift's table-update stream (the same mechanism used
/// by `watch()` queries). Song providers below watch this stream and
/// re-fetch, so the songbook, table-of-contents entries, tags and other
/// views refresh reactively after imports, edits or deletions — no app
/// restart needed.
final songDatabaseRevisionProvider = StreamProvider<int>((ref) async* {
  final database = ref.watch(appDatabaseProvider);
  final watchedTableNames = <String>{
    database.songs.actualTableName,
    database.altTitles.actualTableName,
    database.chordSets.actualTableName,
    database.songTags.actualTableName,
    database.musicianNotes.actualTableName,
  };

  var revision = 0;
  yield revision;

  final tableUpdates = database.tableUpdates().where(
    (update) => update.any((u) => watchedTableNames.contains(u.table)),
  );

  await for (final _ in tableUpdates) {
    revision++;
    yield revision;
  }
});

/// Invalidates every songbook-related provider so views refresh immediately
/// after a mutation performed outside the songbook (presentation import,
/// "delete all songs" in settings). Call it after any bulk database change.
void invalidateSongbookProviders(WidgetRef ref) {
  // Family providers created by `watch()` (note previews in the musician
  // notes view) must be disposed explicitly, otherwise they keep serving
  // stale rows until the app restarts.
  ref.invalidate(noteForProfileProvider);
  ref.invalidate(notesForSongProvider);
  ref.invalidate(allSongsProvider);
  ref.invalidate(songsByTagProvider);
  ref.invalidate(searchedSongsProvider);
  ref.invalidate(songByIdProvider);
  ref.invalidate(altTitlesBySongIdProvider);
  ref.invalidate(chordSetsBySongIdProvider);
  ref.invalidate(tagsBySongIdProvider);
  ref.invalidate(allTagsProvider);
  ref.invalidate(recentlyOpenedSongsProvider);
}

// Provider for the song repository
final songRepositoryProvider = Provider<SongRepository>((ref) {
  final database = ref.watch(appDatabaseProvider);
  return SongRepositoryImpl(database);
});

// Provider for all songs
final allSongsProvider = FutureProvider<List<SongModel>>((ref) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getAllSongs();
});

// Provider for songs by tag
final songsByTagProvider = FutureProvider.family<List<SongModel>, String>((ref, tag) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getSongsByTag(tag);
});

// Notifier for the current search query, bound to the songbook search field.
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;

  void clear() => state = '';
}

final searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

// Provider for searching songs (two tiers: titles/alt titles first, then lyrics).
final searchedSongsProvider = FutureProvider.family<SearchResults, String>((ref, query) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.searchSongs(query);
});

// Provider for a specific song by ID
final songByIdProvider = FutureProvider.family<SongModel?, String>((ref, id) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getSongById(id);
});

// Provider for alternative titles of a song
final altTitlesBySongIdProvider = FutureProvider.family<List<AltTitleModel>, String>((ref, songId) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getAltTitlesBySongId(songId);
});

// Provider for chord sets of a song
final chordSetsBySongIdProvider = FutureProvider.family<List<ChordSetModel>, String>((ref, songId) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getChordSetsBySongId(songId);
});

// Provider for tags of a song
final tagsBySongIdProvider = FutureProvider.family<List<SongTagModel>, String>((ref, songId) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getTagsBySongId(songId);
});

// Provider for all tags
final allTagsProvider = FutureProvider<List<String>>((ref) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getAllTags();
});

// Provider for recently opened songs
final recentlyOpenedSongsProvider = FutureProvider<List<SongModel>>((ref) {
  ref.watch(songDatabaseRevisionProvider);
  final repository = ref.watch(songRepositoryProvider);
  return repository.getRecentlyOpenedSongs(10);
});

// Provider for seeding database with sample songs
final seedDatabaseProvider = FutureProvider<void>((ref) {
  final repository = ref.watch(songRepositoryProvider);
  return repository.seedDatabaseWithSampleSongs();
});