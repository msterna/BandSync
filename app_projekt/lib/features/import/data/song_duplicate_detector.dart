import 'package:app_projekt/core/database/app_database.dart';

/// Why an import candidate looks like a duplicate of a song already in the
/// database. Detection priority: title match, identical full text, matching
/// first two lines.
enum DuplicateKind {
  /// Same normalized title (main or alternative title of a stored song).
  sameTitle,

  /// Byte-identical normalized lyrics of the whole song.
  identicalText,

  /// The first two non-empty lyrics lines match.
  firstLines,
}

/// A stored song reduced to what the duplicate detection needs: its title,
/// alternative titles and lyrics.
class StoredSongSnapshot {
  final String title;
  final List<String> altTitles;
  final String lyrics;

  const StoredSongSnapshot({
    required this.title,
    required this.altTitles,
    required this.lyrics,
  });
}

/// Result of comparing a candidate against the stored songs.
class DuplicateMatch {
  /// The strongest duplicate signal found.
  final DuplicateKind kind;

  /// Title of the stored song the candidate matches.
  final String matchedTitle;

  const DuplicateMatch({required this.kind, required this.matchedTitle});

  /// Polish badge text shown next to the candidate in the import wizard,
  /// e.g. `Duplikat: identyczny tekst w bazie (Chóru)`.
  String get badge => switch (kind) {
        DuplicateKind.sameTitle => 'Duplikat: ten sam tytuł ($matchedTitle)',
        DuplicateKind.identicalText =>
          'Duplikat: identyczny tekst w bazie ($matchedTitle)',
        DuplicateKind.firstLines =>
          'Duplikat: zgodne 2 pierwsze linijki ($matchedTitle)',
      };
}

/// Finds duplicates of import candidates among the songs already stored in
/// the database (title match first, then lyrics content match).
class SongDuplicateDetector {
  final List<StoredSongSnapshot> storedSongs;

  SongDuplicateDetector(this.storedSongs);

  /// Returns the strongest duplicate of [titles] / [lyrics], or `null` when
  /// the candidate looks new. [titles] are the candidate's main and
  /// alternative titles; the matched title reported back is the title of the
  /// stored song from the database.
  DuplicateMatch? findDuplicate({
    required List<String> titles,
    required String lyrics,
  }) {
    final candidateFullText = _normalizeText(lyrics);
    final candidateFirstLines = firstNonEmptyLines(lyrics);

    DuplicateMatch? firstLinesMatch;

    for (final song in storedSongs) {
      final songTitle = _normalizeTitle(song.title);
      final matchesTitle = titles.any((title) {
        final normalized = _normalizeTitle(title);
        return normalized.isNotEmpty && normalized == songTitle;
      });
      if (matchesTitle) {
        return DuplicateMatch(
          kind: DuplicateKind.sameTitle,
          matchedTitle: song.title,
        );
      }

      final storedFullText = _normalizeText(song.lyrics);
      if (candidateFullText.isNotEmpty &&
          candidateFullText == storedFullText) {
        return DuplicateMatch(
          kind: DuplicateKind.identicalText,
          matchedTitle: song.title,
        );
      }

      if (firstLinesMatch == null && candidateFirstLines.isNotEmpty) {
        final storedFirstLines = firstNonEmptyLines(song.lyrics);
        if (storedFirstLines.length == candidateFirstLines.length &&
            _linesEqual(candidateFirstLines, storedFirstLines)) {
          firstLinesMatch = DuplicateMatch(
            kind: DuplicateKind.firstLines,
            matchedTitle: song.title,
          );
        }
      }
    }

    return firstLinesMatch;
  }

  /// First two non-empty lines of [lyrics], normalized for comparison.
  static List<String> firstNonEmptyLines(String lyrics) {
    return lyrics
        .split(RegExp(r'\r?\n'))
        .map(_normalizeText)
        .where((line) => line.isNotEmpty)
        .take(2)
        .toList();
  }

  static bool _linesEqual(List<String> a, List<String> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Lowercase, trimmed, collapsed whitespace; used for title comparison.
  static String _normalizeTitle(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Title normalization plus every punctuation character removed and
  /// collapsed whitespace, used for lyrics content comparison.
  static String _normalizeText(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

/// Builds the stored-song snapshots (songs + their alternative titles) used
/// by [SongDuplicateDetector].
Future<List<StoredSongSnapshot>> loadStoredSongSnapshots(
  AppDatabase database,
) async {
  final songs = await database.select(database.songs).get();
  final altTitles = await database.select(database.altTitles).get();
  final altTitlesBySongId = <String, List<String>>{};
  for (final alt in altTitles) {
    altTitlesBySongId.putIfAbsent(alt.songId, () => []).add(alt.altTitle);
  }
  return [
    for (final song in songs)
      StoredSongSnapshot(
        title: song.title,
        altTitles: altTitlesBySongId[song.id] ?? const [],
        lyrics: song.lyrics,
      ),
  ];
}