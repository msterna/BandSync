import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted boolean flag stored in SharedPreferences. Both the value and the
/// write go through the notifier so every screen sees the same state.
class BoolPrefNotifier extends AsyncNotifier<bool> {
  BoolPrefNotifier(this._key, {this.defaultValue = false});

  final String _key;
  final bool defaultValue;

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? defaultValue;
  }

  Future<void> setValue(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
    state = AsyncValue.data(value);
  }
}

/// Stage mode: while on, a long press in the song viewer never opens the
/// song editor ("Edycja zablokowana w Ustawieniach").
class StageEditLockNotifier extends BoolPrefNotifier {
  StageEditLockNotifier() : super('stage_edit_lock');
}

final stageEditLockProvider =
    AsyncNotifierProvider<StageEditLockNotifier, bool>(
      StageEditLockNotifier.new,
    );

/// Global screen wake-lock ("Podtrzymuj włączony ekran"): while on, the
/// app keeps the screen on (wakelock_plus) in every view — the songbook
/// and the stage views alike. Defaults to `true` so a live set never
/// loses the screen; the actual `WakelockPlus` calls are applied by the
/// `WakeLockManager` widget at the app root (see `main.dart`).
class KeepScreenOnNotifier extends BoolPrefNotifier {
  KeepScreenOnNotifier() : super('keep_screen_on', defaultValue: true);
}

final keepScreenOnProvider = AsyncNotifierProvider<KeepScreenOnNotifier, bool>(
  KeepScreenOnNotifier.new,
);

/// Base class for song-view interface flags scoped to the active musician
/// profile. The SharedPreferences key is built from the profile id
/// (`profile_<prefName>_<profileId>`), so changing a setting for one
/// musician never changes the view for another profile. All flags default
/// to `true`.
abstract class ProfileBoolPrefNotifier extends AsyncNotifier<bool> {
  ProfileBoolPrefNotifier(this.profileId, {this.defaultValue = true});

  /// Id of the active musician profile this flag belongs to.
  final String profileId;
  final bool defaultValue;

  /// SharedPreferences key suffix for this flag, e.g. `show_key`.
  String get prefName;

  String get _key => 'profile_${prefName}_$profileId';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? defaultValue;
  }

  Future<void> setValue(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
    state = AsyncValue.data(value);
  }
}

/// Song view: show the key ("Tonacja") line. Scoped to the active profile.
class ShowKeyNotifier extends ProfileBoolPrefNotifier {
  ShowKeyNotifier(super.profileId);

  @override
  String get prefName => 'show_key';
}

final chordsShowKeyProvider = AsyncNotifierProvider
    .family<ShowKeyNotifier, bool, String>(ShowKeyNotifier.new);

/// Song view: show the capo ("Capo") line. Scoped to the active profile.
class ShowCapoNotifier extends ProfileBoolPrefNotifier {
  ShowCapoNotifier(super.profileId);

  @override
  String get prefName => 'show_capo';
}

final chordsShowCapoProvider = AsyncNotifierProvider
    .family<ShowCapoNotifier, bool, String>(ShowCapoNotifier.new);

/// Song view: show the semitone transposition control (-12..+12) in the
/// chords card of the Instrumentalist view (the Guitarist layout has no
/// transposition at all). The flag is persisted per profile. Scoped to the
/// active profile.
class ShowTranspositionNotifier extends ProfileBoolPrefNotifier {
  ShowTranspositionNotifier(super.profileId);

  @override
  String get prefName => 'show_transposition';
}

final chordsShowTranspositionProvider = AsyncNotifierProvider
    .family<ShowTranspositionNotifier, bool, String>(ShowTranspositionNotifier.new);

/// Song view: show the bottom tab bar ("Tekst | Akordy/Metronom | Notatki")
/// in the song viewer. When off, pages are switched by dragging only.
/// Scoped to the active profile.
class ShowBottomTabsNotifier extends ProfileBoolPrefNotifier {
  ShowBottomTabsNotifier(super.profileId);

  @override
  String get prefName => 'show_bottom_tabs';
}

final chordsShowBottomTabsProvider = AsyncNotifierProvider
    .family<ShowBottomTabsNotifier, bool, String>(ShowBottomTabsNotifier.new);