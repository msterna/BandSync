import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_note_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/musician_profiles/domain/use_cases/musician_profile_use_cases.dart';
import 'package:app_projekt/features/network/data/client_connection_service.dart';
import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/data/network_message.dart';
import 'package:app_projekt/features/network/data/network_token_store.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/domain/entities/team_note_entry.dart';
import 'package:app_projekt/features/network/presentation/providers/team_notes_provider.dart';

/// Working mode selected on the network screen.
enum NetworkMode {
  /// Offline: no server, no client.
  solo,

  /// This device hosts the band session.
  master,

  /// This device connects to a master session.
  client,
}

/// Server discovered through mDNS (or the discovery stream).
class DiscoveredServer {
  const DiscoveredServer({
    required this.name,
    required this.host,
    required this.port,
  });

  final String name;
  final String host;
  final int port;

  String get endpoint => '$host:$port';
}

/// Connection lifecycle of the client.
enum ClientConnectionState {
  disconnected,
  connecting,

  /// The connection broke unexpectedly (no manual "Rozłącz") and the client
  /// is automatically retrying with its stored session token, up to the grace
  /// timeout counted from the last contact with the master.
  reconnecting,

  awaitingPassword,
  connected,
  error,
}

/// A musician profile the master matched to this client's active profile
/// (same name and role, different `profileId`). While set, the client UI
/// asks whether to merge into the existing profile or keep the new one.
class PendingProfileMatch {
  const PendingProfileMatch({
    required this.sourceProfileId,
    required this.matchedProfileId,
    required this.name,
    required this.role,
  });

  /// Id of this device's local profile the master matched — kept out of the
  /// sync uploads while the merge decision is pending.
  final String sourceProfileId;

  /// Id of the master's existing profile to merge into.
  final String matchedProfileId;
  final String name;
  final String role;
}

/// Full client status rendered by the network screen.
class ClientStatus {
  const ClientStatus({
    this.discoveryActive = false,
    this.discoveredServers = const [],
    this.state = ClientConnectionState.disconnected,
    this.host,
    this.port,
    this.serverName,
    this.errorMessage,
    this.liveSongId,
    this.liveSlideIndex,
    this.liveSongEventId = 0,
    this.followLive = true,
    this.syncState = SyncState.idle,
    this.lastSyncSummary,
    this.lastSyncAt,
    this.lastSyncError,
    this.syncQueueMessage,
    this.pendingProfileMatch,
    this.initialSyncCompleted = false,
  });

  final bool discoveryActive;
  final List<DiscoveredServer> discoveredServers;
  final ClientConnectionState state;
  final String? host;
  final int? port;
  final String? serverName;
  final String? errorMessage;

  /// Song currently displayed by the master in live mode.
  final String? liveSongId;
  final int? liveSlideIndex;

  /// Monotonic counter bumped on every `live_song_changed` message. The app
  /// root treats a song change as a one-shot event keyed by this id, so
  /// widget rebuilds or slide updates never re-navigate the client.
  final int liveSongEventId;

  /// Whether the client automatically follows the master's live song/slide.
  final bool followLive;

  /// Progress of the latest two-way database sync.
  final SyncState syncState;
  final String? lastSyncSummary;
  final DateTime? lastSyncAt;
  final String? lastSyncError;

  /// Status shown while the master serializes syncs: the client's `sync_request`
  /// is waiting in the FIFO queue behind another device (message from the
  /// `sync_queued` status, e.g. "Oczekiwanie na zakończenie synchronizacji
  /// urządzenia: …"); `null` when the client is not queued.
  final String? syncQueueMessage;

  /// Profile match reported by the master for the currently connected
  /// server, awaiting the user's merge decision; `null` once answered or
  /// when no match exists.
  final PendingProfileMatch? pendingProfileMatch;

  /// `true` once the initial two-way database sync of this connection
  /// completed: only then do song edits/deletes leave the device as
  /// `live_song_*` messages instead of waiting for the next full sync round.
  final bool initialSyncCompleted;

  bool get isConnected => state == ClientConnectionState.connected;

  ClientStatus copyWith({
    bool? discoveryActive,
    List<DiscoveredServer>? discoveredServers,
    ClientConnectionState? state,
    String? host,
    int? port,
    String? serverName,
    String? errorMessage,
    String? liveSongId,
    int? liveSlideIndex,
    int? liveSongEventId,
    bool? followLive,
    SyncState? syncState,
    String? lastSyncSummary,
    DateTime? lastSyncAt,
    String? lastSyncError,
    String? syncQueueMessage,
    PendingProfileMatch? pendingProfileMatch,
    bool? initialSyncCompleted,
    bool clearConnection = false,
    bool clearLiveSlideIndex = false,
    bool clearProfileMatch = false,
    bool clearSyncQueueMessage = false,
  }) {
    return ClientStatus(
      discoveryActive: discoveryActive ?? this.discoveryActive,
      discoveredServers: discoveredServers ?? this.discoveredServers,
      state: state ?? this.state,
      host: clearConnection ? null : (host ?? this.host),
      port: clearConnection ? null : (port ?? this.port),
      serverName: clearConnection ? null : (serverName ?? this.serverName),
      errorMessage: errorMessage,
      liveSongId: liveSongId ?? this.liveSongId,
      liveSlideIndex: clearLiveSlideIndex
          ? null
          : (liveSlideIndex ?? this.liveSlideIndex),
      liveSongEventId: liveSongEventId ?? this.liveSongEventId,
      followLive: followLive ?? this.followLive,
      syncState: syncState ?? this.syncState,
      lastSyncSummary: lastSyncSummary ?? this.lastSyncSummary,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastSyncError: lastSyncError,
      syncQueueMessage: clearSyncQueueMessage
          ? null
          : (syncQueueMessage ?? this.syncQueueMessage),
      pendingProfileMatch: clearProfileMatch
          ? null
          : (pendingProfileMatch ?? this.pendingProfileMatch),
      initialSyncCompleted: initialSyncCompleted ?? this.initialSyncCompleted,
    );
  }
}

/// Full master status rendered by the network screen.
class MasterServerStatus {
  const MasterServerStatus({
    this.isRunning = false,
    this.port,
    this.localAddresses = const [],
    this.mdnsActive = false,
    this.sessionName = masterSessionFallbackName,
    this.clients = const [],
    this.currentSongId,
    this.currentSlideIndex,
  });

  final bool isRunning;
  final int? port;
  final List<String> localAddresses;
  final bool mdnsActive;
  final String sessionName;
  final List<ConnectedClient> clients;
  final String? currentSongId;
  final int? currentSlideIndex;

  int get authorizedClientCount =>
      clients.where((client) => client.authorized).length;
}

/// Fire-and-forget helper: swallows async failures of best-effort network
/// operations (the error state is rendered by the affected notifier).
void unawaitedGuarded(Future<void> future) {
  unawaited(future.catchError((_) {}));
}

/// Invalid session password entered by the user (4-6 characters).
class NetworkPasswordException implements Exception {
  const NetworkPasswordException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Validates the master session password: 4-6 characters.
void validateSessionPassword(String password) {
  if (password.length < 4 || password.length > 6) {
    throw const NetworkPasswordException(
      'Hasło sesji musi mieć od 4 do 6 znaków.',
    );
  }
}

/// Collects non-loopback IPv4 addresses of this device so the master screen
/// can show addresses the user can type manually when mDNS is blocked.
Future<List<String>> _collectLocalIpv4Addresses() async {
  final addresses = <String>[];
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!addresses.contains(address.address)) {
          addresses.add(address.address);
        }
      }
    }
  } catch (_) {
    // Network interface enumeration can fail in restricted sandboxes.
  }
  return addresses;
}

/// Progress of the two-way database sync with the master.
enum SyncState { idle, inProgress, success, error }

// ---------------------------------------------------------------------------
// Mode (persisted in SharedPreferences)
// ---------------------------------------------------------------------------

/// Persisted network working mode: solo / master / client.
class NetworkModeNotifier extends AsyncNotifier<NetworkMode> {
  static const String _prefsKey = 'network_mode';

  @override
  Future<NetworkMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    return NetworkMode.values.firstWhere(
      (mode) => mode.name == stored,
      orElse: () => NetworkMode.solo,
    );
  }

  Future<void> setMode(NetworkMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, mode.name);
    state = AsyncValue.data(mode);
  }
}

final networkModeProvider =
    AsyncNotifierProvider<NetworkModeNotifier, NetworkMode>(
      NetworkModeNotifier.new,
    );

// ---------------------------------------------------------------------------
// Master server
// ---------------------------------------------------------------------------

/// Fallback master session name used when the device has no saved name and
/// the active profile carries none either.
const String masterSessionFallbackName = 'BandSync Master';

/// Default session name proposed on a device without a saved master name:
/// `BandSync <NazwaProfilu>` from the active profile, falling back to
/// [masterSessionFallbackName] when the profile is missing or unnamed.
String defaultMasterSessionName(String? profileName) {
  final name = profileName?.trim() ?? '';
  return name.isEmpty ? masterSessionFallbackName : 'BandSync $name';
}

/// Persisted defaults of the master session (session name + password) so a
/// returning user starts the server with one tap. Both values stay editable
/// on the network screen; starting the server updates them again.
class MasterSessionDefaults {
  const MasterSessionDefaults({this.name, this.password});

  final String? name;
  final String? password;
}

class MasterSessionDefaultsNotifier extends AsyncNotifier<MasterSessionDefaults> {
  static const String _nameKey = 'master_session_name';
  static const String _passwordKey = 'master_session_password';

  @override
  Future<MasterSessionDefaults> build() async {
    final prefs = await SharedPreferences.getInstance();
    return MasterSessionDefaults(
      name: prefs.getString(_nameKey),
      password: prefs.getString(_passwordKey),
    );
  }

  /// Persists the defaults used for a (re)start of the server.
  Future<void> save({required String name, required String password}) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_nameKey, name),
      prefs.setString(_passwordKey, password),
    ]);
    state = AsyncValue.data(MasterSessionDefaults(name: name, password: password));
  }
}

final masterSessionDefaultsProvider = AsyncNotifierProvider<
  MasterSessionDefaultsNotifier,
  MasterSessionDefaults
>(MasterSessionDefaultsNotifier.new);

/// Runs the local HTTP/WebSocket master server, broadcasts the `_bandsync._tcp`
/// mDNS service and tracks connected client devices.
class MasterServerNotifier extends AsyncNotifier<MasterServerStatus> {
  final MasterServerService _service = MasterServerService();
  BonsoirBroadcast? _broadcast;
  String _sessionName = masterSessionFallbackName;

