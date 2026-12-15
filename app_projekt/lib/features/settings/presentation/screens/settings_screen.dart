import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/core/services/app_version_provider.dart';
import 'package:app_projekt/features/backup/presentation/providers/backup_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

/// Central settings screen with three sections:
///
/// 1. **Musician profile** — shows the active profile and opens the profile
///    selection screen (switch / add / edit / delete profiles).
/// 2. **Appearance and display** — the global lyric font-size mode
///    (AUTO / SMALL / MEDIUM / LARGE / VERY LARGE), persisted in
///    SharedPreferences and applied by every song viewer layout.
/// 3. **Import and song database** — imports a PowerPoint presentation or
///    permanently deletes every song from the local database (with a
///    confirmation dialog).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Asks for confirmation, then deletes every song from the database in a
  /// single Drift transaction and refreshes the songbook providers.
  Future<void> _confirmDeleteAllSongs(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Usunąć wszystkie piosenki?'),
        content: const Text(
          'Czy na pewno chcesz usunąć wszystkie piosenki z lokalnej bazy? '
          'Tej operacji nie można cofnąć.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Usuń wszystko',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(songRepositoryProvider).deleteAllSongs();
    invalidateSongbookProviders(ref);

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Usunięto wszystkie piosenki.')),
    );
  }

  /// Exports the whole database to a user-chosen `.json` backup file.
  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref
          .read(backupNotifierProvider.notifier)
          .exportBackup();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == null
                ? 'Eksport anulowany.'
                : 'Zapisano ${result.fileName} '
                      '(${result.songCount} utworów, ${result.noteCount} notatek).',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Eksport nie powiódł się: $error')),
      );
    }
  }

  /// Short status line shown in the network tile: badge first (master/client
  /// active), otherwise the persisted working mode.
  String _networkModeSubtitle(WidgetRef ref) {
    final badge = ref.watch(networkBadgeProvider);
    if (badge != null) {
      return 'Aktywny: ${badge.label}';
    }
    final mode = ref.watch(networkModeProvider).value;
    return switch (mode) {
      NetworkMode.master => 'Wybrany tryb: Master (serwer zatrzymany)',
      NetworkMode.client => 'Wybrany tryb: Klient',
      _ => 'Graj solo (offline)',
    };
  }

  /// Asks for confirmation, then restores the database from a `.json` backup.
  Future<void> _importBackup(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Przywrócić kopię zapasową?'),
        content: const Text(
          'Rekordy z kopii zapasowej zostaną dodane lub nadpisane w lokalnej '
          'bazie (utwory, alternatywne tytuły, akordy, tagi, profile i notatki). '
          'Trwają one równolegle z istniejącymi danymi o tym samym identyfikatorze.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Przywróć'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final summary = await ref
          .read(backupNotifierProvider.notifier)
          .importBackup();
      if (!context.mounted) return;
      if (summary == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Import anulowany.')),
        );
        return;
      }
      // Refresh every view that reads the restored tables.
      invalidateSongbookProviders(ref);
      ref.invalidate(activeMusicianProfileProvider);
      ref.read(musicianProfilesRevisionProvider.notifier).bump();

      final exportedAt = summary.exportedAt.toLocal().toString().split('.').first;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Przywrócono ${summary.songCount} utworów '
            '(${summary.noteCount} notatek). Kopia z: $exportedAt',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import nie powiódł się: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(activeMusicianProfileProvider);
    final colorScheme = Theme.of(context).colorScheme;

    // View settings are scoped to the active musician profile.
    final activeProfile = profileAsync.value;
    final viewProfileId = activeProfile?.profileId ?? 'default';

    // Only the song-view toggles that apply to the active role are shown;
    // each one is persisted under a per-profile SharedPreferences key.
    final roleViewSettings = viewSettingsForRole(activeProfile?.role);
    final roleViewSettingTiles = [
      for (final setting in ProfileViewSetting.values)
        if (roleViewSettings.contains(setting))
          _ViewSettingTile(setting: setting, profileId: viewProfileId),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ustawienia'),
        centerTitle: true,
      ),
      body: ListView(
        // The list scrolls full-bleed, so its bottom padding carries the
        // system bottom inset (Android 3-button navigation bar) itself:
        // the version footer at the end of the content always rests above
        // the nav bar when scrolled to the bottom.
        padding: EdgeInsets.fromLTRB(
          16.0,
          16.0,
          16.0,
          16.0 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          Text(
            'Sieć Wi-Fi i synchronizacja zespołu',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8.0),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.wifi_tethering),
              title: const Text('Sieć Wi-Fi i synchronizacja zespołu'),
              subtitle: Text(_networkModeSubtitle(ref)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/network'),
            ),
          ),
          const SizedBox(height: 24.0),
          Text(
            'Profil muzyka',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8.0),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Aktywny profil muzyka'),
              subtitle: profileAsync.when(
                data: (profile) => Text(
                  profile == null
                      ? 'Brak aktywnego profilu — dotknij, aby wybrać lub dodać profil'
                      : '${profile.name} • '
                          '${MusicianRole.displayName(profile.role)}\n'
                          'Przełączaj, dodawaj, edytuj i usuwaj profile',
                ),
                loading: () => const Text('Ładowanie…'),
                error: (error, stack) => Text('Błąd: $error'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(
                '/profile-selection',
                extra: 'settings',
              ),
            ),
          ),
          const SizedBox(height: 24.0),
          Text(
            'Wygląd i wyświetlanie',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8.0),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                _FontSizeSettingsTile(
                  modeAsync: ref.watch(songFontSizeModeProvider),
                ),
                const Divider(height: 1.0),
                SwitchListTile(
                  title: const Text('Podtrzymuj włączony ekran'),
                  subtitle: const Text(
                    'Zapobiega automatycznemu blokowaniu ekranu podczas '
                    'działania aplikacji',
                  ),
                  value: ref.watch(keepScreenOnProvider).value ?? true,
                  onChanged: (value) => ref
                      .read(keepScreenOnProvider.notifier)
                      .setValue(value),
                  activeThumbColor: const Color(0xFFFFB74D),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24.0),
          Text(
            'Edycja i akordy',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8.0),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Blokada edycji utworów'),
                  subtitle: const Text(
                    'Przytrzymanie w podglądzie utworu nie otworzy edytora',
                  ),
                  value: ref.watch(stageEditLockProvider).value ?? false,
                  onChanged: (value) => ref
                      .read(stageEditLockProvider.notifier)
                      .setValue(value),
                  activeThumbColor: const Color(0xFFFFB74D),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24.0),
          Text(
            'Ustawienia widoku aktywnego profilu',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4.0),
          Padding(
            padding: const EdgeInsets.only(left: 4.0, bottom: 8.0),
            child: Text(
              activeProfile == null
                  ? 'Ustawienia widoku dla profilu: brak aktywnego profilu'
                  : 'Ustawienia widoku dla profilu: ${activeProfile.name}',
              style: TextStyle(
                fontSize: 13.0,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: roleViewSettingTiles.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 16.0,
                    ),
                    child: Text(
                      'Ta rola nie ma przełączników widoku piosenki.',
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < roleViewSettingTiles.length; i++) ...[
                        if (i > 0) const Divider(height: 1.0),
                        roleViewSettingTiles[i],
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 24.0),
          Text(
            'Import i baza utworów',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8.0),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.slideshow_outlined),
                  title: const Text('Importuj z PowerPointa'),
                  subtitle: const Text('.pptx / .ppsx / .ppm'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/import-presentation'),
                ),
                const Divider(height: 1.0),
                ListTile(
                  leading: const Icon(Icons.upload_outlined),
                  title: const Text('Eksportuj kopię zapasową (.json)'),
                  subtitle: const Text(
                    'Zapisuje całą bazę (utwory, akordy, tagi, profile, notatki) '
                    'do czytelnego pliku JSON',
                  ),
                  trailing: ref.watch(backupNotifierProvider)
                      ? const SizedBox(
                          width: 20.0,
                          height: 20.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        )
                      : null,
                  onTap: () => _exportBackup(context, ref),
                ),
                const Divider(height: 1.0),
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Przywróć z kopii (.json)'),
                  subtitle: const Text(
                    'Scaluje lub przywraca rekordy z pliku kopii zapasowej',
                  ),
                  onTap: () => _importBackup(context, ref),
                ),
                const Divider(height: 1.0),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: colorScheme.error,
                  ),
                  title: Text(
                    'Usuń wszystkie piosenki',
                    style: TextStyle(color: colorScheme.error),
                  ),
                  subtitle: const Text(
                    'Trwale usuwa wszystkie utwory z lokalnej bazy',
                  ),
                  onTap: () => _confirmDeleteAllSongs(context, ref),
                ),
              ],
            ),
          ),
          // Discreet version footer, centered at the very end of the list.
          // The label is read from `package_info_plus` (the `version:`
          // entry in pubspec.yaml) via [appVersionProvider].
          const SizedBox(height: 24.0),
          ref.watch(appVersionProvider).when(
                data: (version) => Text(
                  version,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.0,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                // The footer is decorative, so it renders nothing while the
                // platform lookup is in flight.
                loading: () => const SizedBox.shrink(),
                error: (error, stack) => const Text(
                  'Wersja niedostępna',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.0),
                ),
              ),
        ],
      ),
    );
  }
}
/// One song-view visibility toggle scoped to the active musician profile.
/// The backing flag lives in SharedPreferences under
/// `profile_<name>_<profileId>` (see [settings_providers.dart]), so the same
/// screen shows a different tile set depending on the active role.
class _ViewSettingTile extends ConsumerWidget {
  final ProfileViewSetting setting;
  final String profileId;

