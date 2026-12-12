import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

/// Network management screen: pick one of three working modes —
/// solo (offline), master (local server + mDNS broadcast) or client
/// (mDNS discovery + manual IP entry with session-password authentication).
class NetworkSessionScreen extends ConsumerStatefulWidget {
  const NetworkSessionScreen({super.key});

  @override
  ConsumerState<NetworkSessionScreen> createState() =>
      _NetworkSessionScreenState();
}

class _NetworkSessionScreenState extends ConsumerState<NetworkSessionScreen> {
  final TextEditingController _sessionNameController = TextEditingController(
    text: 'BandSync Master',
  );
  final TextEditingController _masterPasswordController =
      TextEditingController();
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _portController = TextEditingController(
    text: '$defaultPort',
  );

  @override
  void dispose() {
    _sessionNameController.dispose();
    _masterPasswordController.dispose();
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  void _onModeSelected(NetworkMode mode) {
    ref.read(networkModeProvider.notifier).setMode(mode);
    final masterNotifier = ref.read(masterServerProvider.notifier);
    final clientNotifier = ref.read(clientConnectionProvider.notifier);
    switch (mode) {
      case NetworkMode.solo:
        unawaitedGuarded(masterNotifier.stop());
        unawaitedGuarded(clientNotifier.stopDiscovery());
        unawaitedGuarded(clientNotifier.disconnect());
      case NetworkMode.master:
        unawaitedGuarded(clientNotifier.stopDiscovery());
        unawaitedGuarded(clientNotifier.disconnect());
      case NetworkMode.client:
        unawaitedGuarded(masterNotifier.stop());
        unawaitedGuarded(clientNotifier.startDiscovery());
        unawaitedGuarded(clientNotifier.disconnect());
    }
  }

  void unawaitedGuarded(Future<void> future) {
    future.catchError((_) {});
  }

  Future<void> _startMasterServer() async {
    final password = _masterPasswordController.text;
    try {
      await ref
          .read(masterServerProvider.notifier)
          .start(password: password, sessionName: _sessionNameController.text);
    } catch (_) {
      // The error is rendered in the master section via AsyncError.
    }
  }

  Future<String?> _askForSessionPassword() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hasło sesji'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Hasło sesji мастера'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Połącz'),
          ),
        ],
      ),
    );
    return password;
  }

  /// Offers the merge decision when the master already knows a profile with
  /// the same name and role as this device's active one: merging keeps the
  /// existing profile's notes and default chord sets, while "new profile"
  /// keeps the local profile as it is (and stops asking for this server).
  Future<void> _askProfileMerge(PendingProfileMatch match) async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Połączenie profili muzyka'),
        content: Text(
          "Na serwerze Master istnieje już profil "
          "'${match.name} (${MusicianRole.displayName(match.role)})'. "
          'Czy połączyć z istniejącym profilem (przejmiesz jego dane, '
          'notatki i domyślne akordy), czy utworzyć nowy osobny profil?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Użyj jako nowy profil'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Połącz z istniejącym'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    if (!mounted) return;
    final notifier = ref.read(clientConnectionProvider.notifier);
    if (choice) {
      await notifier.applyProfileMatch();
    } else {
      await notifier.dismissProfileMatch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final modeAsync = ref.watch(networkModeProvider);

    // Ask for the session password whenever the server requests it.
    ref.listen(clientConnectionProvider, (previous, next) {
      final status = next.value;
      if (status != null &&
          status.state == ClientConnectionState.awaitingPassword) {
        _askForSessionPassword().then((password) {
          if (password != null && password.isNotEmpty) {
            ref
                .read(clientConnectionProvider.notifier)
                .submitPassword(password);
          }
        });
      }
    });

    // Ask whether to merge into the master's existing profile whenever the
    // server reports a name/role match for this device's active profile.
    ref.listen(
      clientConnectionProvider.select(
        (asyncValue) => asyncValue.value?.pendingProfileMatch,
      ),
      (previous, next) {
        if (next != null && previous != next) {
          _askProfileMerge(next);
        }
      },
    );

    // Live song/slide following is handled globally in the app root
    // (main.dart), so it keeps working outside this screen.

    final mode = modeAsync.value ?? NetworkMode.solo;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sieć Wi-Fi i synchronizacja zespołu'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          SegmentedButton<NetworkMode>(
            segments: const [
              ButtonSegment(
                value: NetworkMode.solo,
                label: Text('Solo'),
                icon: Icon(Icons.cloud_off),
              ),
              ButtonSegment(
                value: NetworkMode.master,
                label: Text('Master'),
                icon: Icon(Icons.dns_outlined),
              ),
              ButtonSegment(
                value: NetworkMode.client,
                label: Text('Klient'),
                icon: Icon(Icons.devices_other),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (selection) => _onModeSelected(selection.first),
          ),
          const SizedBox(height: 24.0),
          switch (mode) {
            NetworkMode.solo => const _SoloModeCard(),
            NetworkMode.master => _MasterModeSection(
              sessionNameController: _sessionNameController,
              passwordController: _masterPasswordController,
              onStart: _startMasterServer,
              onStop: () => ref.read(masterServerProvider.notifier).stop(),
            ),
            NetworkMode.client => _ClientModeSection(
              hostController: _hostController,
              portController: _portController,
            ),
          },
        ],
      ),
    );
  }
}

