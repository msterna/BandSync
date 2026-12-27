/// Pure parser for the chord-script markers `^` (superscript) and `_`
/// (subscript) used inside chord-set text.
///
/// The parser is a pure-Dart utility: it knows nothing about rendering and
/// is used ONLY by the chord section (the chords card / chord-sheet
/// measurement). Song lyrics and musician notes never pass through it —
/// there the markers stay literal text.
///
/// Tokenisation rules (per the app specification):
///
/// * `^` captures every character directly after it up to a whitespace
///   character (`' '`, `'\t'`, `'\n'`), a slash (`'/'`) or the next
///   marker (`^` / `_`) — e.g. `G^sus4` is the base `G` plus the
///   superscript `sus4`, and `C^7/G` is `C` + superscript `7` + the plain
///   `/G`.
/// * `_` captures the same way, but a subscript attaches to a chord: the
///   word directly before the marker must be empty (line start, after
///   whitespace or after a `/` chord separator) or chord-like — `C_e` is
///   the base `C` plus the subscript `e`, `C/_d` keeps the `/` as plain
///   text and captures the subscript `d` right after it, while `CHORDS_A`
///   or `word_e` keep the underscore literal so stored names render
///   exactly as saved.
/// * When one chord carries both markers (`C^7+_d`, `C^7_3`, `_d^7`), the
///   two runs are merged into a single [ChordScriptStacked] token: the
///   `^` content is always the upper part and the `_` content the lower
///   part, regardless of the written order.
/// * Safety: a lone `^` / `_` whose capture is empty (immediately followed
///   by a whitespace, a slash, another marker or the end of the text) is
///   kept as a plain literal character.
library;

/// One parsed piece of a chord line.
sealed class ChordScriptToken {
  const ChordScriptToken();
}

/// A literal run of chord text — every character (whitespace included) is
/// kept verbatim, so the monospace columns stay byte-identical to the
/// stored string.
final class ChordScriptText extends ChordScriptToken {
  /// The literal text run.
  final String text;

  const ChordScriptText(this.text);
}

/// A superscript run introduced by `^` (e.g. `sus4` in `G^sus4`).
final class ChordScriptSuperscript extends ChordScriptToken {
  /// The captured superscript content (never empty).
  final String content;

  const ChordScriptSuperscript(this.content);
}

/// A subscript run introduced by `_` (e.g. `e` in `C_e`).
final class ChordScriptSubscript extends ChordScriptToken {
  /// The captured subscript content (never empty).
  final String content;

  const ChordScriptSubscript(this.content);
}

/// A superscript and a subscript merged into one vertically stacked column
/// (e.g. `C^7+_d` renders `7+` above `d`). The upper part always comes
/// from the `^` run and the lower part from the `_` run, no matter which
/// marker was written first.
final class ChordScriptStacked extends ChordScriptToken {
  /// The superscript (upper) part — never empty.
  final String upper;

  /// The subscript (lower) part — never empty.
  final String lower;

  const ChordScriptStacked({required this.upper, required this.lower});
}

/// Tokenises chord text into [ChordScriptToken]s while preserving every
/// whitespace character verbatim inside the plain runs.
class ChordScriptParser {
  const ChordScriptParser._();

  /// Characters that terminate a script capture: whitespace, the slash
  /// (chord separators such as `C^7/G`) and the two markers themselves.
  static final RegExp _terminator = RegExp(r'[\s/^_]');

  /// A chord-like token: root letter A–G, optional accidental, optional
  /// known quality suffix and trailing digits (`C`, `Bm`, `Am7`, `F#m7`,
  /// `A7sus4`, `Cadd9`). Used by the `_` subscript rule — a subscript
  /// attaches to a chord, so a `_` only opens a subscript run when the word
  /// before it is empty (line start / after whitespace) or chord-like. A `_`
  /// glued to a longer word (`CHORDS_A`, `word_e`) is a literal underscore
  /// and stored names render exactly as saved.
  static final RegExp _chordLike = RegExp(
    r'^[A-G](#|b)?[0-9]*(m|maj|min|dim|aug|sus|add|alt)?[0-9]*$',
  );

