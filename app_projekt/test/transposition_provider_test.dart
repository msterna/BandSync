import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/features/song_viewer/presentation/providers/transposition_provider.dart';

SongTranspositionKey _keyFor({
  String songId = 'song-1',
  String profileId = 'profile-1',
}) {
  return SongTranspositionKey(songId, profileId);
}

void main() {
  late ProviderContainer container;

  setUp(() {
    // A fresh empty SharedPreferences store per test.
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  group('SongTranspositionNotifier', () {
    test('defaults to 0 when nothing was stored', () async {
      final value =
          await container.read(songTranspositionProvider(_keyFor()).future);
      expect(value, 0);
    });

    test('setSemitones applies +1 and -1 changes', () async {
      final provider = songTranspositionProvider(_keyFor());
      final notifier = container.read(provider.notifier);

      await notifier.setSemitones(1);
      expect(container.read(provider).value, 1);

      await notifier.setSemitones(-1);
      expect(container.read(provider).value, -1);
    });

    test('clamps values to exactly -12..+12', () async {
      final provider = songTranspositionProvider(_keyFor());
      final notifier = container.read(provider.notifier);

      // Above the upper bound: clamped to +12.
      await notifier.setSemitones(13);
      expect(container.read(provider).value, SongTranspositionNotifier.maxSemitones);
      expect(container.read(provider).value, 12);

      // Below the lower bound: clamped to -12.
      await notifier.setSemitones(-15);
      expect(
        container.read(provider).value,
        SongTranspositionNotifier.minSemitones,
      );
      expect(container.read(provider).value, -12);

      // Boundary values are accepted unchanged.
      await notifier.setSemitones(12);
      expect(container.read(provider).value, 12);
      await notifier.setSemitones(-12);
      expect(container.read(provider).value, -12);
    });

    test('clamps out-of-range stored values when reloaded', () async {
      SharedPreferences.setMockInitialValues(
        {'transposition_song-1_profile-1': 99},
      );
      final value =
          await container.read(songTranspositionProvider(_keyFor()).future);
      expect(value, SongTranspositionNotifier.maxSemitones);
    });

    test('reset returns the value to 0', () async {
      final provider = songTranspositionProvider(_keyFor());
      final notifier = container.read(provider.notifier);

      await notifier.setSemitones(5);
      expect(container.read(provider).value, 5);

      await notifier.reset();
      expect(container.read(provider).value, 0);
    });

    test('persists the value in SharedPreferences under the transposition key',
        () async {
      final provider =
          songTranspositionProvider(_keyFor(songId: 's1', profileId: 'p1'));
      await container.read(provider.notifier).setSemitones(3);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('transposition_s1_p1'), 3);
    });

    test('survives a provider container disposal (app restart)', () async {
      final provider =
          songTranspositionProvider(_keyFor(songId: 's1', profileId: 'p1'));
      await container.read(provider.notifier).setSemitones(3);
      container.dispose();

      container = ProviderContainer();
      final value = await container.read(provider.future);
      expect(value, 3);
    });

    test('values are independent per songId + profileId pair', () async {
      final a =
          songTranspositionProvider(_keyFor(songId: 's1', profileId: 'p1'));
      final b =
          songTranspositionProvider(_keyFor(songId: 's1', profileId: 'p2'));
      final c =
          songTranspositionProvider(_keyFor(songId: 's2', profileId: 'p1'));

      await container.read(a.notifier).setSemitones(2);
      await container.read(b.notifier).setSemitones(-4);
      await container.read(c.notifier).setSemitones(7);

      // The in-memory states do not bleed into each other.
      expect(container.read(a).value, 2);
      expect(container.read(b).value, -4);
      expect(container.read(c).value, 7);

      // And each pair was persisted under its own SharedPreferences key.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('transposition_s1_p1'), 2);
      expect(prefs.getInt('transposition_s1_p2'), -4);
      expect(prefs.getInt('transposition_s2_p1'), 7);
    });
  });
}