/// Default TCP port advertised on the master screen.
const int defaultPort = 8765;

/// Offline mode: no server and no client running.
class _SoloModeCard extends StatelessWidget {
  const _SoloModeCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.cloud_off),
        title: const Text('Graj solo (offline)'),
        subtitle: const Text(
          'Aplikacja działa bez sieci Wi-Fi — utwory pochodzą wyłącznie '
          'z lokalnej bazy.',
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Master mode
// ---------------------------------------------------------------------------

class _MasterModeSection extends ConsumerWidget {
  const _MasterModeSection({
    required this.sessionNameController,
    required this.passwordController,
    required this.onStart,
    required this.onStop,
  });

  final TextEditingController sessionNameController;
  final TextEditingController passwordController;
  final Future<void> Function() onStart;
  final Future<void> Function() onStop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final masterAsync = ref.watch(masterServerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: sessionNameController,
                  decoration: const InputDecoration(labelText: 'Nazwa sesji'),
                ),
                const SizedBox(height: 12.0),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Hasło sesji (4–6 znaków)',
                  ),
                ),
                const SizedBox(height: 16.0),
                masterAsync.when(
                  data: (status) => FilledButton.icon(
                    onPressed: status.isRunning
                        ? () => onStop()
                        : () => onStart(),
                    style: status.isRunning
                        ? FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFEF5350),
                          )
                        : null,
                    icon: Icon(
                      status.isRunning ? Icons.stop : Icons.play_arrow,
                    ),
                    label: Text(
                      status.isRunning ? 'Zatrzymaj serwer' : 'Uruchom serwer',
                    ),
                  ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Column(
                    children: [
                      Text(
                        'Błąd: $error',
                        style: const TextStyle(color: Color(0xFFEF5350)),
                      ),
                      const SizedBox(height: 8.0),
                      FilledButton.icon(
                        onPressed: onStart,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Uruchom serwer'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        masterAsync.maybeWhen(
          orElse: () => const SizedBox.shrink(),
          data: (status) => status.isRunning
              ? _MasterRunningCard(status: status)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Status card shown while the master server runs: addresses, mDNS state,
/// live position and the connected client list.
class _MasterRunningCard extends ConsumerWidget {
  const _MasterRunningCard({required this.status});

  final MasterServerStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final endpoint = status.port == null
        ? '—'
        : '${status.localAddresses.isNotEmpty ? status.localAddresses.first : '127.0.0.1'}:${status.port}';

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.wifi, color: Color(0xFF66BB6A)),
            title: Text('Sesja: ${status.sessionName}'),
            subtitle: Text('Adres: ws://$endpoint'),
          ),
          ListTile(
            dense: true,
            leading: Icon(
              status.mdnsActive
                  ? Icons.broadcast_on_home
                  : Icons.portable_wifi_off,
              color: status.mdnsActive
                  ? const Color(0xFF66BB6A)
                  : const Color(0xFFFFB74D),
            ),
            title: Text(
              status.mdnsActive
                  ? 'mDNS: usługa $_bandsyncLabel rozgłaszana'
                  : 'mDNS: niedostępna — podaj adres ręcznie',
            ),
          ),
          if (status.localAddresses.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Lokalne adresy IP (opcja awaryjna):',
                    style: TextStyle(color: Color(0xFFC4C4C4)),
                  ),
                  for (final address in status.localAddresses)
                    Text(
                      'ws://$address:${status.port}',
                      style: const TextStyle(fontSize: 13.0),
                    ),
                ],
              ),
            ),
          _MasterLiveRow(
            songId: status.currentSongId,
            slideIndex: status.currentSlideIndex,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 8.0),
            child: FilledButton.tonalIcon(
              onPressed: () =>
                  ref.read(masterServerProvider.notifier).requestMasterSync(),
              icon: const Icon(Icons.sync),
              label: const Text('Synchronizuj bazę teraz'),
            ),
          ),
          const _SyncConflictsBanner(),
          const Divider(height: 1.0),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
            child: Text(
              'Podłączeni muzycy (${status.clients.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (status.clients.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 12.0),
              child: Text(
                'Brak podłączonych urządzeń.',
                style: TextStyle(color: Color(0xFFC4C4C4)),
              ),
            )
          else
            for (final client in status.clients)
              ListTile(
                dense: true,
                leading: Icon(
                  client.authorized
                      ? Icons.check_circle
                      : Icons.hourglass_empty,
                  color: client.authorized
                      ? const Color(0xFF66BB6A)
                      : const Color(0xFFFFB74D),
                ),
                title: Text(client.deviceName),
                subtitle: Text(
                  client.authorized
                      ? 'rola: ${MusicianRole.displayName(client.role)}'
                      : 'czeka na autoryzację hasłem',
                ),
              ),
          const SizedBox(height: 8.0),
        ],
      ),
    );
  }
}