  @override
  Future<MasterServerStatus> build() async {
    _service.onStatusChanged = _emitStatus;
    // The master's own "Notatki zespołu" card renders the same aggregation
    // it broadcasts to clients.
    _service.onTeamNotesChanged = (songId, notes) => ref
        .read(teamNotesProvider.notifier)
        .setForSong(songId, notes);
    // Answer `sync_request` messages with a full database snapshot built
    // from the local Drift database, and merge any snapshot attached by a
    // client into this device's database before answering. The merge result
    // (including per-layer conflicts) is parked until the client's `sync_ack`
    // carries its decisions, which the applier below writes into the database.
    _service.configureSync(
      builder: () async =>
          DatabaseSyncService(ref.read(appDatabaseProvider)).buildSnapshot(),
      merger: (snapshot, {protectedProfileId}) async => DatabaseSyncService(
        ref.read(appDatabaseProvider),
      ).mergeRemoteSnapshot(snapshot, protectedProfileId: protectedProfileId),
      resolutionApplier: (conflicts, resolutions, protectedProfileId) async {
        await DatabaseSyncService(
          ref.read(appDatabaseProvider),
        ).applyClientResolutions(
          conflicts,
          resolutions,
          protectedProfileId: protectedProfileId,
        );
      },
      // A client's mid-session song edit is written straight into this
      // device's database (one transaction, no conflict round, no sync
      // lock); this device's active profile keeps its own notes from being
      // overwritten by the package.
      liveUpsertApplier:
          ({required song, required notes, originProfileId}) async {
            final activeProfile =
                ref.read(activeMusicianProfileProvider).value;
            await DatabaseSyncService(
              ref.read(appDatabaseProvider),
            ).applyLiveSongUpsert(
              song,
              notes: notes,
              originProfileId: originProfileId,
              protectedProfileId: activeProfile?.profileId,
            );
          },
      liveDeleteApplier: (songIds) async {
        await DatabaseSyncService(
          ref.read(appDatabaseProvider),
        ).applyLiveSongDelete(songIds);
      },
    );
    // The master screen can show that a sync round is in flight.
    _service.onSyncQueueChanged = _emitStatus;
    // Answer `profile_match` hints: look up a local profile with the same
    // name and role (case-insensitive) as the connecting client's active
    // profile, under a different `profileId`.
    _service.profileMatcher =
        ({required String profileId, required String name, required String role}) async {
          return findMatchingMasterProfile(
            ref.read(appDatabaseProvider),
            profileId: profileId,
            name: name,
            role: role,
          );
        };
    ref.onDispose(() async {
      await _stopBroadcast();
      await _service.stop();
    });
    return const MasterServerStatus();
  }

  void _emitStatus() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(
      MasterServerStatus(
        isRunning: _service.isRunning,
        port: _service.port,
        localAddresses: current.localAddresses,
        mdnsActive: _broadcast != null,
        sessionName: _service.sessionName,
        clients: _service.clients,
        currentSongId: _service.currentSongId,
        currentSlideIndex: _service.currentSlideIndex,
      ),
    );
  }

  /// Starts the server with [password] (4-6 chars) and announces it via mDNS.
  /// The confirmed name and password become the persisted defaults, so the
  /// next start is a single tap with pre-filled fields.
  Future<void> start({required String password, String? sessionName}) async {
    validateSessionPassword(password);
    state = const AsyncValue.loading();
    try {
      _sessionName = (sessionName?.trim().isNotEmpty ?? false)
          ? sessionName!.trim()
          : masterSessionFallbackName;
      await ref
          .read(masterSessionDefaultsProvider.notifier)
          .save(name: _sessionName, password: password);
      final port = await _service.start(
        password: password,
        sessionName: _sessionName,
      );
      final addresses = await _collectLocalIpv4Addresses();
      await _startBroadcast(port);
      state = AsyncValue.data(
        MasterServerStatus(
          isRunning: true,
          port: port,
          localAddresses: addresses,
          mdnsActive: _broadcast != null,
          sessionName: _sessionName,
          clients: _service.clients,
        ),
      );
    } catch (error, stack) {
      state = AsyncValue.error(error, stack);
    }
  }

  Future<void> stop() async {
    await _stopBroadcast();
    await _service.stop();
    // The session is over: no stale team notes may leak into the next one.
    ref.read(teamNotesProvider.notifier).clearAll();
    state = AsyncValue.data(MasterServerStatus(sessionName: _sessionName));
  }

  /// Records this device's own note for [songId] in the master aggregation
  /// (re-broadcast to every connected client). No-op when the server is not
  /// running.
  void recordOwnNote({
    required String songId,
    required String profileId,
    required String name,
    required String role,
    required String note,
  }) {
    if (!_service.isRunning) return;
    _service.recordLocalNoteUpdate(
      songId: songId,
      profileId: profileId,
      name: name,
      role: role,
      note: note,
    );
  }

  /// Called by the app root on `AppLifecycleState.resumed`: verifies that the
  /// server socket and the mDNS broadcast survived the sleep. When the OS
  /// closed the listening socket, the server is re-bound on the same port
  /// with the same password and session (issued tokens are preserved, so
  /// clients reconnect silently with their stored token); when the mDNS
  /// broadcast is gone, it is restarted. No user action is needed.
  Future<void> onAppResumed() async {
    final status = state.value;
    if (status == null || !status.isRunning) return;
    final port = status.port;
    if (port == null) return;

    // 1. Socket check: a TCP probe to the local port fails when the OS
    //    closed the listening socket during sleep.
    final alive = await _service.isSocketAlive();
    if (!alive) {
      try {
        final reboundPort = await _service.rebind(port: port);
        state = AsyncValue.data(
          MasterServerStatus(
            isRunning: true,
            port: reboundPort,
            localAddresses: status.localAddresses,
            mdnsActive: _broadcast != null,
            sessionName: _service.sessionName,
            clients: _service.clients,
          ),
        );
      } catch (_) {
        // Rebinding failed (all ports busy): keep the last known status;
        // clients will simply not find the master until it is restarted.
      }
    }

    // 2. mDNS check: a broadcast the OS tore down is gone from our side
    //    (null); restart it so clients can rediscover the master. A live but
    //    stale broadcast cannot be detected reliably — clients still reach
    //    the master through their saved IP:port.
    if (_broadcast == null) {
      await _startBroadcast(port);
      state = AsyncValue.data(
        MasterServerStatus(
          isRunning: _service.isRunning,
          port: _service.port,
          localAddresses: status.localAddresses,
          mdnsActive: _broadcast != null,
          sessionName: _service.sessionName,
          clients: _service.clients,
        ),
      );
    }
  }

  /// Pushes the master's current live song/slide to all connected clients.
  /// The master hosting the server does not follow itself, so broadcasting
  /// here is safe. Used when a new client authorizes, so it immediately
  /// catches up with the song already on screen.
  void broadcastCurrentLiveState() {
    final songId = _service.currentSongId;
    if (!_service.isRunning || songId == null) return;
    _service.broadcastLiveMessage(
      NetworkMessage(
        type: NetworkMessageType.liveSongChanged,
        payload: {'songId': songId},
      ),
    );
    final slideIndex = _service.currentSlideIndex;
    if (slideIndex != null) {
      _service.broadcastLiveMessage(
        NetworkMessage(
          type: NetworkMessageType.liveSlideChanged,
          payload: {'songId': songId, 'slideIndex': slideIndex},
        ),
      );
    }
  }

  /// Master-side manual trigger of the database exchange: answers every
  /// connected client's `sync_request` with a fresh snapshot. The clients
  /// merge it into their own databases.
  Future<void> requestMasterSync() async {
    if (!_service.isRunning) return;
    final snapshot = await DatabaseSyncService(ref.read(appDatabaseProvider))
        .buildSnapshot();
    _service.broadcastSyncPayload(snapshot);
  }

  /// Pushes the song currently opened on this device (the device hosting the
  /// master server) to every connected client and records it as the live
  /// state, so clients connecting later catch up. Also publishes this
  /// device's own note for the song into the team-notes aggregation, so the
  /// band sees it on their "Notatki zespołu" cards.
  Future<void> publishLiveSong(String songId) async {
    if (!_service.isRunning) return;
    _service.setCurrentLiveSong(songId);
    _service.broadcastLiveMessage(
      NetworkMessage(
        type: NetworkMessageType.liveSongChanged,
        payload: {'songId': songId},
      ),
    );
    await ref.read(noteUpdatePublisherProvider.notifier).publishOwnNote(songId);
  }

  /// Pushes the live slide index to every connected client and records it as
  /// the live state, so clients connecting later catch up.
  void publishLiveSlide(String songId, int slideIndex) {
    if (!_service.isRunning) return;
    _service.setCurrentLiveSlide(slideIndex);
    _service.broadcastLiveMessage(
      NetworkMessage(
        type: NetworkMessageType.liveSlideChanged,
        payload: {'songId': songId, 'slideIndex': slideIndex},
      ),
    );
  }

  /// Relays a `live_song_upsert` package to every connected client and
  /// refreshes the song's team notes there. The change is already in this
  /// device's database (the save wrote it), so this only spreads it. No-op
  /// when the server is not running.
  void publishLiveSongUpsert(
    SyncSongBundle song,
    List<SyncNoteBundle> notes, {
    String? originProfileId,
  }) {
    if (!_service.isRunning) return;
    _service.broadcastLiveMessage(
      NetworkMessage(
        type: NetworkMessageType.liveSongUpsert,
        payload: {
          'song': song.toJson(),
          'notes': notes.map((note) => note.toJson()).toList(),
          'originProfileId': ?originProfileId,
        },
      ),
    );
    _service.broadcastTeamNotes(song.id);
  }

  /// Relays a `live_song_delete` to every connected client and drops the
  /// deleted songs from the team-notes aggregation. No-op when the server is
  /// not running.
  void publishLiveSongDelete(List<String> songIds) {
    if (!_service.isRunning || songIds.isEmpty) return;
    _service.broadcastLiveMessage(
      NetworkMessage(
        type: NetworkMessageType.liveSongDelete,
        payload: {'songIds': songIds},
      ),
    );
    for (final songId in songIds) {
      _service.dropTeamNotesForSong(songId);
    }
  }

  Future<void> _startBroadcast(int port) async {
    try {
      final broadcast = BonsoirBroadcast(
        service: BonsoirService(
          name: _sessionName,
          type: bandsyncServiceType,
          port: port,
          attributes: {'name': _sessionName, 'port': '$port'},
        ),
      );
      await broadcast.initialize();
      await broadcast.start();
      _broadcast = broadcast;
    } catch (_) {
      // mDNS unavailable (permission, sandbox): manual IP entry still works.
      _broadcast = null;
    }
  }

  Future<void> _stopBroadcast() async {
    final broadcast = _broadcast;
    _broadcast = null;
    if (broadcast == null) return;
    try {
      await broadcast.stop();
    } catch (_) {
      // Ignore: the service may already be gone.
    }
  }
}

