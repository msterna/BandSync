// Unit tests for cascading song deletion (`deleteSongsByIds`) and the
// SharedPreferences-backed "recently opened" list: deleting songs must remove
// every dependent row (alt titles, chord sets, tags, musician notes) and
// prune the deleted ids from the recently-opened list.
// drift re-exports `isNull`/`isNotNull`, which would clash with matcher's.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late SongRepositoryImpl repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = AppDatabase(NativeDatabase.memory());
    repository = SongRepositoryImpl(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<SongModel> addSong(String title) async {
    final song = SongModel.create(
      title: title,
      lyrics: 'lyrics of $title',
      bpm: 80,
    );
    await repository.insertSong(
      song,
      [AltTitleModel(songId: song.id, altTitle: '$title (alt)')],
      [
        ChordSetModel(
          songId: song.id,
          key: 'C',
          capo: 0,
          chords: 'C G Am F',
          isDefault: true,
        ),
      ],
      [SongTagModel(songId: song.id, tag: 'test')],
    );
    return song;
  }

  Future<void> addProfileAndNote(String songId) async {
    // The same profile is reused for every song; insertOrReplace keeps the
    // repeated profile inserts idempotent.
    await database
        .into(database.musicianProfiles)
        .insert(
          MusicianProfilesCompanion(
            profileId: const Value('profile-1'),
            role: const Value('Wokal'),
            name: const Value('Test'),
            createdAt: Value(DateTime(2026, 1, 1)),
          ),
          mode: InsertMode.insertOrReplace,
        );
    await database
        .into(database.musicianNotes)
        .insert(
          MusicianNotesCompanion(
            songId: Value(songId),
            profileId: const Value('profile-1'),
            note: const Value('note'),
            updatedAt: Value(DateTime(2026, 1, 1)),
          ),
        );
  }

  Future<int> countRows<T>(
    Future<List<T>> Function() query,
    bool Function(T row) matches,
  ) async {
    final rows = await query();
    return rows.where(matches).length;
  }

  group('deleteSongsByIds', () {
    test('cascades to alt titles, chord sets, tags, notes and the song',
        () async {
      final song = await addSong('Alpha');
      await addProfileAndNote(song.id);

      await repository.deleteSongsByIds([song.id]);

      expect(await repository.getSongById(song.id), isNull);
      expect(await countRows(() => database.select(database.altTitles).get(),
          (r) => r.songId == song.id), 0);
      expect(await countRows(() => database.select(database.chordSets).get(),
          (r) => r.songId == song.id), 0);
      expect(await countRows(() => database.select(database.songTags).get(),
          (r) => r.songId == song.id), 0);
      expect(await countRows(() => database.select(database.musicianNotes).get(),
          (r) => r.songId == song.id), 0);
    });

    test('deletes several songs in one call and keeps the rest intact',
        () async {
      final a = await addSong('Alpha');
      final b = await addSong('Beta');
      final c = await addSong('Gamma');
      await addProfileAndNote(a.id);
      await addProfileAndNote(b.id);
      await addProfileAndNote(c.id);

      await repository.deleteSongsByIds([a.id, b.id]);

      final remaining = await repository.getAllSongs();
      expect(remaining.map((s) => s.id), [c.id]);
      // The kept song's dependent rows survive.
      expect(await countRows(() => database.select(database.altTitles).get(),
          (r) => r.songId == c.id), 1);
      expect(await countRows(() => database.select(database.musicianNotes).get(),
          (r) => r.songId == c.id), 1);
      expect(await countRows(() => database.select(database.musicianNotes).get(),
          (r) => r.songId == a.id || r.songId == b.id), 0);
    });

    test('is a no-op for an empty id list', () async {
      final song = await addSong('Alpha');
      await repository.deleteSongsByIds(const []);
      expect(await repository.getSongById(song.id), isNotNull);
    });
  });

  group('recently opened list', () {
    test('markSongAsOpened stores ids most-recent-first', () async {
      final a = await addSong('Alpha');
      final b = await addSong('Beta');
      final c = await addSong('Gamma');

      await repository.markSongAsOpened(a.id);
      await repository.markSongAsOpened(b.id);
      await repository.markSongAsOpened(c.id);

      final recent = await repository.getRecentlyOpenedSongs(10);
      expect(recent.map((s) => s.id), [c.id, b.id, a.id]);
    });

    test('deleteSongsByIds prunes the deleted ids from the stored list',
        () async {
      final a = await addSong('Alpha');
      final b = await addSong('Beta');
      await repository.markSongAsOpened(a.id);
      await repository.markSongAsOpened(b.id);

      await repository.deleteSongsByIds([b.id]);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(recentlyOpenedSongIdsKey), [a.id]);
      final recent = await repository.getRecentlyOpenedSongs(10);
      expect(recent.map((s) => s.id), [a.id]);
    });

    test('deleting a song that was never opened leaves the list untouched',
        () async {
      final a = await addSong('Alpha');
      final b = await addSong('Beta');
      await repository.markSongAsOpened(a.id);

      await repository.deleteSongsByIds([b.id]);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(recentlyOpenedSongIdsKey), [a.id]);
    });
  });
}