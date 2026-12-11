/// The fixed set of musician roles offered when creating or editing a profile.
///
/// The role itself is stored as a free-form string on [profileId]-keyed
/// profiles (and synced as-is between master and client), so matching is done
/// with tolerant `contains` checks on the normalized (trim + lowercase) value.
abstract final class MusicianRole {
  /// Every role selectable in the profile form (display order).
  static const List<String> all = [
    'Wokalista',
    'Gitarzysta',
    'Instrumentalista',
    'Perkusista',
    'Skrzypce',
    'Realizator',
  ];

  static String normalize(String? role) => role?.trim().toLowerCase() ?? '';

  static bool isVocalist(String? role) => normalize(role) == 'wokalista';

  static bool isGuitarist(String? role) => normalize(role).contains('gitar');

  static bool isViolinist(String? role) => normalize(role).contains('skrzyp');

  static bool isDrummer(String? role) {
    final normalized = normalize(role);
    return normalized.contains('perkus') || normalized.contains('drummer');
  }

  static bool isSoundEngineer(String? role) =>
      normalize(role).contains('realizator');
}

/// View-visibility toggles shown in the settings screen and consumed by the
/// song viewer layouts. Every flag is persisted in SharedPreferences under a
/// per-profile key (`profile_<name>_<profileId>`), so changing a toggle for
/// one profile never affects the view of another profile.
enum ProfileViewSetting {
  /// Show the song key ("Tonacja").
  key,

  /// Show the capo ("Capo").
  capo,

  /// Show the semitone transposition control (-12..+12) in the chords
  /// view (Gitarzysta and Instrumentalista).
  transposition,

  /// Show the bottom tab bar ("Tekst | Akordy/Metronom | Notatki") in the
  /// song viewer; when off, pages are switched by dragging only.
  bottomTabs,
}

/// The song-view toggles that apply to the given profile role:
///
/// - Gitarzysta: Tonacja, Capo, Transpozycja, Dolny pasek zakładek
/// - Instrumentalista (and every other instrument role): Tonacja,
///   Transpozycja, Dolny pasek zakładek
/// - Skrzypce: Tonacja, Dolny pasek zakładek
/// - Perkusista: Dolny pasek zakładek
/// - Wokalista / Realizator: none
Set<ProfileViewSetting> viewSettingsForRole(String? role) {
  if (MusicianRole.isVocalist(role) || MusicianRole.isSoundEngineer(role)) {
    return const <ProfileViewSetting>{};
  }
  if (MusicianRole.isDrummer(role)) {
    return const <ProfileViewSetting>{ProfileViewSetting.bottomTabs};
  }
  if (MusicianRole.isViolinist(role)) {
    return const <ProfileViewSetting>{
      ProfileViewSetting.key,
      ProfileViewSetting.bottomTabs,
    };
  }
  if (MusicianRole.isGuitarist(role)) {
    return const <ProfileViewSetting>{
      ProfileViewSetting.key,
      ProfileViewSetting.capo,
      ProfileViewSetting.transposition,
      ProfileViewSetting.bottomTabs,
    };
  }
  // Instrumentalista is the default for every other instrument role.
  return const <ProfileViewSetting>{
    ProfileViewSetting.key,
    ProfileViewSetting.transposition,
    ProfileViewSetting.bottomTabs,
  };
}