final masterServerProvider =
    AsyncNotifierProvider<MasterServerNotifier, MasterServerStatus>(
      MasterServerNotifier.new,
    );

// ---------------------------------------------------------------------------
// Client connection
// ---------------------------------------------------------------------------

/// Scans the local network for `_bandsync._tcp` masters via mDNS and manages
/// the WebSocket connection, including password authentication and persistent
/// session tokens.
class ClientConnectionNotifier extends AsyncNotifier<ClientStatus> {
  /// [reconnectWindow] is how long the client keeps auto-reconnecting after
  /// an unexpected break, counted from the last contact with the master; it
  /// defaults to [connectionGraceTimeout] and is injectable so tests can use
  /// short windows.
  ClientConnectionNotifier({Duration? reconnectWindow})
    : _reconnectWindow = reconnectWindow ?? connectionGraceTimeout;

  final ClientConnectionService _service = ClientConnectionService();
  BonsoirDiscovery? _discovery;
  final Map<String, DiscoveredServer> _discoveredServers = {};
  Completer<NetworkMessage>? _pendingAuth;

  final Duration _reconnectWindow;

  /// Set when the user explicitly chose "Rozłącz": suppresses auto-reconnect
  /// and heartbeat for this session.
  bool _manualDisconnect = false;

  /// `true` once a connection reached an authenticated session: only then an
  /// unexpected break is worth auto-reconnecting (a connection that never
  /// authenticated has no session to resume).
  bool _hasActiveSession = false;

  /// Time of the last message received from the master (any type, `pong`
  /// included); anchors the auto-reconnect deadline.
  DateTime? _lastContactAt;

  /// `true` while the auto-reconnect loop is running.
  bool _autoReconnectActive = false;

  /// Deadline of the auto-reconnect loop: last contact + [reconnectWindow].
  DateTime? _reconnectDeadline;

  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  /// Completed when the `pong` to a wake-up verification ping arrives.
  Completer<void>? _pendingPong;
  /// Correlation id of the `auth_request` in flight; the master echoes it in
  /// the `auth_response` so an answer to an earlier request can never
  /// complete a newer one (the master greets with an uncorrelated
  /// `password_required` right after the upgrade, before any request).
  String? _pendingAuthRequestId;
  ClientConnectionState _state = ClientConnectionState.disconnected;
  String? _host;
  int? _port;
  String? _serverName;
  String? _errorMessage;
  bool _followLive = true;
  SyncState _syncState = SyncState.idle;
  String? _lastSyncSummary;
  DateTime? _lastSyncAt;
  String? _lastSyncError;

  /// Connection id the master assigned to this session (carried by its
  /// `auth_response`): a `live_song_*` relay stamped with it originates from
  /// this very device and is ignored (echo protection).
  String? _ownClientId;

  /// `true` once the initial two-way sync after this connection's
  /// authentication completed ([syncDatabaseNow] succeeded): only then do
  /// song edits/deletes leave this device as `live_song_*` messages instead
  /// of waiting for the next full sync round.
  bool _initialSyncCompleted = false;

  /// Status text shown while this client waits in the master's FIFO sync
  /// queue (set from the `sync_queued` message, cleared when the round trip
  /// finishes or the connection drops).
  String? _syncQueueMessage;
  PendingProfileMatch? _pendingProfileMatch;

  /// Per-connection profile-match verdict gate: completed when the master
  /// has delivered its single verdict (`profile_match` or
  /// `profile_match_clear`) for the announced profile, or when the
  /// connection is torn down. `null` when the gate is not armed (the
  /// client has no active profile, so nothing needs protecting).
  Completer<void>? _profileMatchVerdict;

  @override
  Future<ClientStatus> build() async {
    ref.onDispose(() async {
      _manualDisconnect = true; // never auto-reconnect after disposal
      _stopHeartbeat();
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      await stopDiscovery();
      await _service.disconnect();
      _pendingAuth?.completeError(StateError('Połączenie klienta zakończone'));
      _pendingAuthRequestId = null;
    });
    return _buildStatus();
  }

  ClientStatus _buildStatus() {
    return ClientStatus(
      discoveryActive: _discovery != null,
      discoveredServers: _discoveredServers.values.toList()
        ..sort((a, b) => a.name.compareTo(b.name)),
      state: _state,
      host: _host,
      port: _port,
      serverName: _serverName,
      errorMessage: _errorMessage,
      followLive: _followLive,
      syncState: _syncState,
      lastSyncSummary: _lastSyncSummary,
      lastSyncAt: _lastSyncAt,
      lastSyncError: _lastSyncError,
      syncQueueMessage: _syncQueueMessage,
      pendingProfileMatch: _pendingProfileMatch,
      initialSyncCompleted: _initialSyncCompleted,
    );
  }

