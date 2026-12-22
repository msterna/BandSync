import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';

/// One aligned row of a two-column lyrics diff.
class LyricsDiffLine {
  const LyricsDiffLine({required this.local, required this.remote, required this.same});

  final String local;
  final String remote;

  /// `true` when both versions show the same text on this row.
  final bool same;
}

/// Splits [lyrics] into non-empty trimmed lines.
List<String> splitLyricsLines(String lyrics) => lyrics
    .split('\n')
    .map((line) => line.trimRight())
    .where((line) => line.trim().isNotEmpty)
    .toList();

/// Computes an LCS-based line diff between two lyrics texts. Rows present
/// only on one side are rendered on that side and blank on the other.
List<LyricsDiffLine> computeLyricsDiff(List<String> local, List<String> remote) {
  final n = local.length;
  final m = remote.length;
  // Classic longest-common-subsequence table.
  final dp = List.generate(
    n + 1,
    (_) => List<int>.filled(m + 1, 0),
  );
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = local[i] == remote[j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }

  final lines = <LyricsDiffLine>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (local[i] == remote[j]) {
      lines.add(LyricsDiffLine(local: local[i], remote: remote[j], same: true));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      lines.add(LyricsDiffLine(local: local[i], remote: '', same: false));
      i++;
    } else {
      lines.add(LyricsDiffLine(local: '', remote: remote[j], same: false));
      j++;
    }
  }
  while (i < n) {
    lines.add(LyricsDiffLine(local: local[i], remote: '', same: false));
    i++;
  }
  while (j < m) {
    lines.add(LyricsDiffLine(local: '', remote: remote[j], same: false));
    j++;
  }
  return lines;
}

/// One rendered row of the compact lyrics diff preview: either a regular
/// diff [line] or an ellipsis (`…`) separator marking content omitted
/// between two distant change blocks.
class LyricsDiffRow {
  const LyricsDiffRow.line(this.line) : separator = null;

  const LyricsDiffRow.separator()
    : line = null,
      separator = '…';

  final LyricsDiffLine? line;
  final String? separator;

  bool get isSeparator => separator != null;
}

/// Number of unchanged lines kept around every change block when the diff
/// preview is trimmed to the differences (±2 lines before/after).
const int lyricsDiffContextLines = 2;

/// Trims [diff] to the changed rows plus at most [contextLines] unchanged
/// rows before the first change and after the last change of each block.
///
/// Blocks whose context windows touch or overlap merge into one window (no
/// separator); when unchanged rows are actually omitted between two windows,
/// a `…` [LyricsDiffRow.separator] marks the gap. A change on the first row
/// starts at the first row, a change on the last row ends at the last row.
/// Returns the full list when nothing was cut (also when there are no
/// changes at all), so the caller can compare lengths to decide whether the
/// "Pokaż cały tekst" toggle is needed.
List<LyricsDiffRow> truncateLyricsDiff(
  List<LyricsDiffLine> diff, {
  int contextLines = lyricsDiffContextLines,
}) {
  if (diff.isEmpty) return const [];

  final changedIndices = <int>[
    for (var i = 0; i < diff.length; i++)
      if (!diff[i].same) i,
  ];
  if (changedIndices.isEmpty) {
    return [for (final line in diff) LyricsDiffRow.line(line)];
  }

  // Every changed row keeps its ±contextLines neighbourhood; overlapping
  // windows of consecutive change blocks merge automatically.
  final kept = <int>{...changedIndices};
  for (final index in changedIndices) {
    for (var offset = 1; offset <= contextLines; offset++) {
      if (index - offset >= 0) kept.add(index - offset);
      if (index + offset < diff.length) kept.add(index + offset);
    }
  }

  final rows = <LyricsDiffRow>[];
  var previousKept = -1;
  for (var i = 0; i < diff.length; i++) {
    if (!kept.contains(i)) continue;
    if (previousKept != -1 && i > previousKept + 1) {
      rows.add(const LyricsDiffRow.separator());
    }
    rows.add(LyricsDiffRow.line(diff[i]));
    previousKept = i;
  }
  return rows;
}

/// Short human-readable summary of a bundle's chord sets, e.g.
/// `2 zestawy (G, capo 0 • D, capo 2)`.
String describeChordSets(SyncSongBundle bundle) {
  if (bundle.chordSets.isEmpty) return 'brak zestawów akordów';
  final keys = bundle.chordSets
      .map((set) => '${set.key}, capo ${set.capo}')
      .join(' • ');
  return '${bundle.chordSets.length} '
      '${bundle.chordSets.length == 1 ? 'zestaw' : 'zestawy'} ($keys)';
}