/// mDNS service label kept in one place for the UI copy.
const String _bandsyncLabel = '_bandsync._tcp';

// ---------------------------------------------------------------------------
// Client mode
// ---------------------------------------------------------------------------

class _ClientModeSection extends ConsumerWidget {
  const _ClientModeSection({
    required this.hostController,
    required this.portController,
  });

  final TextEditingController hostController;
  final TextEditingController portController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientAsync = ref.watch(clientConnectionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Manual IP entry (fallback when mDNS multicast is blocked).
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Połączenie ręczne (IP:port)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12.0),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: hostController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Adres IP',
                          hintText: '192.168.1.10',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: TextField(
                        controller: portController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Port'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12.0),
                clientAsync.maybeWhen(
                  orElse: () => FilledButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.link),
                    label: const Text('Połącz'),
                  ),
                  data: (status) => FilledButton.icon(
                    onPressed: status.state == ClientConnectionState.connected
                        ? () => ref
                              .read(clientConnectionProvider.notifier)
                              .disconnect()
                        : () => _connectManually(context, ref),
                    icon: Icon(
                      status.state == ClientConnectionState.connected
                          ? Icons.link_off
                          : Icons.link,
                    ),
                    label: Text(
                      status.state == ClientConnectionState.connected
                          ? 'Rozłącz'
                          : 'Połącz',
                    ),
                  ),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16.0),
        // Saved master configurations: one tap reconnects.
        const _SavedServersCard(),
        const SizedBox(height: 16.0),
        // Connection status.
        clientAsync.maybeWhen(
          orElse: () => const SizedBox.shrink(),
          data: (status) => _ClientStatusCard(status: status),
        ),
        clientAsync.maybeWhen(
          orElse: () => const SizedBox.shrink(),
          data: (status) => _ClientLiveAndSyncPanel(status: status),
        ),
        const _SyncConflictsBanner(),
        const SizedBox(height: 16.0),
        // mDNS discovery results.
        Text(
          'Wykryte serwery (mDNS $_bandsyncLabel)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8.0),
        clientAsync.maybeWhen(
          orElse: () => const SizedBox.shrink(),
          data: (status) => _DiscoveredServersCard(status: status),
        ),
      ],
    );
  }

  Future<void> _connectManually(BuildContext context, WidgetRef ref) async {
    final host = hostController.text.trim();
    final port = int.tryParse(portController.text.trim());
    if (host.isEmpty || port == null) return;
    await ref
        .read(clientConnectionProvider.notifier)
        .connectToServer(host: host, port: port);
    // Surface connection failures explicitly instead of staying silent.
    final status = ref.read(clientConnectionProvider).value;
    if (status != null &&
        status.state == ClientConnectionState.error &&
        status.errorMessage != null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(status.errorMessage!)));
    }
  }
}

