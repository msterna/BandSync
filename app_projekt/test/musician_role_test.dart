// Role name unification tests:
//
// 1. `MusicianRole.all` — the six canonical role names in strict
//    alphabetical order (Gitara, Instrument, Perkusja, Realizator,
//    Skrzypce, Wokal).
// 2. Backward compatibility — legacy names stored in older databases and
//    still arriving over the network ("Gitarzysta", "Instrumentalista",
//    "Perkusista", "Wokalista") are normalized by `MusicianRole.displayName`
//    and still match every role predicate and `viewSettingsForRole`.
import 'package:flutter_test/flutter_test.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';

void main() {
  group('MusicianRole.all', () {
    test('is the six canonical role names in strict alphabetical order', () {
      expect(
        MusicianRole.all,
        orderedEquals(const [
          'Gitara',
          'Instrument',
          'Perkusja',
          'Realizator',
          'Skrzypce',
          'Wokal',
        ]),
      );
      final sorted = [...MusicianRole.all]..sort();
      expect(MusicianRole.all, equals(sorted));
    });
  });

  group('MusicianRole.displayName', () {
    test('returns the canonical name for every entry of MusicianRole.all', () {
      for (final role in MusicianRole.all) {
        expect(MusicianRole.displayName(role), role, reason: 'role: $role');
      }
    });

    test('maps legacy names to the canonical vocabulary', () {
      expect(MusicianRole.displayName('Gitarzysta'), 'Gitara');
      expect(MusicianRole.displayName('Instrumentalista'), 'Instrument');
      expect(MusicianRole.displayName('Perkusista'), 'Perkusja');
      expect(MusicianRole.displayName('Wokalista'), 'Wokal');
      expect(MusicianRole.displayName('Realizator'), 'Realizator');
      expect(MusicianRole.displayName('Skrzypce'), 'Skrzypce');
    });

    test('is case- and whitespace-insensitive and keeps unknown names', () {
      expect(MusicianRole.displayName('  gitarzysta '), 'Gitara');
      expect(MusicianRole.displayName('PERKUSJA'), 'Perkusja');
      expect(MusicianRole.displayName('Pianino'), 'Pianino');
      expect(MusicianRole.displayName(null), isEmpty);
    });
  });

  group('role predicates stay backward compatible', () {
    test('accept both the canonical and the legacy name', () {
      // Wokal / Wokalista
      expect(MusicianRole.isVocalist('Wokal'), isTrue);
      expect(MusicianRole.isVocalist('Wokalista'), isTrue);
      // Gitara / Gitarzysta
      expect(MusicianRole.isGuitarist('Gitara'), isTrue);
      expect(MusicianRole.isGuitarist('Gitarzysta'), isTrue);
      // Perkusja / Perkusista
      expect(MusicianRole.isDrummer('Perkusja'), isTrue);
      expect(MusicianRole.isDrummer('Perkusista'), isTrue);
      // Skrzypce
      expect(MusicianRole.isViolinist('Skrzypce'), isTrue);
      // Realizator
      expect(MusicianRole.isSoundEngineer('Realizator'), isTrue);
    });

    test('viewSettingsForRole treats legacy and canonical names alike', () {
      expect(viewSettingsForRole('Gitarzysta'), viewSettingsForRole('Gitara'));
      expect(
        viewSettingsForRole('Instrumentalista'),
        viewSettingsForRole('Instrument'),
      );
      expect(viewSettingsForRole('Perkusista'), viewSettingsForRole('Perkusja'));
      expect(viewSettingsForRole('Wokalista'), viewSettingsForRole('Wokal'));
      expect(viewSettingsForRole('Skrzypce'), viewSettingsForRole('Skrzypce'));
      expect(
        viewSettingsForRole('Realizator'),
        viewSettingsForRole('Realizator'),
      );
    });
  });
}
