/// A single song detected by the PowerPoint importer.
///
/// The candidate groups every table-of-contents entry (title) that links to
/// the same first slide of the song. [lyrics] contains the slide text of the
/// whole song, with non-empty slides joined by the `---` separator.
class ImportedSongCandidate {
  /// Position (1-based) of the first slide of the song in the presentation.
  final int targetSlideIndex;

  /// All table-of-contents titles pointing at [targetSlideIndex].
  final List<String> titles;

  /// Lyrics of the song; empty slides are skipped and consecutive non-empty
  /// slides are joined with the `\n---\n` separator.
  final String lyrics;

  const ImportedSongCandidate({
    required this.targetSlideIndex,
    required this.titles,
    required this.lyrics,
  });

  @override
  String toString() =>
      'ImportedSongCandidate(targetSlideIndex: $targetSlideIndex, '
      'titles: $titles, lyricsLength: ${lyrics.length})';
}

/// Result of parsing a PowerPoint presentation.
class PresentationAnalysis {
  /// Total number of slides found in the `sldIdLst` of the presentation.
  final int slideCount;

  /// Detected song candidates sorted by [ImportedSongCandidate.targetSlideIndex].
  final List<ImportedSongCandidate> candidates;

  const PresentationAnalysis({
    required this.slideCount,
    required this.candidates,
  });
}