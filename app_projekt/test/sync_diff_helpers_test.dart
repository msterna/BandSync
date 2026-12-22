// Unit tests of the compact lyrics-diff trimming used by the sync conflict
// screen: changed rows plus at most ±2 context rows around each change
// block, `…` separators between distant blocks, and the edge cases (first
// line, last line, close blocks, no changes, empty diff).
//
// Note on the diff shape: [computeLyricsDiff] emits a replaced line as two
// adjacent changed rows (the local deletion `x|` followed by the remote
// insertion `|y`), so a "changed line" occupies two indices of the window
// arithmetic below. A run of several replacements groups all deletions
// first and all insertions after (the LCS tie-break prefers the deletion
// side when both directions keep the same score).
import 'package:flutter_test/flutter_test.dart';

import 'package:app_projekt/features/network/presentation/widgets/sync_diff_helpers.dart';

void main() {
  /// Builds the aligned two-column diff of [local] vs [remote] lyrics.
  List<LyricsDiffLine> diffOf(String local, String remote) =>
      computeLyricsDiff(splitLyricsLines(local), splitLyricsLines(remote));

  /// Numbered lyrics lines `1..n`, each on its own line.
  String numberedLines(int count) =>
      List.generate(count, (i) => 'linia ${i + 1}').join('\n');

  /// Both sides of every row as `local|remote`, separators as `…`.
  List<String> rendered(List<LyricsDiffRow> rows) => [
    for (final row in rows)
      if (row.isSeparator)
        row.separator!
      else
        '${row.line!.local}|${row.line!.remote}',
  ];

  group('truncateLyricsDiff', () {
    test('single change in the middle keeps only 2 context lines around it',
        () {
      final remoteLines = List.generate(10, (i) => 'linia ${i + 1}');
      remoteLines[4] = 'zmieniona linia 5';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(10), remoteLines.join('\n')),
      );

      // The replacement is the changed pair at diff indices 4..5; the ±2
      // windows merge into 2..7 — the other four lines are cut.
      expect(rendered(rows), [
        'linia 3|linia 3',
        'linia 4|linia 4',
        'linia 5|',
        '|zmieniona linia 5',
        'linia 6|linia 6',
        'linia 7|linia 7',
      ]);
    });

    test('change on the first line shows it plus the 2 lines after', () {
      final remoteLines = List.generate(10, (i) => 'linia ${i + 1}');
      remoteLines[0] = 'zmieniona linia 1';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(10), remoteLines.join('\n')),
      );

      // Changed pair at indices 0..1, window clamped to the start: 0..3.
      expect(rendered(rows), [
        'linia 1|',
        '|zmieniona linia 1',
        'linia 2|linia 2',
        'linia 3|linia 3',
      ]);
    });

    test('change on the last line shows the 2 lines before it to the end', () {
      final remoteLines = List.generate(10, (i) => 'linia ${i + 1}');
      remoteLines[9] = 'zmieniona linia 10';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(10), remoteLines.join('\n')),
      );

      // Changed pair at the very end (indices 9..10), window clamped: 7..10.
      expect(rendered(rows), [
        'linia 8|linia 8',
        'linia 9|linia 9',
        'linia 10|',
        '|zmieniona linia 10',
      ]);
    });

    test('two distant change blocks are joined with an ellipsis separator',
        () {
      // Replacements at indices 2 and 9 of 12 lines: the ±2 windows
      // (0..5 and 7..12 in diff coordinates) hide two unchanged rows.
      final remoteLines = List.generate(12, (i) => 'linia ${i + 1}');
      remoteLines[2] = 'zmiana A';
      remoteLines[9] = 'zmiana B';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(12), remoteLines.join('\n')),
      );

      expect(rendered(rows), [
        'linia 1|linia 1',
        'linia 2|linia 2',
        'linia 3|',
        '|zmiana A',
        'linia 4|linia 4',
        'linia 5|linia 5',
        '…',
        'linia 8|linia 8',
        'linia 9|linia 9',
        'linia 10|',
        '|zmiana B',
        'linia 11|linia 11',
        'linia 12|linia 12',
      ]);
    });

    test('blocks 4 unchanged lines apart merge without a separator', () {
      // Replacements at indices 2 and 7: the windows 0..5 and 6..11 touch
      // exactly — nothing is hidden, so no `…` appears.
      final remoteLines = List.generate(12, (i) => 'linia ${i + 1}');
      remoteLines[2] = 'zmiana A';
      remoteLines[7] = 'zmiana B';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(12), remoteLines.join('\n')),
      );

      expect(rendered(rows), isNot(contains('…')));
      expect(rows, hasLength(12));
    });

    test('blocks 5 unchanged lines apart get a separator', () {
      // Boundary of the rule above: replacement pair windows 0..5 and
      // 7..12 leave diff index 6 hidden.
      final remoteLines = List.generate(12, (i) => 'linia ${i + 1}');
      remoteLines[2] = 'zmiana A';
      remoteLines[8] = 'zmiana B';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(12), remoteLines.join('\n')),
      );

      expect(rendered(rows), contains('…'));
      // 12 kept rows + 1 separator.
      expect(rows, hasLength(13));
    });

    test('a block of consecutive replacements keeps 2 lines around the block',
        () {
      // Three replaced lines (indices 3..5) = six changed rows (3..8: three
      // deletions, then three insertions); the context counts the block
      // edges: window 1..10.
      final remoteLines = List.generate(10, (i) => 'linia ${i + 1}');
      remoteLines[3] = 'zmiana A';
      remoteLines[4] = 'zmiana B';
      remoteLines[5] = 'zmiana C';

      final rows = truncateLyricsDiff(
        diffOf(numberedLines(10), remoteLines.join('\n')),
      );

      expect(rendered(rows), [
        'linia 2|linia 2',
        'linia 3|linia 3',
        'linia 4|',
        'linia 5|',
        'linia 6|',
        '|zmiana A',
        '|zmiana B',
        '|zmiana C',
        'linia 7|linia 7',
        'linia 8|linia 8',
      ]);
      expect(rendered(rows), isNot(contains('…')));
    });

    test('identical texts return every row and no separator', () {
      final rows = truncateLyricsDiff(
        diffOf(numberedLines(8), numberedLines(8)),
      );

      expect(rows, hasLength(8));
      expect(rendered(rows), isNot(contains('…')));
      expect(rows.every((row) => row.line!.same), isTrue);
    });

    test('short text with nothing cut returns the full diff', () {
      // 3 lines, change in the middle: the ±2 window covers everything, so
      // the caller sees trimmed.length == diff.length and hides the toggle.
      final diff = diffOf('a\nb\nc', 'a\nzmiana\nc');
      final rows = truncateLyricsDiff(diff);

      expect(rows, hasLength(diff.length));
      expect(rendered(rows), isNot(contains('…')));
    });

    test('empty diff returns an empty list', () {
      expect(truncateLyricsDiff(const []), isEmpty);
    });
  });
}