  void _emit() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(_buildStatus());
  }

  // -- mDNS discovery -------------------------------------------------------

  /// Starts scanning the local network for BandSync masters.
  Future<void> startDiscovery() async {
    if (_discovery != null) return;
    try {
      final discovery = BonsoirDiscovery(type: bandsyncServiceType);
      // `eventStream` is null until initialize() has run, so the listener
      // must be attached after initialization and before start().
      await discovery.initialize();
      _discovery = discovery;
      discovery.eventStream?.listen(_handleDiscoveryEvent);
      await discovery.start();
      _emit();
    } catch (_) {
      _discovery = null;
      _emit();
    }
  }

  /// Stops the mDNS scan.
  Future<void> stopDiscovery() async {
    final discovery = _discovery;
    _discovery = null;
    if (discovery == null) return;
    try {
      await discovery.stop();
    } catch (_) {
      // Ignore: discovery may already be stopped.
    }
    _emit();
  }

  void _handleDiscoveryEvent(BonsoirDiscoveryEvent event) {
    final service = event.service;
    if (service == null) return;
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent():
        // bonsoir 7.x: a freshly found service carries no IP yet, so ask the
        // resolver to update it; the server lands on the list only after the
        // `resolved` (or `updated`) event below.
        unawaitedGuarded(_resolveService(service));
      case BonsoirDiscoveryServiceResolvedEvent():
      case BonsoirDiscoveryServiceUpdatedEvent():
        final host = _preferredHost(service);
        if (host == null) return;
        final server = DiscoveredServer(
          name: service.name,
          host: host,
          port: service.port,
        );
        _discoveredServers[_serverKey(service.name, service.port)] = server;
        // The master we are reconnecting to reappeared on the network: do
        // not wait for the next retry tick, try right away.
        if (_autoReconnectActive && _state == ClientConnectionState.reconnecting) {
          final targetHost = _host;
          final targetPort = _port;
          final targetName = _serverName;
          if (targetHost != null &&
              targetPort == server.port &&
              (server.host == targetHost ||
                  (targetName != null && server.name == targetName))) {
            _reconnectTimer?.cancel();
            unawaitedGuarded(_attemptReconnect());
          }
        }
      case BonsoirDiscoveryServiceLostEvent():
        _discoveredServers.remove(_serverKey(service.name, service.port));
      default:
        break;
    }
    _emit();
  }

  Future<void> _resolveService(BonsoirService service) async {
    final resolver = _discovery?.serviceResolver;
    if (resolver == null) return;
    try {
      await service.resolve(resolver);
    } catch (_) {
      // Platform without a resolver: fall back to manual IP entry.
    }
  }

  /// Picks the most connectable host of a resolved service: an IPv4 address
  /// (no ':') from the resolved list first, then the mDNS hostname (e.g.
  /// `Mac-Studio.local`). Link-local IPv6 addresses (`fe80::...%en0`) are
  /// skipped — they cannot be turned into a valid WebSocket URI.
  String? _preferredHost(BonsoirService service) {
    final addresses = <String>[...service.hostAddresses, ?service.hostAddress];
    for (final address in addresses) {
      if (address.contains(':')) continue;
      final normalized = _normalizeHost(address);
      if (normalized != null) return normalized;
    }
    final hostname = _normalizeHost(service.hostname);
    if (hostname != null && !hostname.contains(':')) return hostname;
    return null;
  }

  /// Strips a trailing dot (`mac.local.` -> `mac.local`) so `WebSocket.connect`
  /// and DNS resolution behave consistently.
  String? _normalizeHost(String? host) {
    if (host == null || host.isEmpty) return null;
    final normalized = host.endsWith('.')
        ? host.substring(0, host.length - 1)
        : host;
    return normalized.isEmpty ? null : normalized;
  }

  String _serverKey(String name, int port) => '$name#$port';

  // -- Connection ------------------------------------------------------------

  /// Connects to the master at [host]:[port]. Uses the stored session token
  /// when available; otherwise the server replies `password_required` and the
  /// UI should call [submitPassword]. A user-initiated connect always starts
  /// a fresh session: any in-flight auto-reconnect is cancelled.
  Future<void> connectToServer({
    required String host,
    required int port,
    String? serverName,
  }) async {
    _manualDisconnect = false;
    _stopAutoReconnect();
    // A fresh user-initiated connect has no prior session to resume.
    _hasActiveSession = false;
    _lastContactAt = null;
    await _prepareConnection(host: host, port: port, serverName: serverName);
    _state = ClientConnectionState.connecting;
    _emit();
    await _establishAndAuthenticate();
  }

  /// Resets the per-connection fields before a (re)connect attempt.
  Future<void> _prepareConnection({
    required String host,
    required int port,
    String? serverName,
  }) async {
    _host = host;
    _port = port;
    _serverName = serverName;
    _errorMessage = null;
    _syncState = SyncState.idle;
    _lastSyncError = null;
    _pendingProfileMatch = null;
    // A fresh (re)connect voids the previous connection's id and its
    // completed initial sync: both are re-established after authentication
    // and the first successful sync round of the new connection.
    _ownClientId = null;
    _initialSyncCompleted = false;
    final storedFollowLive = await _loadFollowLivePreference();
    _followLive = storedFollowLive ?? _followLive;
  }

  /// Opens the WebSocket, authenticates (stored token first) and applies the
  /// server's answer. Shared by user-initiated connects and auto-reconnect
  /// attempts: on failure it surfaces an error state for the former and keeps
  /// the reconnect loop alive for the latter.
  Future<void> _establishAndAuthenticate() async {
    final host = _host;
    final port = _port;
    if (host == null || port == null) return;
    try {
      final profile = ref.read(activeMusicianProfileProvider).value;
      final storedToken = await NetworkTokenStore.getServerToken(
        host: host,
        port: port,
      );
      // The master answers an announced profile with exactly one verdict
      // (`profile_match` or `profile_match_clear`); the first snapshot
      // upload of this connection waits for it so a local duplicate profile
      // can never reach the master ahead of the user's merge decision.
      _armProfileMatchVerdict(profile);

      await _service.connect(
        host: host,
        port: port,
        onMessage: _handleServerMessage,
        onDisconnected: _handleServerDisconnect,
      );

      final response = await _requestAuth(
        token: storedToken,
        deviceName: profile?.name ?? 'BandSync klient',
        role: _announcedRole(profile),
        profileId: profile?.profileId,
      );
      await _applyAuthResponse(response, host: host, port: port);
    } catch (error) {
      await _service.disconnect();
      _profileMatchVerdict = null;
      if (_autoReconnectActive) {
        // The master is still unreachable: stay in `reconnecting` and retry.
        _state = ClientConnectionState.reconnecting;
        _errorMessage = null;
        _emit();
        _scheduleReconnectAttempt(reconnectRetryInterval);
      } else {
        _state = ClientConnectionState.error;
        _errorMessage = 'Nie można połączyć się z serwerem: $error';
        _emit();
      }
    }
  }

  /// Sends the session [password] for the currently connecting server.
  Future<void> submitPassword(String password) async {
    if (!_service.isConnected) return;
    _state = ClientConnectionState.connecting;
    _errorMessage = null;
    _emit();
    final profile = ref.read(activeMusicianProfileProvider).value;
    _armProfileMatchVerdict(profile);
    try {
      final response = await _requestAuth(
        password: password,
        deviceName: profile?.name ?? 'BandSync klient',
        role: _announcedRole(profile),
        profileId: profile?.profileId,
      );
      await _applyAuthResponse(
        response,
        host: _host!,
        port: _port!,
        authPassword: password,
      );
    } catch (error) {
      _errorMessage = 'Autoryzacja nie powiodła się: $error';
      _state = ClientConnectionState.error;
      _emit();
    }
  }

  /// Canonical role announced in `auth_request`: the legacy role names
  /// stored in older databases are normalized (`MusicianRole.displayName`),
  /// so the master matches them against its own vocabulary; `?` marks a
  /// device without an active profile (the master skips profile matching).
  static String _announcedRole(MusicianProfileEntity? profile) {
    if (profile == null) return '?';
    return MusicianRole.displayName(profile.role);
  }

  /// Arms the per-connection profile-match verdict gate: the master sends
  /// exactly one verdict (`profile_match` or `profile_match_clear`) after a
  /// successful authentication of a connection that announced a
  /// [profileId], and [syncDatabaseNow] waits for it before uploading the
  /// local snapshot.
  void _armProfileMatchVerdict(MusicianProfileEntity? profile) {
    if (profile == null) {
      _profileMatchVerdict = null;
      return;
    }
    final pending = _profileMatchVerdict;
    if (pending == null || pending.isCompleted) {
      _profileMatchVerdict = Completer<void>();
    }
  }

  /// Releases the profile-match verdict gate; every release path
  /// (matched or clear verdict, disconnect) funnels through here.
  void _releaseProfileMatchVerdict() {
    final pending = _profileMatchVerdict;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  /// Closes the connection to the master (the user's explicit "Rozłącz"):
  /// stops the heartbeat and any auto-reconnect loop, forgets the session
  /// token so the next connect asks for the password again.
  Future<void> disconnect() async {
    _manualDisconnect = true;
    _stopAutoReconnect();
    _stopHeartbeat();
    final host = _host;
    final port = _port;
    await _service.disconnect();
    if (host != null && port != null) {
      await NetworkTokenStore.clearServerToken(host: host, port: port);
    }
    _state = ClientConnectionState.disconnected;
    _host = null;
    _port = null;
    _serverName = null;
    _hasActiveSession = false;
    _lastContactAt = null;
    _syncState = SyncState.idle;
    _pendingProfileMatch = null;
    _ownClientId = null;
    _initialSyncCompleted = false;
    // The session is over: the "Notatki zespołu" card goes back to its
    // offline state.
    ref.read(teamNotesProvider.notifier).clearAll();
    _releaseProfileMatchVerdict();
    _profileMatchVerdict = null;
    _emit();
  }

  /// Sends a live-song update to the master (relayed to other clients).
  void sendLiveSongChanged(String songId) {
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.liveSongChanged,
        payload: {'songId': songId},
      ),
    );
  }

  /// Sends a live-slide update to the master (relayed to other clients).
  void sendLiveSlideChanged(String songId, int slideIndex) {
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.liveSlideChanged,
        payload: {'songId': songId, 'slideIndex': slideIndex},
      ),
    );
  }

  /// Sends this device's note for [songId] to the master (`note_update`);
  /// the master aggregates it with the other participants' notes and
  /// re-broadcasts `team_notes` to everyone. A no-op when not connected.
  void sendNoteUpdate({
    required String songId,
    required String profileId,
    required String name,
    required String role,
    required String note,
  }) {
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.noteUpdate,
        payload: {
          'songId': songId,
          'profileId': profileId,
          'name': name,
          'role': role,
          'note': note,
        },
      ),
    );
  }

  /// Sends a `live_song_upsert` package to the master: it writes the song
  /// straight into its database (no conflict round) and relays the package
  /// to every other client. A no-op when not connected.
  void sendLiveSongUpsert(
    SyncSongBundle song,
    List<SyncNoteBundle> notes, {
    String? originProfileId,
  }) {
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.liveSongUpsert,
        payload: {
          'song': song.toJson(),
          'notes': notes.map((note) => note.toJson()).toList(),
          'originProfileId': ?originProfileId,
        },
      ),
    );
  }

  /// Sends a `live_song_delete` (the deleted [songIds]) to the master: it
  /// removes the songs and relays the deletion to every other client. A
  /// no-op when not connected or when nothing is selected.
  void sendLiveSongDelete(List<String> songIds) {
    if (songIds.isEmpty) return;
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.liveSongDelete,
        payload: {'songIds': songIds},
      ),
    );
  }

  /// Toggles whether the client automatically follows the master's live
  /// song/slide; the choice is persisted in SharedPreferences.
  Future<void> setFollowLive(bool enabled) async {
    _followLive = enabled;
    _emit();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_followLivePrefsKey, enabled);
  }

  static const String _followLivePrefsKey = 'network_follow_live';

  Future<bool?> _loadFollowLivePreference() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_followLivePrefsKey);
  }

  /// The song the master currently shows live, or `null` when disconnected,
  /// live following is off or no live song was received yet.
  String? effectiveLiveSongId() {
    final status = state.value;
    if (status == null || !status.isConnected || !status.followLive) {
      return null;
    }
    return status.liveSongId;
  }

  /// Live slide index of the master for [songId], or `null` when this device
  /// does not follow that song.
  int? liveSlideIndexFor(String songId) {
    if (effectiveLiveSongId() != songId) return null;
    return state.value?.liveSlideIndex;
  }

  /// Runs a two-way database sync: uploads the local snapshot with
  /// `sync_request`, merges the master's `sync_payload` snapshot into the
  /// local database and records unresolved conflicts in
  /// [syncConflictsProvider].
  Future<void> syncDatabaseNow() async {
    if (!_service.isConnected || _syncState == SyncState.inProgress) return;
    // The first snapshot upload of a connection waits for the master's
    // profile-match verdict (delivered right after authentication): until
    // the user answers the merge dialog — or a decision is already stored
    // for this server — the local profile may be a duplicate of a master
    // profile and must not be uploaded. A verdict that never arrives (for
    // example a disconnected or pre-update server) is released after a
    // short grace period so the sync is never blocked forever.
    final verdict = _profileMatchVerdict;
    if (verdict != null && !verdict.isCompleted) {
      await verdict.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () => _releaseProfileMatchVerdict(),
      );
    }
    if (!_service.isConnected || _syncState == SyncState.inProgress) return;
    _syncState = SyncState.inProgress;
    _lastSyncError = null;
    _emit();
    try {
      final service = DatabaseSyncService(ref.read(appDatabaseProvider));
      // Upload this device's snapshot together with the request, so the
      // master merges it and answers with the merged database. The request
      // id lets this device recognise its own reply among the broadcasts
      // other clients' syncs produce. While a profile merge decision is
      // pending, the matched local (temporary) profile is kept out of the
      // upload so the master never receives it as a duplicate row.
      final localSnapshot = await service.buildSnapshot();
      final pendingMatch = _pendingProfileMatch;
      final uploadSnapshot = pendingMatch == null
          ? localSnapshot
          : localSnapshot.withoutProfile(pendingMatch.sourceProfileId);
      final requestId = const Uuid().v4();
      final completer = Completer<SyncSnapshot>();
      _pendingSyncResponse = completer;
      _pendingSyncRequest = true;
      _pendingSyncRequestId = requestId;
      _service.send(
        NetworkMessage(
          type: NetworkMessageType.syncRequest,
          payload: {
            'snapshot': uploadSnapshot.toJson(),
            'requestId': requestId,
          },
        ),
      );
      // The master serializes syncs with a FIFO queue: while another device
      // holds the lock, this request waits. The generous timeout covers the
      // queue wait (the `sync_queued` statuses keep the UI informed); a real
      // hang is broken by the master's idle fuse or by disconnecting.
      final result = await completer.future.timeout(
        syncRequestTimeout,
        onTimeout: () => throw TimeoutException('Serwer nie wysłał danych'),
      );
      final activeProfile = ref.read(activeMusicianProfileProvider).value;
      final merged = await service.mergeRemoteSnapshot(
        result,
        protectedProfileId: activeProfile?.profileId,
      );
      final conflictNotifier = ref.read(syncConflictsProvider.notifier);
      conflictNotifier.replaceConflicts(merged.conflicts);
      // Song/note family providers refresh reactively through Drift's
      // table-update stream; nothing else to invalidate here.
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
      _lastSyncSummary = merged.describe();
      _lastSyncAt = DateTime.now();
      _lastSyncError = null;
      _syncState = SyncState.success;
      // The session baseline is in place: song edits/deletes may now leave
      // this device as live `live_song_*` messages instead of waiting for
      // the next full sync round.
      _initialSyncCompleted = true;
      // A conflict-free round is approved immediately: the master releases
      // its sync lock on the `sync_ack` and starts the next queued client.
      // Rounds with conflicts stay pending until the user resolves them on
      // the diff screen (SyncConflictsNotifier sends the ack then).
      if (merged.conflicts.isEmpty) {
        await sendSyncAckWithResolutions(const []);
      }
    } catch (error) {
      _lastSyncError = 'Synchronizacja nie powiodła się: $error';
      _syncState = SyncState.error;
    } finally {
      _pendingSyncRequest = false;
      _pendingSyncResponse = null;
      _pendingSyncRequestId = null;
      _syncQueueMessage = null;
      _emit();
    }
  }

  /// Sends `sync_ack` to the master, optionally carrying the wire-format
  /// conflict [resolutions] the user chose on the diff screen. The master
  /// applies them (with the side inversion) and releases its sync lock.
  Future<void> sendSyncAckWithResolutions(List<dynamic> resolutions) async {
    if (!_service.isConnected) return;
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.syncAck,
        payload: {'resolutions': resolutions},
      ),
    );
  }

  /// Response future of the sync currently in flight; set while
  /// [_pendingSyncRequest] is active and completed by the `sync_payload`
  /// message.
  Completer<SyncSnapshot>? _pendingSyncResponse;

  /// `true` while a `sync_request` round trip is waiting for the master's
  /// `sync_payload`; late payloads are ignored.
  bool _pendingSyncRequest = false;

  /// Correlation id of the `sync_request` in flight; the master echoes it in
  /// the reply so this device can tell its own response from the broadcasts
  /// other clients' syncs generate.
  String? _pendingSyncRequestId;

  /// Sends `auth_request` and waits for the server's `auth_response`. The
  /// active profile (`profileId`, name as [deviceName], role) is announced
  /// so the master can match it against its own profiles. The `requestId`
  /// correlates the reply: the master echoes it back, so a late answer to an
  /// earlier request (or the uncorrelated connection greeting) can never be
  /// mistaken for the answer to this one.
  Future<NetworkMessage> _requestAuth({
    String? token,
    String? password,
    required String deviceName,
    required String role,
    String? profileId,
  }) async {
    final completer = Completer<NetworkMessage>();
    final requestId = const Uuid().v4();
    _pendingAuth = completer;
    _pendingAuthRequestId = requestId;
    _service.send(
      NetworkMessage(
        type: NetworkMessageType.authRequest,
        payload: {
          'token': ?token,
          'password': ?password,
          'deviceName': deviceName,
          'role': role,
          'profileId': ?profileId,
          'requestId': requestId,
        },
      ),
    );
    return completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () =>
          throw TimeoutException('Serwer nie odpowiedział na autoryzację'),
    );
  }

  /// Applies the master's `auth_response`. Replies are correlated by the
  /// `requestId` the master echoes from the `auth_request` that produced
  /// them: the master greets every connection with an uncorrelated
  /// `password_required` right after the upgrade, and a late answer to an
  /// earlier request must never complete a newer one. Only a reply whose id
  /// matches the request in flight (or, from a pre-update master that does
  /// not echo the id at all, any reply while a single request is pending)
  /// is applied; everything else is dropped.
  void _handleAuthResponse(NetworkMessage message) {
    final requestId = message.payload['requestId'] as String?;
    final pending = _pendingAuth;
    if (pending != null && !pending.isCompleted) {
      final matches = requestId == null ||
          requestId == _pendingAuthRequestId;
      if (!matches) return;
      _pendingAuth = null;
      _pendingAuthRequestId = null;
      pending.complete(message);
      return;
    }
    // No request in flight: this is the master's connection greeting (or a
    // duplicate of a reply already applied). It tells the client a password
    // will be needed before the first `auth_request` even round-trips.
    if (_state != ClientConnectionState.connecting) return;
    final success = message.payload['success'] == true;
    final reason = message.payload['reason'] as String?;
    if (!success && (reason == 'password_required' || reason == null)) {
      unawaitedGuarded(_enterAwaitingPassword());
    }
  }

  void _handleServerMessage(NetworkMessage message) {
    // Any message from the master counts as contact: it refreshes the
    // timestamp anchoring the auto-reconnect deadline.
    _lastContactAt = DateTime.now();

    switch (message.type) {
      case NetworkMessageType.authResponse:
        _handleAuthResponse(message);
      case NetworkMessageType.pong:
        // Answer to a wake-up verification ping (the periodic heartbeat does
        // not wait for it — the master's reply only refreshes [lastContact]).
        final pendingPong = _pendingPong;
        if (pendingPong != null && !pendingPong.isCompleted) {
          pendingPong.complete();
        }
      case NetworkMessageType.liveSongChanged:
        final songId = message.payload['songId'] as String?;
        if (songId == null) return;
        // A new song starts at the first slide: drop any stale slide index
        // from the previous song. Bump the event id so the app root treats
        // this as a fresh one-shot navigation event.
        _applyLiveUpdate(
          (current) => current.copyWith(
            liveSongId: songId,
            liveSongEventId: current.liveSongEventId + 1,
            clearLiveSlideIndex: true,
          ),
        );
        // The live song switched (or this client just joined and caught up):
        // publish this device's own note for it into the session.
        unawaitedGuarded(
          ref.read(noteUpdatePublisherProvider.notifier).publishOwnNote(songId),
        );
      case NetworkMessageType.liveSlideChanged:
        final songId = message.payload['songId'] as String?;
        final slideIndex = switch (message.payload['slideIndex']) {
          final int value => value,
          final String value => int.tryParse(value),
          _ => null,
        };
        _applyLiveUpdate(
          (current) => current.copyWith(
            liveSongId: songId ?? current.liveSongId,
            liveSlideIndex: slideIndex,
          ),
        );
      case NetworkMessageType.liveSongUpsert:
        unawaitedGuarded(_handleLiveSongUpsert(message));
      case NetworkMessageType.liveSongDelete:
        unawaitedGuarded(_handleLiveSongDelete(message));
      case NetworkMessageType.syncPayload:
        unawaitedGuarded(_handleSyncPayload(message));
      case NetworkMessageType.syncQueued:
        // The master runs another device's sync round: this client waits in
        // the FIFO queue. Surface the position and the active device's name
        // ("Oczekiwanie na zakończenie synchronizacji urządzenia: …").
        final position = message.payload['queuePosition'] is int
            ? message.payload['queuePosition'] as int
            : int.tryParse('${message.payload['queuePosition']}') ?? 1;
        final activeName =
            (message.payload['activeDeviceName'] as String?)?.trim();
        _syncQueueMessage =
            'Oczekiwanie na zakończenie synchronizacji urządzenia: '
            '${(activeName == null || activeName.isEmpty) ? 'Master' : activeName}'
            ' (pozycja w kolejce: $position)…';
        _emit();
      case NetworkMessageType.profileMatch:
        unawaitedGuarded(_handleProfileMatch(message));
      case NetworkMessageType.profileMatchClear:
        // The master announced "no matching profile": release the first-sync
        // gate; there is nothing to merge and no dialog to show.
        _releaseProfileMatchVerdict();
      case NetworkMessageType.teamNotes:
        final songId = message.payload['songId'] as String?;
        if (songId == null) return;
        final rawNotes = message.payload['notes'];
        final entries = (rawNotes is List)
            ? rawNotes
                .whereType<Map>()
                .map(
                  (row) => TeamNoteEntry.tryFromJson(
                    Map<String, dynamic>.from(row),
                  ),
                )
                .whereType<TeamNoteEntry>()
                .toList()
            : <TeamNoteEntry>[];
        ref.read(teamNotesProvider.notifier).setForSong(songId, entries);
    }
  }

  /// Reacts to the master's `profile_match` hint. When this device already
  /// linked its profile to this server (stored in SharedPreferences), the
  /// match is applied silently so reconnects need no confirmation; otherwise
  /// the pending match is surfaced to the UI for a merge decision. A match
  /// against the already active profile id is ignored. The first-sync
  /// verdict gate is released on every path.
  Future<void> _handleProfileMatch(NetworkMessage message) async {
    final matchedProfileId = message.payload['matchedProfileId'] as String?;
    final name = message.payload['name'] as String?;
    final role = message.payload['role'] as String?;
    if (matchedProfileId == null || matchedProfileId.isEmpty) {
      _releaseProfileMatchVerdict();
      return;
    }
    try {
      // The verdict can land before [applyAuthResponse] flips the state to
      // connected (saving the token is awaited in between): wait that grace
      // window out instead of dropping the match.
      await _waitWhileAuthPending();
      if (_state != ClientConnectionState.connected) return;

      final activeProfile = ref.read(activeMusicianProfileProvider).value;
      if (activeProfile == null) return;
      if (activeProfile.profileId == matchedProfileId) return;

      final host = _host;
      final port = _port;
      if (host == null || port == null) return;

      final match = PendingProfileMatch(
        sourceProfileId: activeProfile.profileId,
        matchedProfileId: matchedProfileId,
        name: name ?? activeProfile.name,
        role: role ?? activeProfile.role,
      );

      // This server was answered before: a stored profile id merges silently,
      // a declined marker skips the whole prompt.
      final link = await _getProfileLink(host: host, port: port);
      if (link != null) {
        if (link != _declinedLinkValue) {
          await _mergeIntoMatchedProfile(match);
        }
        return;
      }
      _pendingProfileMatch = match;
      _emit();
    } finally {
      _releaseProfileMatchVerdict();
    }
  }

  /// Yields until the authentication flow has settled (state left
  /// `connecting`) or the connection was lost, so a fast `profile_match`
  /// verdict is never evaluated against a half-applied auth response.
  Future<void> _waitWhileAuthPending() async {
    var grace = 0;
    while (_state == ClientConnectionState.connecting && grace < 50) {
      grace++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Merges the local active profile into the master's matched profile:
  /// notes are re-pointed, the local `musician_profiles` entry is swapped,
  /// the link is stored for this server so future connects skip the dialog,
  /// and a fresh database sync pulls the matched profile's notes and default
  /// chord sets right away.
  Future<void> _mergeIntoMatchedProfile(PendingProfileMatch match) async {
    final host = _host;
    final port = _port;
    if (host == null || port == null) return;

    try {
      await DatabaseSyncService(
        ref.read(appDatabaseProvider),
      ).mergeProfileInto(match.sourceProfileId, match.matchedProfileId);
      await ref
          .read(musicianProfileUseCasesProvider)
          .setActiveProfile(match.matchedProfileId);
      // Move the per-profile view/transposition settings the retired local
      // profile carried over to the merged profile, so the user's view
      // configuration survives the merge.
      await ref
          .read(musicianProfileUseCasesProvider)
          .relinkProfilePrefs(
            match.sourceProfileId,
            match.matchedProfileId,
          );
      await _saveProfileLink(host: host, port: port, profileId: match.matchedProfileId);
      _pendingProfileMatch = null;
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
      _emit();
      // Pull the matched profile's notes and default chord sets immediately.
      await syncDatabaseNow();
    } catch (_) {
      // A failed merge must not break the connection. Re-surface the match
      // with a fresh instance so the dialog can be shown again and the user
      // can try again (or keep the profile as new).
      _pendingProfileMatch = PendingProfileMatch(
        sourceProfileId: match.sourceProfileId,
        matchedProfileId: match.matchedProfileId,
        name: match.name,
        role: match.role,
      );
      _emit();
    }
  }

  /// Confirms a profile match: merges into the existing profile.
  Future<void> applyProfileMatch() async {
    final match = _pendingProfileMatch;
    if (match == null) return;
    await _mergeIntoMatchedProfile(match);
  }

  /// Keeps the local profile as a new one: forgets the pending match for
  /// this server so the dialog does not reappear on the next connect.
  Future<void> dismissProfileMatch() async {
    final match = _pendingProfileMatch;
    final host = _host;
    final port = _port;
    _pendingProfileMatch = null;
    _emit();
    if (match == null || host == null || port == null) return;
    try {
      await _saveProfileLink(host: host, port: port, profileId: _declinedLinkValue);
    } catch (_) {
      // Best effort: the dialog may reappear after a restart.
    }
  }

  /// SharedPreferences key prefix for the profile link stored per server:
  /// maps `host:port` to the matched `profileId` (or [_declinedLinkValue]
  /// when the user chose to keep the profile as new).
  static String _profileLinkKey(String host, int port) =>
      'bandsync_profile_link_${host}_$port';

  /// Sentinel stored when the user declined merging for a server.
  static const String _declinedLinkValue = '__none__';

  Future<String?> _getProfileLink({
    required String host,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_profileLinkKey(host, port));
  }

  Future<void> _saveProfileLink({
    required String host,
    required int port,
    required String profileId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileLinkKey(host, port), profileId);
  }

  /// Stores the live position in the client status. The global listener in
  /// the app root (main.dart) reacts to the emitted [ClientStatus] and drives
  /// navigation / slide following.
  void _applyLiveUpdate(ClientStatus Function(ClientStatus) update) {
    final current = state.value;
    if (current != null) {
      state = AsyncValue.data(update(current));
    }
  }

  /// Decodes the master's database snapshot and completes the future waited
  /// on by [syncDatabaseNow]. Payloads that do not carry the pending request
  /// id are broadcasts of another device's sync result and are merged in the
  /// background instead, so songs added on one device reach every device.
  Future<void> _handleSyncPayload(NetworkMessage message) async {
    final requestId = message.payload['requestId'] as String?;
    final pending = _pendingSyncResponse;
    final isOwnResponse = pending != null &&
        !pending.isCompleted &&
        _pendingSyncRequest &&
        requestId != null &&
        requestId == _pendingSyncRequestId;
    if (!isOwnResponse) {
      await _mergeBroadcastSnapshot(message);
      return;
    }
    final data = message.payload['data'];
    if (data is! Map) {
      pending.completeError(
        StateError('Nieprawidłowy format danych synchronizacji'),
      );
      return;
    }
    try {
      pending.complete(SyncSnapshot.fromJson(Map<String, dynamic>.from(data)));
    } catch (error) {
      pending.completeError(error);
    }
  }

  /// Merges an unsolicited `sync_payload` broadcast — the result of another
  /// device's sync spread by the master — into the local database without
  /// touching the sync state machine driven by [syncDatabaseNow].
  ///
  /// Echo-loop protection: the broadcast carries the state the band already
  /// agreed on, so text/chord disagreements are resolved in favour of the
  /// agreed version without reopening the conflict dialog, while the local
  /// device's own profile notes stay protected (Warstwa C: they are never
  /// auto-overwritten by a broadcast).
  Future<void> _mergeBroadcastSnapshot(NetworkMessage message) async {
    final data = message.payload['data'];
    if (data is! Map) return;
    try {
      final snapshot = SyncSnapshot.fromJson(Map<String, dynamic>.from(data));
      final service = DatabaseSyncService(ref.read(appDatabaseProvider));
      final activeProfile = ref.read(activeMusicianProfileProvider).value;
      final merged = await service.mergeRemoteSnapshot(
        snapshot,
        protectedProfileId: activeProfile?.profileId,
      );
      // Accept the agreed text/chords of every conflicted song: the master
      // broadcast carries the version the band settled on, so the local
      // divergence loses silently instead of raising a new dialog (the user's
      // own edits reach the master through this device's next sync round).
      for (final conflict in merged.conflicts) {
        await service.applyRemoteSong(conflict.remote);
      }
      // Song/note family providers refresh reactively through Drift's
      // table-update stream; the profile revision is bumped explicitly.
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
    } catch (_) {
      // A malformed or failing broadcast merge must not surface as an error.
    }
  }

  /// Applies a `live_song_upsert` relayed by the master: a complete song
  /// package (song + musician notes) another device edited mid-session. It
  /// goes straight into the database — no conflict screen, no sync round —
  /// while this device's own active-profile note stays protected from the
  /// package. The Drift table-update stream behind
  /// `songDatabaseRevisionProvider` refreshes every song/note view; a relay
  /// stamped with this connection's id (this device's own echo) is ignored.
  Future<void> _handleLiveSongUpsert(NetworkMessage message) async {
    final originClientId = message.payload['originClientId'] as String?;
    if (originClientId != null && originClientId == _ownClientId) return;
    final rawSong = message.payload['song'];
    if (rawSong is! Map) return;
    try {
      final song = SyncSongBundle.fromJson(Map<String, dynamic>.from(rawSong));
      final rawNotes = message.payload['notes'];
      final notes = rawNotes is List
          ? rawNotes
                .whereType<Map>()
                .map(
                  (row) =>
                      SyncNoteBundle.fromJson(Map<String, dynamic>.from(row)),
                )
                .toList()
          : const <SyncNoteBundle>[];
      final service = DatabaseSyncService(ref.read(appDatabaseProvider));
      final activeProfile = ref.read(activeMusicianProfileProvider).value;
      await service.applyLiveSongUpsert(
        song,
        notes: notes,
        originProfileId:
            (message.payload['originProfileId'] as String?)?.trim(),
        protectedProfileId: activeProfile?.profileId,
      );
    } catch (_) {
      // A malformed or failing package must not surface as an error: the
      // next full sync round reconciles the database anyway.
    }
  }

  /// Applies a `live_song_delete` relayed by the master: removes the songs
  /// cascade-style (and prunes the recently-opened list) in one transaction,
  /// refreshing every songbook view through `songDatabaseRevisionProvider`.
  /// A relay stamped with this connection's id (this device's own echo) is
  /// ignored.
  Future<void> _handleLiveSongDelete(NetworkMessage message) async {
    final originClientId = message.payload['originClientId'] as String?;
    if (originClientId != null && originClientId == _ownClientId) return;
    final rawIds = message.payload['songIds'];
    if (rawIds is! List) return;
    final songIds = rawIds.whereType<String>().where((id) => id.isNotEmpty).toList();
    if (songIds.isEmpty) return;
    try {
      await DatabaseSyncService(
        ref.read(appDatabaseProvider),
      ).applyLiveSongDelete(songIds);
    } catch (_) {
      // As above: the next full sync round reconciles the database.
    }
  }

  Future<void> _applyAuthResponse(
    NetworkMessage response, {
    required String host,
    required int port,

    /// The session password this authentication used (when any): remembered
    /// for this master on success, so a later token loss reconnects without
    /// asking the user again.
    String? authPassword,
  }) async {
    final success = response.payload['success'] == true;
    final token = response.payload['token'] as String?;
    final reason = response.payload['reason'] as String?;
    final serverName = response.payload['sessionName'] as String?;

    if (success) {
      // Flip the state before any awaited side effect: the master's
      // `profile_match` verdict can arrive while the token save below is
      // still in flight, and a late verdict must not be evaluated against
      // a not-yet-connected status.
      _state = ClientConnectionState.connected;
      _hasActiveSession = true;
      // The master stamps every `live_song_*` relay it forwards with the
      // originating connection id; remembering this session's id lets the
      // live-song handlers ignore an echo of this device's own edit.
      _ownClientId = response.payload['clientId'] as String?;
      // The session is (re)established: stop the reconnect loop and start
      // keeping it alive with periodic pings.
      _stopAutoReconnect();
      _startHeartbeat();
      _serverName = serverName ?? _serverName;
      _errorMessage = null;
      _emit();
      if (token != null) {
        await NetworkTokenStore.saveServerToken(
          host: host,
          port: port,
          token: token,
        );
      }
      final password = authPassword;
      if (password != null && password.isNotEmpty) {
        await NetworkTokenStore.saveServerPassword(
          host: host,
          port: port,
          password: password,
        );
      }
      // Connected: stop the mDNS scan so the UI no longer shows a search
      // spinner. The user can restart it with "Skanuj ponownie".
      unawaitedGuarded(stopDiscovery());
      // Remember this master (name, IP, port) for one-tap reconnects.
      unawaitedGuarded(
        ref
            .read(savedServersProvider.notifier)
            .remember(
              SavedServer(
                name: serverName ?? _serverName ?? host,
                host: host,
                port: port,
              ),
            ),
      );
      // Two-way database sync starts automatically right after a successful
      // authentication.
      unawaitedGuarded(syncDatabaseNow());
      return;
    }

    if (reason == 'invalid_password') {
      // Forget the stale token and the remembered password: both are wrong
      // for this master now, so the next attempt must ask the user.
      await NetworkTokenStore.clearServerToken(host: host, port: port);
      await NetworkTokenStore.clearServerPassword(host: host, port: port);
    }

    // The master is reachable but does not know this client's token (e.g. it
    // was restarted and its session state reset): retrying with the same
    // token can never succeed, so stop the auto-reconnect loop. The socket is
    // open and waiting — a password remembered for this master retries the
    // authentication automatically; otherwise the user enters the session
    // password, which re-establishes the session as usual.
    if (_autoReconnectActive) {
      _stopAutoReconnect();
    }
    await _enterAwaitingPassword(
      errorMessage: reason == 'invalid_password' ? 'Nieprawidłowe hasło sesji.' : null,
    );
  }

  /// Enters [ClientConnectionState.awaitingPassword] — but first retries the
  /// authentication with the password remembered for this master, when one
  /// exists: a master that restarted (losing its issued tokens) then
  /// reconnects without any user action. A wrong remembered password lands
  /// back here through [_applyAuthResponse] with the stored value already
  /// cleared, so the user dialog appears exactly once and lets a changed
  /// password be entered.
  Future<void> _enterAwaitingPassword({String? errorMessage}) async {
    // A concurrent state change (e.g. a socket break while the preference is
    // being read) owns the status now: do not overwrite it.
    if (_state != ClientConnectionState.connecting &&
        _state != ClientConnectionState.reconnecting) {
      return;
    }
    final host = _host;
    final port = _port;
    if (host != null && port != null) {
      final stored = await NetworkTokenStore.getServerPassword(
        host: host,
        port: port,
      );
      if (stored != null && stored.isNotEmpty) {
        await submitPassword(stored);
        return;
      }
    }
    _state = ClientConnectionState.awaitingPassword;
    _errorMessage = errorMessage;
    _emit();
  }

  /// Reacts to the socket breaking (stream done/error) or a failed heartbeat
  /// write. A manual "Rozłącz" is already handled by [disconnect]; a break of
  /// a connection that never authenticated keeps the legacy behavior; any
  /// other break of an active session starts auto-reconnect.
  void _handleServerDisconnect() {
    if (_manualDisconnect) return;
    _stopHeartbeat();
    // The link is down: this connection's id and its completed initial sync
    // are void. An auto-reconnect re-authenticates (new id) and re-syncs
    // from scratch before live song changes flow again.
    _ownClientId = null;
    _initialSyncCompleted = false;
    // Idempotent: a second break event (e.g. the stream's done after a
    // forced close) must not restart an already-running reconnect loop or
    // reset its deadline.
    if (_state == ClientConnectionState.reconnecting) return;

    _pendingProfileMatch = null;
    // The link is down (auto-reconnect may restore it): the "Notatki
    // zespołu" aggregation is session state and goes back to offline until
    // the master re-broadcasts it after a successful (re)authentication.
    ref.read(teamNotesProvider.notifier).clearAll();
    _releaseProfileMatchVerdict();
    _profileMatchVerdict = null;
    // A sync round trip waiting for the master's reply can never complete on
    // a dead socket: fail it and drop the queue status. The master releases
    // its sync lock through this client's `onDone` handler on its side.
    if (_pendingSyncResponse != null && !_pendingSyncResponse!.isCompleted) {
      _pendingSyncResponse!.completeError(
        StateError('Utracono połączenie z serwerem'),
      );
    }
    _pendingSyncResponse = null;
    _pendingSyncRequest = false;
    _pendingSyncRequestId = null;
    _syncQueueMessage = null;

    if (!_hasActiveSession || _host == null || _port == null) {
      _state = ClientConnectionState.disconnected;
      _errorMessage = 'Utracono połączenie z serwerem.';
      _emit();
      return;
    }
    _startAutoReconnect();
  }

  // -- Auto-reconnect --------------------------------------------------------

  /// Starts the auto-reconnect loop after an unexpected break of an active
  /// session: retries every [reconnectRetryInterval] with the stored
  /// endpoint, profile and session token until the grace window (last contact
  /// + [reconnectWindow]) elapses.
  void _startAutoReconnect() {
    final lastContact = _lastContactAt ?? DateTime.now();
    _reconnectDeadline = lastContact.add(_reconnectWindow);
    _autoReconnectActive = true;
    _state = ClientConnectionState.reconnecting;
    _errorMessage = null;
    _emit();
    _scheduleReconnectAttempt(reconnectRetryInterval);
  }

  void _stopAutoReconnect() {
    _autoReconnectActive = false;
    _reconnectDeadline = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _scheduleReconnectAttempt(Duration delay) {
    if (!_autoReconnectActive) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () => unawaitedGuarded(_attemptReconnect()));
  }

  /// One auto-reconnect attempt: reuses the stored endpoint and session
  /// token (no password prompt, no profile duplication — a previously linked
  /// profile merges silently). When the deadline has passed, gives up with a
  /// clear message.
  Future<void> _attemptReconnect() async {
    if (!_autoReconnectActive || _manualDisconnect) return;
    final deadline = _reconnectDeadline;
    if (deadline != null && !DateTime.now().isBefore(deadline)) {
      _giveUpAutoReconnect();
      return;
    }
    final host = _host;
    final port = _port;
    if (host == null || port == null) {
      _giveUpAutoReconnect();
      return;
    }
    await _prepareConnection(host: host, port: port, serverName: _serverName);
    _state = ClientConnectionState.reconnecting;
    _emit();
    await _establishAndAuthenticate();
  }

  /// The grace window elapsed without contact with the master: stops trying,
  /// reports the loss in Polish and stays disconnected until the user acts.
  void _giveUpAutoReconnect() {
    _stopAutoReconnect();
    _hasActiveSession = false;
    _state = ClientConnectionState.disconnected;
    final window = _reconnectWindow;
    _errorMessage = window.inMinutes >= 1
        ? 'Utracono połączenie z Masterem (brak kontaktu przez ${window.inMinutes} min).'
        : 'Utracono połączenie z Masterem (brak kontaktu przez ${window.inSeconds} s).';
    _emit();
  }

  // -- Heartbeat -------------------------------------------------------------

  /// Starts the keep-alive cycle: while connected, a `ping` goes to the
  /// master every [heartbeatInterval]; a failed write means the socket is
  /// dead (e.g. closed by the OS during sleep), so auto-reconnect takes over.
  void _startHeartbeat() {
    _stopHeartbeat();
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) => _sendPing());
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _sendPing() {
    if (_state != ClientConnectionState.connected) return;
    final sent = _service.send(const NetworkMessage(type: NetworkMessageType.ping));
    if (!sent) {
      _handleServerDisconnect();
    }
  }

  // -- App lifecycle ---------------------------------------------------------

  /// Called by the app root on `AppLifecycleState.resumed`: a live
  /// connection is verified with a ping/pong round trip (a socket the OS
  /// closed during sleep never answers), and an in-flight auto-reconnect is
  /// woken up immediately instead of waiting for the next retry tick.
  Future<void> onAppResumed() async {
    if (_manualDisconnect) return;
    switch (_state) {
      case ClientConnectionState.connected:
        await _verifyLiveConnection();
      case ClientConnectionState.reconnecting:
        _reconnectTimer?.cancel();
        unawaitedGuarded(_attemptReconnect());
      default:
        // disconnected / connecting / awaitingPassword / error: nothing to
        // resume (a given-up session stays disconnected until the user acts).
    }
  }

  /// Sends a ping and waits briefly for the `pong`; silence means the socket
  /// did not survive the sleep, so the break is handled like any other.
  Future<void> _verifyLiveConnection() async {
    final sent = _service.send(const NetworkMessage(type: NetworkMessageType.ping));
    if (!sent) {
      _handleServerDisconnect();
      return;
    }
    final completer = Completer<void>();
    _pendingPong = completer;
    try {
      await completer.future.timeout(resumePongTimeout);
    } on TimeoutException {
      _handleServerDisconnect();
    } finally {
      if (identical(_pendingPong, completer)) _pendingPong = null;
    }
  }
}

