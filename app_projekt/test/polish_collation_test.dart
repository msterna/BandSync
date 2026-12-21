import 'package:flutter_test/flutter_test.dart';

import 'package:app_projekt/features/songs/domain/polish_collation.dart';

void main() {
  group('comparePolishText — Polish alphabet', () {
    test('letter sections order as K, L, Ł, M and P, R, S, Ś, T', () {
      const shuffled = ['S', 'K', 'Ś', 'M', 'Ł', 'T', 'P', 'R', 'L', 'Z'];
      final sorted = shuffled.toList()..sort(comparePolishText);
      expect(sorted, ['K', 'L', 'Ł', 'M', 'P', 'R', 'S', 'Ś', 'T', 'Z']);
    });

    test('alphabet tail orders as Z before Ź before Ż', () {
      final sorted = ['Ż', 'Z', 'Ź'].toList()..sort(comparePolishText);
      expect(sorted, ['Z', 'Ź', 'Ż']);
    });

    test('each diacritic letter sits right after its base letter', () {
      expect(comparePolishText('A', 'Ą'), lessThan(0));
      expect(comparePolishText('Ą', 'B'), lessThan(0));
      expect(comparePolishText('C', 'Ć'), lessThan(0));
      expect(comparePolishText('Ć', 'D'), lessThan(0));
      expect(comparePolishText('E', 'Ę'), lessThan(0));
      expect(comparePolishText('Ę', 'F'), lessThan(0));
      expect(comparePolishText('N', 'Ń'), lessThan(0));
      expect(comparePolishText('Ń', 'O'), lessThan(0));
      expect(comparePolishText('O', 'Ó'), lessThan(0));
      expect(comparePolishText('Ó', 'P'), lessThan(0));
    });

    test('Ł and Ś sort before M and T (ASCII/Unicode trap)', () {
      // In raw ASCII order `Ł` (U+0141) and `Ś` (U+015A) land after `Z`,
      // pushing diacritic titles to the very end of the list.
      expect(comparePolishText('Łódź', 'Mama'), lessThan(0));
      expect(comparePolishText('Świat', 'Taniec'), lessThan(0));
      expect(comparePolishText('Łka', 'Zaja'), lessThan(0));
      expect(comparePolishText('Świt', 'Zajęcze'), lessThan(0));
    });

    test('a Polish letter mid-word sorts at its alphabet position', () {
      // Every Polish diacritic code unit (U+0104+) sits above all ASCII
      // letters, so in raw order `Kot` would beat `Kąt` even though `ą`
      // belongs right after `a` in the alphabet.
      expect(comparePolishText('Kąt', 'Kot'), lessThan(0));
      expect(comparePolishText('Gałązka', 'Gatunek'), lessThan(0));
      expect(comparePolishText('Kołysanka', 'Kontynuuj'), lessThan(0));
    });

    test('comparison is case-insensitive', () {
      final sorted = ['taniec', 'ŁÓDŹ', 'mama', 'ŚWIT', 'ąka']
          .toList()
          ..sort(comparePolishText);
      expect(sorted, ['ąka', 'ŁÓDŹ', 'mama', 'ŚWIT', 'taniec']);
      expect(comparePolishText('łódź', 'MAMA'), lessThan(0));
      expect(comparePolishText('świat', 'TANIEC'), lessThan(0));
    });

    test('full ordering of titles with Polish diacritics', () {
      final shuffled = [
        'Żagiel',
        'Taniec',
        'Ósmy',
        'Łódź',
        'Świat',
        'Bąki',
        'Źrebię',
        'Kot',
        'Ąka',
        'Mama',
        'Zajęcze',
      ];
      final sorted = shuffled.toList()..sort(comparePolishText);
      expect(sorted, [
        'Ąka',
        'Bąki',
        'Kot',
        'Łódź',
        'Mama',
        'Ósmy',
        'Świat',
        'Taniec',
        'Zajęcze',
        'Źrebię',
        'Żagiel',
      ]);
    });

    test('non-alphabet characters keep their previous ASCII ordering', () {
      // Digits and symbols still sort before letters (like plain
      // `String.compareTo` did), so the `#`/tags bucketing is untouched.
      expect(comparePolishText('10', 'A'), lessThan(0));
      expect(comparePolishText('#', 'A'), lessThan(0));
      expect(comparePolishText('10', '12'), lessThan(0));
      final sorted = ['Żagiel', 'Mb', '10', '#3'].toList()
        ..sort(comparePolishText);
      expect(sorted, ['#3', '10', 'Mb', 'Żagiel']);
    });

    test('shorter title sorts before a longer one with the same prefix', () {
      expect(comparePolishText('Ma', 'Mama'), lessThan(0));
      expect(comparePolishText('Łódź', 'Łódźka'), lessThan(0));
    });

    test('case-insensitive ties stay deterministic (anti-symmetric)', () {
      // `ŚWIAT` and `świat` collate equal — the fallback keeps the order
      // stable and consistent in both directions.
      expect(comparePolishText('ŚWIAT', 'świat'), isNot(0));
      expect(
        comparePolishText('ŚWIAT', 'świat').sign,
        -comparePolishText('świat', 'ŚWIAT').sign,
      );
    });
  });

  group('kPolishAlphabetOrder', () {
    test('lists the full Polish alphabet in collation order', () {
      expect(kPolishAlphabetOrder, [
        'A', 'Ą', 'B', 'C', 'Ć', 'D', 'E', 'Ę', 'F', 'G', 'H', 'I', 'J',
        'K', 'L', 'Ł', 'M', 'N', 'Ń', 'O', 'Ó', 'P', 'Q', 'R', 'S', 'Ś',
        'T', 'U', 'V', 'W', 'X', 'Y', 'Z', 'Ź', 'Ż',
      ]);
    });

    test('every letter collates before the next one, also lowercased', () {
      for (var i = 0; i < kPolishAlphabetOrder.length - 1; i++) {
        final current = kPolishAlphabetOrder[i];
        final next = kPolishAlphabetOrder[i + 1];
        expect(
          comparePolishText(current, next),
          lessThan(0),
          reason: '$current should sort before $next',
        );
        expect(
          comparePolishText(current.toLowerCase(), next),
          lessThan(0),
          reason: '${current.toLowerCase()} should sort before $next',
        );
      }
    });
  });
}