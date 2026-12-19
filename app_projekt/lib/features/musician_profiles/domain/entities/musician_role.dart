/// The fixed set of musician roles offered when creating or editing a profile.
///
/// The role itself is stored as a free-form string on `profileId`-keyed
/// profiles (and synced as-is between master and client), so matching is done
/// with tolerant checks on the normalized (trim + lowercase) value. New
/// profiles use the canonical names from [all] (alphabetical order); older
/// databases and network payloads may still carry the legacy names
/// ("Gitarzysta", "Instrumentalista", "Perkusista", "Wokalista") — every
/// predicate below accepts both forms, and [displayName] normalizes them for
/// display and matching.
abstract final class MusicianRole {
  /// Every role selectable in the profile form (alphabetical order).
  static const List<String> all = [
    'Gitara',
    'Instrument',
    'Perkusja',
    'Realizator',
    'Skrzypce',
    'Wokal',
  ];

  static String normalize(String? role) => role?.trim().toLowerCase() ?? '';

  /// Canonical display name of a role: legacy names stored in older
  /// databases or arriving over the network are mapped to the current
  /// vocabulary ("Gitarzysta" -> "Gitara", "Instrumentalista" ->
  /// "Instrument", "Perkusista" -> "Perkusja", "Wokalista" -> "Wokal").
  /// Unknown free-form names are returned trimmed as-is.
  static String displayName(String? role) {
    switch (normalize(role)) {
      case 'gitara':
      case 'gitarzysta':
        return 'Gitara';
      case 'instrument':
      case 'instrumentalista':
        return 'Instrument';
      case 'perkusja':
      case 'perkusista':
        return 'Perkusja';
      case 'realizator':
        return 'Realizator';
      case 'skrzypce':
        return 'Skrzypce';
      case 'wokal':
      case 'wokalista':
        return 'Wokal';
    }
    return role?.trim() ?? '';
  }

  static bool isVocalist(String? role) {
    final normalized = normalize(role);
    return normalized == 'wokal' || normalized == 'wokalista';
  }

  static bool isGuitarist(String? role) => normalize(role).contains('gitar');

  static bool isViolinist(String? role) => normalize(role).contains('skrzyp');

  static bool isDrummer(String? role) {
    final normalized = normalize(role);
    return normalized.contains('perkus') || normalized.contains('drummer');
  }

  static bool isSoundEngineer(String? role) =>
      normalize(role).contains('realizator');

  /// True for roles whose stage view shows chords: Gitara (including the
  /// legacy "Gitarzysta") and every instrument role — canonical "Instrument",
  /// legacy "Instrumentalista" and free-form names such as "Gitara basowa",
  /// "Pianino" or "Klawisz". Vocal, drums, violin and sound-engineer roles
  /// never display chords. Unknown free-form names count as instrument roles,
  /// mirroring the default branch of [viewSettingsForRole].
  static bool displaysChords(String? role) =>
      !isVocalist(role) &&
      !isDrummer(role) &&
      !isViolinist(role) &&
      !isSoundEngineer(role);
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
  /// view (Instrument only — the guitarist has no transposition).
  transposition,

  /// Show the bottom tab bar ("Tekst | Akordy/Metronom | Notatki") in the
  /// song viewer; when off, pages are switched by dragging only.
  bottomTabs,
}

/// The song-view toggles that apply to the given profile role:
///
/// - Gitara: Tonacja, Capo, Dolny pasek zakładek
/// - Instrument (and every other instrument role): Tonacja,
///   Transpozycja, Dolny pasek zakładek
/// - Skrzypce: Tonacja, Dolny pasek zakładek
/// - Perkusja / Realizator: Dolny pasek zakładek
/// - Wokal: none
Set<ProfileViewSetting> viewSettingsForRole(String? role) {
  if (MusicianRole.isVocalist(role)) {
    return const <ProfileViewSetting>{};
  }
  if (MusicianRole.isDrummer(role) || MusicianRole.isSoundEngineer(role)) {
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
      ProfileViewSetting.bottomTabs,
    };
  }
  // Instrument is the default for every other instrument role.
  return const <ProfileViewSetting>{
    ProfileViewSetting.key,
    ProfileViewSetting.transposition,
    ProfileViewSetting.bottomTabs,
  };
}