final clientConnectionProvider =
    AsyncNotifierProvider<ClientConnectionNotifier, ClientStatus>(
      ClientConnectionNotifier.new,
    );

// ---------------------------------------------------------------------------
// Team notes publishing (own note -> session)
// ---------------------------------------------------------------------------

/// Publishes this device's own note for a song into the active BandSync
/// session:
///
/// - when this device hosts the master server, the note is recorded in the
///   local aggregation (re-broadcast to every connected client);
/// - when this device is a session client, it is sent as a `note_update`
///   message (the master aggregates and re-broadcasts it).
///
/// A no-op when offline or without an active profile. Called after a note
/// save, when the master opens a song and when a client's live song changes.
class NoteUpdatePublisher extends Notifier<void> {
  @override
  void build() {}

  /// Publishes the active profile's note for [songId]. When [profileId] is
  /// given (a specific profile's note was just saved), the publish happens
  /// only for that exact profile.
  Future<void> publishOwnNote(String songId, {String? profileId}) async {
    final profile = ref.read(activeMusicianProfileProvider).value;
    if (profile == null) return;
    if (profileId != null && profile.profileId != profileId) return;

    final note = await ref
        .read(musicianNoteRepositoryProvider)
        .getNoteForProfile(songId, profile.profileId);

    final name = profile.name;
    final role = MusicianRole.displayName(profile.role);

    if (ref.read(masterServerProvider).value?.isRunning ?? false) {
      ref.read(masterServerProvider.notifier).recordOwnNote(
        songId: songId,
        profileId: profile.profileId,
        name: name,
        role: role,
        note: note,
      );
      return;
    }
    if (ref.read(clientConnectionProvider).value?.isConnected ?? false) {
      ref.read(clientConnectionProvider.notifier).sendNoteUpdate(
        songId: songId,
        profileId: profile.profileId,
        name: name,
        role: role,
        note: note,
      );
    }
  }
}