/// Live status of the client connection.
class _ClientStatusCard extends StatelessWidget {
  const _ClientStatusCard({required this.status});

  final ClientStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (status.state) {
      ClientConnectionState.disconnected => (
        Icons.wifi_off,
        const Color(0xFFC4C4C4),
        'Rozłączono',
      ),
      ClientConnectionState.connecting => (
        Icons.sync,
        const Color(0xFFFFB74D),
        'Łączenie…',
      ),
      ClientConnectionState.awaitingPassword => (
        Icons.password,
        const Color(0xFFFFB74D),
        'Oczekiwanie na hasło sesji…',
      ),
      ClientConnectionState.connected => (
        Icons.wifi,
        const Color(0xFF66BB6A),
        'Połączono${status.serverName == null ? '' : ': ${status.serverName}'}',
      ),
      ClientConnectionState.error => (
        Icons.error_outline,
        const Color(0xFFEF5350),
        status.errorMessage ?? 'Błąd połączenia',
      ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(label),
        subtitle: status.host == null
            ? null
            : Text('${status.host}:${status.port}'),
      ),
    );
  }
}

/// Follow-live switch plus the manual "sync database now" action shown for
/// a connected client.
class _ClientLiveAndSyncPanel extends ConsumerWidget {
  const _ClientLiveAndSyncPanel({required this.status});

  final ClientStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8.0),
          value: status.followLive,
          onChanged: (value) =>
              ref.read(clientConnectionProvider.notifier).setFollowLive(value),
          title: const Text('Śledź lidera na żywo (Live)'),
          subtitle: const Text(
            'Automatycznie otwiera utwór i przesuwa slajdy '
            'wysyłane przez serwer Master.',
          ),
        ),
        if (status.isConnected)
          Padding(
            padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 0.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.tonalIcon(
                  onPressed: status.syncState == SyncState.inProgress
                      ? null
                      : () => ref
                            .read(clientConnectionProvider.notifier)
                            .syncDatabaseNow(),
                  icon: status.syncState == SyncState.inProgress
                      ? const SizedBox(
                          width: 18.0,
                          height: 18.0,
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        )
                      : const Icon(Icons.sync),
                  label: const Text('Synchronizuj bazę teraz'),
                ),
                if (status.syncState == SyncState.inProgress)
                  const Padding(
                    padding: EdgeInsets.only(top: 8.0),
                    child: Text(
                      'Trwa synchronizacja bazy z serwerem…',
                      style: TextStyle(color: Color(0xFFC4C4C4)),
                    ),
                  ),
                if (status.syncState == SyncState.success &&
                    status.lastSyncSummary != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      'Ostatnia synchronizacja: ${status.lastSyncSummary}'
                      '${status.lastSyncAt == null ? '' : ' • ${_formatSyncTime(status.lastSyncAt!)}'}',
                      style: const TextStyle(color: Color(0xFF66BB6A)),
                    ),
                  ),
                if (status.syncState == SyncState.error &&
                    status.lastSyncError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      status.lastSyncError!,
                      style: const TextStyle(color: Color(0xFFEF5350)),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Banner offering the sync-conflict diff screen; rendered whenever the
/// sync produced unresolved song conflicts.
class _SyncConflictsBanner extends ConsumerWidget {
  const _SyncConflictsBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(syncConflictsProvider);
    if (conflicts.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: Card(
        margin: EdgeInsets.zero,
        color: const Color(0x33FFB74D),
        child: ListTile(
          leading: const Icon(Icons.sync_problem, color: Color(0xFFFFB74D)),
          title: Text(
            'Wykryto konflikty edycji (${conflicts.length}) — Rozwiąż',
          ),
          subtitle: const Text(
            'Te same utwory były zmieniane na dwóch urządzeniach. '
            'Porównaj wersje i wybierz, którą zachować.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/network/conflicts'),
        ),
      ),
    );
  }
}