  const _ViewSettingTile({required this.setting, required this.profileId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (setting) {
      ProfileViewSetting.key => SwitchListTile(
          title: const Text('Pokaż tonację'),
          value: ref.watch(chordsShowKeyProvider(profileId)).value ?? true,
          onChanged: (value) => ref
              .read(chordsShowKeyProvider(profileId).notifier)
              .setValue(value),
          activeThumbColor: const Color(0xFFFFB74D),
        ),
      ProfileViewSetting.capo => SwitchListTile(
          title: const Text('Pokaż kapodaster (Capo)'),
          value: ref.watch(chordsShowCapoProvider(profileId)).value ?? true,
          onChanged: (value) => ref
              .read(chordsShowCapoProvider(profileId).notifier)
              .setValue(value),
          activeThumbColor: const Color(0xFFFFB74D),
        ),
      ProfileViewSetting.transposition => SwitchListTile(
          title: const Text('Pokaż transpozycję'),
          value: ref
              .watch(chordsShowTranspositionProvider(profileId))
              .value ??
              true,
          onChanged: (value) => ref
              .read(chordsShowTranspositionProvider(profileId).notifier)
              .setValue(value),
          activeThumbColor: const Color(0xFFFFB74D),
        ),
      ProfileViewSetting.bottomTabs => SwitchListTile(
          title: const Text(
            'Pokaż dolny pasek zakładek w widoku utworu',
          ),
          subtitle: const Text(
            'Po wyłączeniu karty przełącza się przeciągnięciem',
          ),
          value: ref
              .watch(chordsShowBottomTabsProvider(profileId))
              .value ??
              true,
          onChanged: (value) => ref
              .read(chordsShowBottomTabsProvider(profileId).notifier)
              .setValue(value),
          activeThumbColor: const Color(0xFFFFB74D),
        ),
    };
  }
}

/// Font-size mode tile: shows the current mode and opens a menu with all
/// five modes (AUTO / MAŁA / ŚREDNIA / DUŻA / BARDZO DUŻA). Selecting one
/// persists it through [SongFontSizeModeNotifier] and instantly updates
/// every viewer layout and this tile (shared Riverpod provider).
class _FontSizeSettingsTile extends ConsumerWidget {
  final AsyncValue<SongFontSizeMode> modeAsync;

  const _FontSizeSettingsTile({required this.modeAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: const Icon(Icons.format_size),
      title: const Text('Rozmiar czcionki tekstu'),
      subtitle: modeAsync.when(
        data: (mode) => Text('Aktualny tryb: ${mode.label}'),
        loading: () => const Text('Ładowanie…'),
        error: (error, stack) => Text('Błąd: $error'),
      ),
      trailing: PopupMenuButton<SongFontSizeMode>(
        tooltip: 'Zmień rozmiar czcionki',
        icon: const Icon(Icons.arrow_drop_down),
        onSelected: (mode) =>
            ref.read(songFontSizeModeProvider.notifier).setMode(mode),
        itemBuilder: (context) => [
          for (final mode in SongFontSizeMode.values)
            PopupMenuItem<SongFontSizeMode>(
              value: mode,
              child: Row(
                children: [
                  Icon(
                    mode == modeAsync.value
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                  ),
                  const SizedBox(width: 8.0),
                  Text(mode.label),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