final noteUpdatePublisherProvider = NotifierProvider<NoteUpdatePublisher, void>(
  NoteUpdatePublisher.new,
);

// ---------------------------------------------------------------------------
// Live song publisher
// ---------------------------------------------------------------------------

/// Which network path a mid-session song change takes right now.
enum _LiveSongChannel {
  /// This device hosts the master: the change is already in the local
  /// database and is relayed to every connected client.
  master,

  /// This device is a session client past its initial sync: the change is
  /// sent to the master, which applies it and relays it to the others.
  client,

  /// Offline or before the initial sync completed: the local write stands
  /// and the next full sync round reconciles it (no live message).
  none,
}

/// Spreads song edits and deletions made mid-session to the rest of the
/// band without a full `sync_request` round (the "live song" channel):
///
/// - device hosting the master server: builds the package from the local
///   database, relays it to every connected client and refreshes the song's
///   team notes;
/// - session client (connected and [ClientStatus.initialSyncCompleted]):
///   sends the package to the master as a `live_song_upsert` /
///   `live_song_delete` message, which applies it and relays it to the
///   other clients — no conflict screen anywhere;
/// - offline or before the initial sync finished: a no-op.
///
/// Best effort throughout: a failing broadcast never breaks the local write
/// it follows.
class LiveSongPublisher extends Notifier<void> {
  @override
  void build() {}