/// `HH:mm` rendering of a sync timestamp.
String _formatSyncTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Live song row of the master running card with the song title.
class _MasterLiveRow extends ConsumerWidget {
  const _MasterLiveRow({required this.songId, required this.slideIndex});

  final String? songId;
  final int? slideIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (songId == null) return const SizedBox.shrink();
    final songAsync = ref.watch(songByIdProvider(songId!));

    return ListTile(
      dense: true,
      leading: const Icon(Icons.music_note),
      title: Text(
        'Na żywo: ${songAsync.value?.title ?? songId}'
        '${slideIndex == null ? '' : ' • slajd ${slideIndex! + 1}'}',
      ),
    );
  }
}

/// Card of saved master configurations (history): one tap reconnects to the
/// server, the trash icon removes a single entry.
class _SavedServersCard extends ConsumerWidget {
  const _SavedServersCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serversAsync = ref.watch(savedServersProvider);

    return serversAsync.maybeWhen(
      orElse: () => const SizedBox.shrink(),
      data: (servers) {
        if (servers.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Zapisane serwery',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8.0),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final server in servers)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.history),
                      title: Text(server.name),
                      subtitle: Text(server.endpoint),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Usuń zapisany adres',
                        onPressed: () => ref
                            .read(savedServersProvider.notifier)
                            .forget(host: server.host, port: server.port),
                      ),
                      onTap: () => ref
                          .read(clientConnectionProvider.notifier)
                          .connectToServer(
                            host: server.host,
                            port: server.port,
                            serverName: server.name,
                          ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// List of servers discovered through mDNS; tapping one connects to it.
class _DiscoveredServersCard extends ConsumerWidget {
  const _DiscoveredServersCard({required this.status});

  final ClientStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!status.discoveryActive) {
      // While connected the scan is stopped on purpose, so the UI does not
      // suggest that searching is still in progress.
      final connected = status.isConnected;
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.search_off),
                  const SizedBox(width: 12.0),
                  Expanded(
                    child: Text(
                      connected
                          ? 'Połączono — skanowanie zatrzymane'
                          : 'Skanowanie nieaktywne',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8.0),
              OutlinedButton.icon(
                onPressed: () => ref
                    .read(clientConnectionProvider.notifier)
                    .startDiscovery(),
                icon: const Icon(Icons.search),
                label: const Text('Skanuj ponownie'),
              ),
            ],
          ),
        ),
      );
    }
    if (status.discoveredServers.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: const SizedBox(
            width: 24.0,
            height: 24.0,
            child: CircularProgressIndicator(strokeWidth: 2.0),
          ),
          title: const Text('Szukanie serwerów w sieci Wi-Fi…'),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (final server in status.discoveredServers)
            ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: Text(server.name),
              subtitle: Text(server.endpoint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => ref
                  .read(clientConnectionProvider.notifier)
                  .connectToServer(
                    host: server.host,
                    port: server.port,
                    serverName: server.name,
                  ),
            ),
        ],
      ),
    );
  }
}
