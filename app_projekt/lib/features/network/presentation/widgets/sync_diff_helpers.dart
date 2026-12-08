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