  /// Broadcasts the song [songId] — already saved in the local database —
  /// as a `live_song_upsert`.
  Future<void> broadcastLiveSongUpsert(String songId) async {
    try {
      final channel = _currentChannel();
      if (channel == _LiveSongChannel.none) return;
      final package = await DatabaseSyncService(
        ref.read(appDatabaseProvider),
      ).buildLiveSongPackage(songId);
      final profile = ref.read(activeMusicianProfileProvider).value;
      switch (channel) {
        case _LiveSongChannel.master:
          ref
              .read(masterServerProvider.notifier)
              .publishLiveSongUpsert(
                package.song,
                package.notes,
                originProfileId: profile?.profileId,
              );
        case _LiveSongChannel.client:
          ref
              .read(clientConnectionProvider.notifier)
              .sendLiveSongUpsert(
                package.song,
                package.notes,
                originProfileId: profile?.profileId,
              );
        case _LiveSongChannel.none:
          break;
      }
    } catch (_) {
      // Best effort: the local save already succeeded.
    }
  }

  /// Broadcasts the deletion of [songIds] — already removed from the local
  /// database — as a `live_song_delete`.
  Future<void> broadcastLiveSongDelete(List<String> songIds) async {
    if (songIds.isEmpty) return;
    try {
      switch (_currentChannel()) {
        case _LiveSongChannel.master:
          ref
              .read(masterServerProvider.notifier)
              .publishLiveSongDelete(songIds);
        case _LiveSongChannel.client:
          ref
              .read(clientConnectionProvider.notifier)
              .sendLiveSongDelete(songIds);
        case _LiveSongChannel.none:
          break;
      }
    } catch (_) {
      // Best effort: the local deletion already succeeded.
    }
  }

