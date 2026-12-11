import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Family key: the transposition value is independent per song **and**
/// per musician profile.
class SongTranspositionKey {
  final String songId;
  final String profileId;

  const SongTranspositionKey(this.songId, this.profileId);

  @override
  bool operator ==(Object other) =>
      other is SongTranspositionKey &&
      other.songId == songId &&
      other.profileId == profileId;

  @override
  int get hashCode => Object.hash(songId, profileId);
}

/// Persisted semitone transposition value (-12..+12, default 0) for one
/// song and one musician profile. Lives in SharedPreferences under
/// `transposition_<songId>_<profileId>` — the same persistence channel as
/// the per-profile view flags — so it survives app restarts and never
/// affects another song or profile.
///
/// The value is **informational only**: it tells the player which
/// Transpose setting to dial into the instrument (analogous to the capo
/// value for a guitarist). The stored chord set — its key and its chords —
/// is always displayed exactly as saved; the app never re-derives them.
class SongTranspositionNotifier extends AsyncNotifier<int> {
  SongTranspositionNotifier(this.songId, this.profileId);

  /// Lowest offset accepted by the UI controls.
  static const int minSemitones = -12;

  /// Highest offset accepted by the UI controls.
  static const int maxSemitones = 12;

  final String songId;
  final String profileId;

  String get _key => 'transposition_${songId}_$profileId';

  @override
  Future<int> build() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getInt(_key) ?? 0;
    return stored.clamp(minSemitones, maxSemitones);
  }

  /// Sets the value (clamped to -12..+12) and persists it.
  Future<void> setSemitones(int semitones) async {
    final clamped = semitones.clamp(minSemitones, maxSemitones);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, clamped);
    state = AsyncValue.data(clamped);
  }

  /// Resets the value to 0 and persists it.
  Future<void> reset() => setSemitones(0);
}

final songTranspositionProvider = AsyncNotifierProvider
    .family<SongTranspositionNotifier, int, SongTranspositionKey>(
  (key) => SongTranspositionNotifier(key.songId, key.profileId),
);
