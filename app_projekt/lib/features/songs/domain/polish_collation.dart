// Polish alphabetical collation for songbook sorting.
//
// Diacritic letters keep their own positions in the Polish alphabet
// (`A, Ą, B, C, Ć, ..., Z, Ź, Ż`) instead of falling back to raw
// ASCII/Unicode order, where `Ł` and `Ś` would end up after `Z`.
// Comparison is case-insensitive; characters outside the Polish alphabet
// (digits, symbols, other scripts) keep plain Unicode code-unit order —
// the same relative order String.compareTo gave them before.

/// The Polish alphabet in collation order, extended with `V`, `X`, `Y`
/// (letters used in loanwords that the songbook letter grids render).
const List<String> kPolishAlphabetOrder = <String>[
  'A',
  'Ą',
  'B',
  'C',
  'Ć',
  'D',
  'E',
  'Ę',
  'F',
  'G',
  'H',
  'I',
  'J',
  'K',
  'L',
  'Ł',
  'M',
  'N',
  'Ń',
  'O',
  'Ó',
  'P',
  'Q',
  'R',
  'S',
  'Ś',
  'T',
  'U',
  'V',
  'W',
  'X',
  'Y',
  'Z',
  'Ź',
  'Ż',
];

/// Lazily built lookup: lowercase code unit -> 1-based position in
/// [kPolishAlphabetOrder]. Only Polish-alphabet letters are present.
final Map<int, int> _polishLetterRanks = () {
  final ranks = <int, int>{};
  for (var i = 0; i < kPolishAlphabetOrder.length; i++) {
    final letter = kPolishAlphabetOrder[i];
    ranks[letter.toLowerCase().codeUnitAt(0)] = i + 1;
    ranks[letter.toUpperCase().codeUnitAt(0)] = i + 1;
  }
  return Map<int, int>.unmodifiable(ranks);
}();

/// Compares [a] and [b] with Polish alphabetical collation.
///
/// * Diacritic letters sort at their alphabet positions: `L` before `Ł`,
///   `S` before `Ś`, `Z` before `Ź` and `Ż` — also mid-word
///   (`Świat` before `Taniec`, `Łódź` before `Mama`).
/// * Case-insensitive: `ą` and `Ą` carry the same weight.
/// * Non-alphabetic characters (digits, symbols, spaces) sort before
///   letters and among themselves by code unit — exactly the order plain
///   [String.compareTo] produced, so the `#`/tags bucketing is unaffected.
/// * A shorter title sorts before a longer one sharing its prefix
///   (`Ma` before `Mama`); case-insensitive ties fall back to plain
///   comparison to keep the order deterministic.
int comparePolishText(String a, String b) {
  final lowerA = a.toLowerCase();
  final lowerB = b.toLowerCase();
  final sharedLength = lowerA.length < lowerB.length
      ? lowerA.length
      : lowerB.length;
  for (var i = 0; i < sharedLength; i++) {
    final unitA = lowerA.codeUnitAt(i);
    final unitB = lowerB.codeUnitAt(i);
    final rankA = _polishLetterRanks[unitA];
    final rankB = _polishLetterRanks[unitB];
    if (rankA == null) {
      if (rankB == null) {
        final byCodeUnit = unitA.compareTo(unitB);
        if (byCodeUnit != 0) return byCodeUnit;
        continue;
      }
      return -1;
    }
    if (rankB == null) return 1;
    final byRank = rankA.compareTo(rankB);
    if (byRank != 0) return byRank;
  }
  final byLength = lowerA.length.compareTo(lowerB.length);
  if (byLength != 0) return byLength;
  return a.compareTo(b);
}