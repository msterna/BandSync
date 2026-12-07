import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/repositories/song_repository.dart';

void main() {
  late AppDatabase database;
  late SongRepositoryImpl repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = SongRepositoryImpl(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<SongModel> addSong(
    String title, {
    List<String> tags = const [],
    List<String> altTitles = const [],
    String? lyrics,
  }) async {
    final song = SongModel.create(
      title: title,
      lyrics: lyrics ?? 'lyrics of $title',
      bpm: 80,
    );
    await repository.insertSong(
      song,
      altTitles
          .map((alt) => AltTitleModel(songId: song.id, altTitle: alt))
          .toList(),
      const [],
      tags.map((tag) => SongTagModel(songId: song.id, tag: tag)).toList(),
    );
    return song;
  }

  test('tag search (case-insensitive) returns songs tagged with the query', () async {
    await addSong('Wielce wielki dzień', tags: ['Zborowe']);
    await addSong('Inny', tags: ['O krzyżu']);

    final lower = await repository.searchSongs('zborowe');
    expect(lower.titleMatches.map((s) => s.title), ['Wielce wielki dzień']);
    expect(lower.tagMatchesBySongId.values, contains('Zborowe'));

    final fragment = await repository.searchSongs('ZBOR');
    expect(fragment.titleMatches, isNotEmpty);
    expect(fragment.tagMatchesBySongId.values, everyElement('Zborowe'));
  });

  test('alternative title search is case-insensitive and flagged for the subtitle', () async {
    await addSong('Boże naród', altTitles: ['Wigilia']);
    await addSong('Inna kolęda', altTitles: ['Przy żłóbku']);

    final result = await repository.searchSongs('WIGILIA');
    expect(result.titleMatches.map((s) => s.title), ['Boże naród']);

    final songId = result.titleMatches.single.id;
    expect(result.altTitleMatchIds, contains(songId));
    expect(result.tagMatchesBySongId, isEmpty);
  });

  test('main title match takes precedence over alternative title subtitle', () async {
    await addSong('Wigilia', altTitles: ['Wigilia pasterska']);

    final result = await repository.searchSongs('wigilia');
    expect(result.titleMatches.map((s) => s.title), ['Wigilia']);
    // Main title matched, so no "→ Tytuł główny" hint is needed.
    expect(result.altTitleMatchIds, isEmpty);
  });

  test('title and lyrics matches still work', () async {
    await addSong('Amazing Grace');

    final title = await repository.searchSongs('grace');
    expect(title.titleMatches.map((s) => s.title), ['Amazing Grace']);

    final lyrics = await repository.searchSongs('lyrics of');
    expect(lyrics.lyricsMatches.map((s) => s.title), ['Amazing Grace']);
  });

  test('lyrics-only match is excluded from title matches', () async {
    await addSong('Pieśń', lyrics: 'Śpiewaj Panu nową piosenkę');

    final result = await repository.searchSongs('nową piosenkę');
    expect(result.titleMatches, isEmpty);
    expect(result.lyricsMatches.map((s) => s.title), ['Pieśń']);
  });

  test('Polish diacritics are matched case-insensitively in all fields', () async {
    await addSong(
      'Nadziejo pełna czułości',
      tags: ['Górale'],
      altTitles: ['Łagoduszny'],
      lyrics: 'Świeć nam, Życzliwa Panie',
    );

    // Title.
    final byTitle = await repository.searchSongs('NADZIEJO');
    expect(byTitle.titleMatches.map((s) => s.title), ['Nadziejo pełna czułości']);

    // Tag.
    final byTag = await repository.searchSongs('górale');
    expect(byTag.titleMatches.map((s) => s.title), ['Nadziejo pełna czułości']);
    expect(byTag.tagMatchesBySongId.values, contains('Górale'));

    // Alternative title.
    final byAltTitle = await repository.searchSongs('ŁAGODUSZNY');
    expect(byAltTitle.titleMatches.map((s) => s.title), ['Nadziejo pełna czułości']);

    // Lyrics.
    final byLyrics = await repository.searchSongs('życzliwa');
    expect(byLyrics.titleMatches, isEmpty);
    expect(byLyrics.lyricsMatches.map((s) => s.title), ['Nadziejo pełna czułości']);
  });
}