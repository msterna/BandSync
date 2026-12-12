import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regression guard for the 100% Polish UI (Krok 4B-11).
///
/// Fails if any Dart file under lib/ contains a character from the Cyrillic
/// Unicode range (U+0400-U+04FF), which historically leaked into user-facing
/// labels from machine-translated strings.
void main() {
  test('no Dart file under lib/ contains Cyrillic characters', () {
    final libDir = Directory('lib');
    expect(
      libDir.existsSync(),
      isTrue,
      reason: 'This test must run from the package root (flutter test).',
    );

    // Unicode escapes (U+0400 to U+04FF) keep this test file itself free of
    // Cyrillic letters.
    final cyrillic = RegExp(r'[\u0400-\u04FF]');
    final offenders = <String>[];
    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (cyrillic.hasMatch(lines[i])) {
          offenders.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Cyrillic characters found in: $offenders',
    );
  });
}