  /// Resolves the channel once per broadcast: the master wins over the
  /// client (a device hosting its own session spreads changes to its own
  /// clients), and a client only publishes once its initial sync completed.
  _LiveSongChannel _currentChannel() {
    if (ref.read(masterServerProvider).value?.isRunning ?? false) {
      return _LiveSongChannel.master;
    }
    final client = ref.read(clientConnectionProvider).value;
    if (client != null && client.isConnected && client.initialSyncCompleted) {
      return _LiveSongChannel.client;
    }
    return _LiveSongChannel.none;
  }
}

final liveSongPublisherProvider = NotifierProvider<LiveSongPublisher, void>(
  LiveSongPublisher.new,
);

// ---------------------------------------------------------------------------
// Sync conflicts
// ---------------------------------------------------------------------------

/// Unresolved songs edited on both devices during a database sync, listed
/// and resolved on the `SyncConflictDiffScreen`.
///
/// Decisions are made per layer (A: tekst + metadane, B: zestawy akordów,
/// C: notatki własnego profilu) and confirmed as a batch: [confirmAll]
/// writes every decision to the local database and sends the whole batch to
/// the master with a single `sync_ack`, which releases the master's sync
/// lock and starts the next queued client.
class SyncConflictsNotifier extends Notifier<List<SyncConflict>> {
  @override
  List<SyncConflict> build() => const [];

  /// Replaces the list after a sync round (empty when nothing conflicted).
  void replaceConflicts(List<SyncConflict> conflicts) {
    state = List.unmodifiable(conflicts);
  }

  /// `true` when every remaining conflict has a decision on all of its
  /// disputed layers.
  bool get allResolved => state.every((conflict) => conflict.isResolved);

  /// Sets the Warstwa A (tekst + metadane) decision of the song identified
  /// by [songId] (the master's song id carried by the conflict).
  void setTextDecision(String songId, SyncTextDecision decision) {
    _update(songId, (conflict) => conflict.textDecision = decision);
  }

  /// Sets the Warstwa B decision of one chord set of the song [songId]:
  /// [setKey]/[setCapo] identify the disputed remote set, [decision] the
  /// user's choice and [targetKey]/[targetCapo] the local set to replace
  /// (only for [SyncChordSetDecision.replace]).
  void setChordSetDecision(
    String songId,
    String setKey,
    int setCapo,
    SyncChordSetDecision decision, {
    String? targetKey,
    int? targetCapo,
  }) {
    _update(songId, (conflict) {
      for (final item in conflict.chordSetConflicts) {
        if (item.remoteSet.key == setKey && item.remoteSet.capo == setCapo) {
          item.decision = decision;
          item.target = null;
          if (decision == SyncChordSetDecision.replace &&
              targetKey != null &&
              targetCapo != null) {
            final index = item.localOptions.indexWhere(
              (option) => option.key == targetKey && option.capo == targetCapo,
            );
            item.target = index >= 0 ? index : null;
          }
          return;
        }
      }
    });
  }

  /// Sets the Warstwa C (własna notatka) decision of the song [songId].
  void setNoteDecision(String songId, SyncNoteDecision decision) {
    _update(songId, (conflict) => conflict.noteConflict?.decision = decision);
  }

  void _update(String songId, void Function(SyncConflict conflict) change) {
    var changed = false;
    final next = state.map((conflict) {
      if (conflict.songId != songId) return conflict;
      change(conflict);
      changed = true;
      return conflict;
    }).toList();
    if (!changed) return;
    state = List.unmodifiable(next);
  }

  /// Saves every decision of the current batch to the local database in one
  /// transaction per song and immediately sends the whole batch to the
  /// master with `sync_ack` (the master applies it with the side inversion,
  /// broadcasts the agreed state and releases its sync lock for the next
  /// queued client). Returns `false` when some conflict still misses a
  /// decision — nothing is written or sent then.
  Future<bool> confirmAll() async {
    final conflicts = state;
    if (conflicts.isEmpty || !allResolved) return false;

    final activeProfile = ref.read(activeMusicianProfileProvider).value;
    final database = ref.read(appDatabaseProvider);
    final service = DatabaseSyncService(database);
    // One local transaction for the whole batch: either every song's
    // decisions are stored, or none of them are.
    await database.transaction(
      () => Future.wait(
        conflicts.map(
          (conflict) => service.applyConflictDecisions(
            conflict,
            protectedProfileId: activeProfile?.profileId,
          ),
        ),
      ),
    );

    final resolutions = conflicts.map(_toWireResolution).toList();
    await ref
        .read(clientConnectionProvider.notifier)
        .sendSyncAckWithResolutions(resolutions);

    state = const [];
    ref.read(musicianProfilesRevisionProvider.notifier).bump();
    return true;
  }

  /// Serializes one conflict's decisions into the wire format the master
  /// expects with `sync_ack` (client perspective: 'local' = this device,
  /// 'remote' = the master).
  Map<String, dynamic> _toWireResolution(SyncConflict conflict) {
    return {
      'songId': conflict.songId,
      'text': switch (conflict.textDecision) {
        SyncTextDecision.local => 'local',
        SyncTextDecision.remote => 'remote',
        SyncTextDecision.createNew => 'create_new',
        null => 'local',
      },
      'chordSets': conflict.chordSetConflicts
          .map(
            (item) => {
              'key': item.remoteSet.key,
              'capo': item.remoteSet.capo,
              'decision': switch (item.decision) {
                SyncChordSetDecision.addNew => 'add_new',
                SyncChordSetDecision.replace => 'replace',
                SyncChordSetDecision.skip || null => 'skip',
              },
              'targetKey': ?item.target == null
                  ? null
                  : item.localOptions[item.target!].key,
              'targetCapo': ?item.target == null
                  ? null
                  : item.localOptions[item.target!].capo,
            },
          )
          .toList(),
      'note': switch (conflict.noteConflict?.decision) {
        SyncNoteDecision.keepLocal => 'keep_local',
        SyncNoteDecision.useRemote => 'use_remote',
        SyncNoteDecision.mergeBoth => 'merge_both',
        null => null,
      },
    };
  }
}

final syncConflictsProvider =
    NotifierProvider<SyncConflictsNotifier, List<SyncConflict>>(
      SyncConflictsNotifier.new,
    );

// ---------------------------------------------------------------------------
// Saved server configurations (history / favorites)
// ---------------------------------------------------------------------------

/// A master server connection saved for quick reconnects (handy when
/// switching between routers with static IPs).
class SavedServer {
  const SavedServer({
    required this.name,
    required this.host,
    required this.port,
  });

  final String name;
  final String host;
  final int port;

  String get endpoint => '$host:$port';

  Map<String, String> toJson() => {'name': name, 'host': host, 'port': '$port'};

  /// Decodes a persisted JSON entry; returns `null` when malformed.
  static SavedServer? tryFromJson(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final host = json['host'];
      final port = int.tryParse('${json['port']}');
      if (host is! String || host.isEmpty || port == null) return null;
      final name = json['name'];
      return SavedServer(
        name: name is String && name.isNotEmpty ? name : host,
        host: host,
        port: port,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Keeps the list of master server configurations the user connected to,
/// persisted in SharedPreferences as a JSON list. The most recently used
/// entry is always first.
class SavedServersNotifier extends AsyncNotifier<List<SavedServer>> {
  static const String _prefsKey = 'saved_servers';

  @override
  Future<List<SavedServer>> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? const [];
    return raw.map(SavedServer.tryFromJson).whereType<SavedServer>().toList();
  }

  Future<void> _persist(List<SavedServer> servers) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsKey,
      servers.map((server) => jsonEncode(server.toJson())).toList(),
    );
  }

  /// Adds [server] to the top of the list, or moves the existing entry with
  /// the same host:port to the top when it is already saved.
  Future<void> remember(SavedServer server) async {
    final current = state.value ?? const <SavedServer>[];
    final updated = [
      server,
      ...current.where(
        (item) => !(item.host == server.host && item.port == server.port),
      ),
    ];
    state = AsyncValue.data(updated);
    await _persist(updated);
  }

  /// Removes the saved configuration at [endpoint] (`host:port`).
  Future<void> forget({required String host, required int port}) async {
    final current = state.value ?? const <SavedServer>[];
    final updated = current
        .where((item) => !(item.host == host && item.port == port))
        .toList();
    state = AsyncValue.data(updated);
    await _persist(updated);
  }
}

final savedServersProvider =
    AsyncNotifierProvider<SavedServersNotifier, List<SavedServer>>(
      SavedServersNotifier.new,
    );

// ---------------------------------------------------------------------------
// Home-screen badge
// ---------------------------------------------------------------------------

/// Compact network status shown next to the profile name in the songbook app
/// bar: green "Master (n)" while hosting, "Połączono" while connected.
class NetworkBadgeData {
  const NetworkBadgeData({required this.label, required this.isMaster});

  final String label;
  final bool isMaster;
}

final networkBadgeProvider = Provider<NetworkBadgeData?>((ref) {
  final master = ref.watch(masterServerProvider).value;
  if (master != null && master.isRunning) {
    return NetworkBadgeData(
      label: 'Master (${master.authorizedClientCount})',
      isMaster: true,
    );
  }
  final client = ref.watch(clientConnectionProvider).value;
  if (client != null && client.isConnected) {
    return const NetworkBadgeData(label: 'Połączono', isMaster: false);
  }
  return null;
});

// ---------------------------------------------------------------------------
// Profile matching (master side)
// ---------------------------------------------------------------------------

/// Looks up a musician profile in the master's database that matches the
/// client's active profile by name (case-insensitive, trimmed) and by role
/// after normalizing legacy names ("Gitarzysta" == "Gitara"), but carries a
/// different [profileId]. Returns the matched `profileId`, or `null` when
/// there is no match — the hint sent as `profile_match` then.
Future<String?> findMatchingMasterProfile(
  AppDatabase database, {
  required String profileId,
  required String name,
  required String role,
}) async {
  final normalizedName = name.trim().toLowerCase();
  final normalizedRole = MusicianRole.displayName(role);
  if (normalizedRole.isEmpty) return null;
  final profiles = await database.select(database.musicianProfiles).get();
  for (final profile in profiles) {
    if (profile.profileId == profileId) continue;
    if (profile.name.trim().toLowerCase() != normalizedName) continue;
    if (MusicianRole.displayName(profile.role) != normalizedRole) continue;
    return profile.profileId;
  }
  return null;
}