  /// Splits a plain run into words; used by the `_` rule to find the word
  /// immediately preceding a subscript candidate.
  static final RegExp _words = RegExp(r'\s+');

  /// Whether [text] contains at least one parseable script marker (a `^`
  /// or `_` with a non-empty capture). The chord renderer uses this as the
  /// gate between the plain monospace path and the rich script path, so a
  /// sheet without markers keeps rendering — and measuring — byte-for-byte
  /// the old way.
  static bool hasMarkers(String text) {
    if (!text.contains('^') && !text.contains('_')) return false;
    return parse(text).any((token) => token is! ChordScriptText);
  }

  /// Splits [text] into tokens. Whitespace, newlines and every other
  /// non-marker character stay inside [ChordScriptText] runs verbatim.
  static List<ChordScriptToken> parse(String text) {
    final tokens = <ChordScriptToken>[];
    var plainStart = 0;
    var i = 0;

    void flushPlain(int end) {
      if (end > plainStart) {
        tokens.add(ChordScriptText(text.substring(plainStart, end)));
      }
    }

    while (i < text.length) {
      final marker = text[i];
      if (marker != '^' && marker != '_') {
        i++;
        continue;
      }

      // A subscript attaches to a chord: the `_` opens a subscript run only
      // when the word directly before it (the tail of the pending plain
      // run, after the last whitespace OR `/` chord separator) is empty —
      // line start, after whitespace or right after a slash (`C/_d`,
      // `C^7+ /_d`) — or chord-like (`C_e`, `G_e`, `Bm_e`, `C/G_e`). A `_`
      // glued to a longer word (`CHORDS_A`, `word_e`) is a literal
      // underscore, so stored names render exactly as saved. The paired
      // `^…_…` form is merged by the `^` handler below and never reaches
      // this branch.
      if (marker == '_') {
        final lastWord = text
            .substring(plainStart, i)
            .split(_words)
            .last
            .split('/')
            .last;
        if (lastWord.isNotEmpty && !_chordLike.hasMatch(lastWord)) {
          i++;
          continue;
        }
      }

      // Capture the run directly after the marker up to the first
      // terminator (whitespace, '/' or the next marker).
      var j = i + 1;
      while (j < text.length && !_terminator.hasMatch(text[j])) {
        j++;
      }
      final content = text.substring(i + 1, j);

      // Safety: an empty capture (lone marker before a terminator / end)
      // stays a literal character — skip just the marker itself.
      if (content.isEmpty) {
        i++;
        continue;
      }

      // Vertical merge: the immediately following OPPOSITE marker turns
      // the two runs into one stacked token (`C^7+_d`, `_d^7`). The check
      // must be the opposite MARKER specifically — any other character
      // (a `/` chord separator, whitespace) ends the script run instead.
      final opposite = marker == '^' ? '_' : '^';
      if (j < text.length && text[j] == opposite) {
        var k = j + 1;
        while (k < text.length && !_terminator.hasMatch(text[k])) {
          k++;
        }
        final paired = text.substring(j + 1, k);
        if (paired.isNotEmpty) {
          flushPlain(i);
          tokens.add(
            marker == '^'
                ? ChordScriptStacked(upper: content, lower: paired)
                : ChordScriptStacked(upper: paired, lower: content),
          );
          plainStart = k;
          i = k;
          continue;
        }
        // The opposite marker captured nothing (e.g. `C^7_`): it stays a
        // literal; only the current run becomes a token.
      }

      flushPlain(i);
      tokens.add(
        marker == '^'
            ? ChordScriptSuperscript(content)
            : ChordScriptSubscript(content),
      );
      plainStart = j;
      i = j;
    }

    flushPlain(text.length);
    return tokens;
  }
}