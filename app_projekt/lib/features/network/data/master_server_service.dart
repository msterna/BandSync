import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/data/network_message.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/domain/entities/team_note_entry.dart';

/// Snapshot of one device connected to the master server.
class ConnectedClient {
  const ConnectedClient({
    required this.id,
    required this.deviceName,
    required this.role,
    required this.authorized,
    required this.connectedAt,
  });

  final String id;
  final String deviceName;
  final String role;

  /// Whether the device passed session-password / token authentication.
  final bool authorized;
  final DateTime connectedAt;
}

/// Mutable per-connection bookkeeping kept inside [MasterServerService].
class _ClientConnection {
  _ClientConnection({required this.id, required this.channel})
    : lastSeen = DateTime.now();

  final String id;
  final WebSocketChannel channel;
  String deviceName = 'Nieznany klient';
  String role = '?';

  /// The musician profile this client announced in its `auth_request` (the
  /// device's active profile); null when the client has no profile or runs
  /// an older version.
  String? profileId;
  bool authorized = false;

  /// Time of the last message received from this client (any type, `ping`
  /// included). The stale-client sweep drops sessions silent for longer than
  /// the grace timeout; a live client refreshes this with every heartbeat.
  DateTime lastSeen;
}

/// One in-flight sync round on the master: the client that holds the sync
/// lock, the snapshot it uploaded and the conflicts its merge produced. The
/// round completes when the client's `sync_ack` arrives (the master then
/// applies the client's per-layer decisions, broadcasts the agreed snapshot
/// and releases the lock) or when the idle fuse fires.
class _PendingSync {
  _PendingSync({
    required this.clientId,
    required this.requestId,
    required this.snapshot,
    required this.conflicts,
  });

  final String clientId;

  /// Correlation id echoed back to the client in its `sync_payload` reply.
  final String? requestId;

  /// The snapshot the master built from its database during the round — the
  /// state broadcast to the remaining clients once the `sync_ack` arrives.
  final SyncSnapshot snapshot;

  /// Conflicts the master's merge of the uploaded snapshot produced
  /// (per-layer, from the master's perspective: `local` = the master's
  /// version). Waiting for the client's decisions carried by the `sync_ack`.
  final List<SyncConflict> conflicts;
}

/// Raw `sync_request` data of a client waiting in the FIFO queue.
class _QueuedSyncRequest {
  _QueuedSyncRequest({required this.requestId, required this.rawSnapshot});

  final String? requestId;
  final Object? rawSnapshot;
}

/// Local HTTP/WebSocket server that acts as the BandSync master: it verifies
/// the session password, issues persistent session tokens, tracks connected
/// client devices, merges client database snapshots received with
/// `sync_request` into its own database and relays live song/slide updates
/// to every authorized client.
///
/// Database synchronization is serialized with a FIFO queue and a mutex:
/// only one client ([activeSyncClientId]) may run a sync round at a time,
/// every other `sync_request` waits in [_syncQueue] and receives a
/// `sync_queued` status with its position and the active device's name. The
/// lock is released — and the next client started — when the active client's
/// approval (`sync_ack`) arrives, when its socket breaks, or when the idle
/// fuse ([syncLockTimeout], default 3 minutes) fires.
class MasterServerService {
  /// [graceTimeout] is how long a client session may stay silent (no message,
  /// no `pong`) before the sweep drops it; [sweepInterval] is how often that
  /// check runs; [syncLockTimeout] is the safety fuse of the sync mutex. All
  /// default to the protocol constants and are injectable so tests can
  /// exercise the same code path with short windows.
  MasterServerService({
    Duration? graceTimeout,
    Duration? sweepInterval,
    Duration? syncLockTimeout,
  }) : _graceTimeout = graceTimeout ?? connectionGraceTimeout,
       _sweepInterval = sweepInterval ?? staleClientSweepInterval,
       _syncLockTimeout = syncLockTimeout ?? syncLockIdleTimeout;

  /// Preferred port; when busy, the next [maxPortAttempts] ports are tried.
  static const int defaultPort = 8765;
  static const int maxPortAttempts = 10;

  final Duration _graceTimeout;
  final Duration _sweepInterval;
  final Duration _syncLockTimeout;

  final Map<String, _ClientConnection> _clients = {};
  final Set<String> _issuedTokens = {};
  final _uuid = const Uuid();

  Timer? _sweepTimer;
  HttpServer? _server;
  String? _sessionPassword;
  String _sessionName = 'BandSync Master';
  String? _currentSongId;
  int? _currentSlideIndex;

  // -- Sync mutex + FIFO queue -------------------------------------------------

  /// Id of the client currently holding the sync lock (running its sync
  /// round), or null when the lock is free.
  String? _activeSyncClientId;

  /// Client ids waiting for the lock, in arrival order (FIFO).
  final List<String> _syncQueue = [];

  /// The sync round in flight (merge conflicts + uploaded snapshot), keyed
  /// by the client that started it.
  final Map<String, _PendingSync> _pendingSyncs = {};

  /// Safety fuse of the active round: fires [syncLockTimeout] after the
  /// master answered the active client's `sync_request`.
  Timer? _syncLockTimer;

  /// Raw data of the sync requests parked in [_syncQueue], keyed by client
  /// id, so the round can be replayed for the next client in line.
  final Map<String, _QueuedSyncRequest> _pendingRequests = {};

  /// Aggregated team notes per song: `songId` -> author key -> entry. The
  /// author key is the participant's active `profileId` (or a synthetic
  /// per-connection id when no profile was announced), so one entry per
  /// musician survives reconnects of the same device.
  final Map<String, Map<String, TeamNoteEntry>> _teamNotes = {};

  /// Maps a connected client id to the author key of its current note
  /// contribution, so leaving participants can be removed from every song.
  final Map<String, String> _clientAuthorKeys = {};

  /// Invoked whenever the client list or live state changes.
  void Function()? onStatusChanged;

  /// Invoked whenever the aggregated team notes of a song change (a
  /// `note_update` arrives, a participant joins or leaves). The Riverpod
  /// layer feeds it into the shared `teamNotesProvider`, so the device
  /// hosting the master renders the same "Notatki zespołu" card as clients.
  void Function(String songId, List<TeamNoteEntry> notes)? onTeamNotesChanged;

  /// Builds the full database snapshot sent in reply to `sync_request`.
  /// Set by the Riverpod layer through [configureSync].
  Future<SyncSnapshot>? Function()? snapshotBuilder;

  /// Merges a client's snapshot into the master database before the reply
  /// snapshot is built. Set by the Riverpod layer through [configureSync].
  /// The returned result carries the conflicts the merge produced — the
  /// master parks them in the pending sync record until the client's
  /// `sync_ack` delivers the user's decisions.
  Future<DatabaseSyncResult?> Function(
    SyncSnapshot snapshot, {
    String? protectedProfileId,
  })?
  snapshotMerger;

  /// Applies the decisions a client sent with `sync_ack` to the conflicts the
  /// master's merge produced for its snapshot (side inversion included — see
  /// [DatabaseSyncService.applyClientResolutions]). Set through
  /// [configureSync].
  Future<void> Function(
    List<SyncConflict> conflicts,
    List<dynamic> resolutions,
    String? protectedProfileId,
  )?
  resolutionApplier;

  /// Applies a `live_song_upsert` received from a client directly into the
  /// master database — one transaction, no conflict round, no sync lock —
  /// exactly as `DatabaseSyncService.applyLiveSongUpsert` does. The
  /// protected profile (this device's active one) is supplied by the
  /// Riverpod layer inside the closure. Set through [configureSync].
  Future<void> Function({
    required SyncSongBundle song,
    required List<SyncNoteBundle> notes,
    String? originProfileId,
  })?
  liveSongUpsertApplier;

  /// Applies a `live_song_delete` received from a client: removes the songs
  /// cascade-style from the master database (`DatabaseSyncService.
  /// applyLiveSongDelete`). Set through [configureSync].
  Future<void> Function(List<String> songIds)? liveSongDeleteApplier;

  /// Looks up a musician profile in the master database that matches the
  /// client's active profile (`profileId`, `name`, `role`) by name and role
  /// (case-insensitive, trimmed) but carries a different `profileId`. Returns
  /// the matched `profileId`, or `null` when there is no match. Set by the
  /// Riverpod layer.
  Future<String?> Function({
    required String profileId,
    required String name,
    required String role,
  })? profileMatcher;

  /// Installs the sync snapshot producer and the client-snapshot merger used
  /// when answering `sync_request` messages.
  void configureSync({
    required Future<SyncSnapshot>? Function()? builder,
    Future<DatabaseSyncResult?> Function(
      SyncSnapshot snapshot, {
      String? protectedProfileId,
    })?
    merger,
    Future<void> Function(
      List<SyncConflict> conflicts,
      List<dynamic> resolutions,
      String? protectedProfileId,
    )?
    resolutionApplier,
    Future<void> Function({
      required SyncSongBundle song,
      required List<SyncNoteBundle> notes,
      String? originProfileId,
    })?
    liveUpsertApplier,
    Future<void> Function(List<String> songIds)? liveDeleteApplier,
  }) {
    snapshotBuilder = builder;
    snapshotMerger = merger;
    this.resolutionApplier = resolutionApplier;
    liveSongUpsertApplier = liveUpsertApplier;
    liveSongDeleteApplier = liveDeleteApplier;
  }

  bool get isRunning => _server != null;
  int? get port => _server?.port;
  String get sessionName => _sessionName;
  String? get currentSongId => _currentSongId;
  int? get currentSlideIndex => _currentSlideIndex;

  // -- Sync queue introspection (master UI / tests) ---------------------------

  /// Id of the client holding the sync lock, null when it is free.
  String? get activeSyncClientId => _activeSyncClientId;

  /// Number of clients waiting in the FIFO sync queue.
  int get syncQueueLength => _syncQueue.length;

  /// `true` while a client is synchronizing (the lock is held).
  bool get isSyncLocked => _activeSyncClientId != null;

  /// Invoked whenever the sync lock or the FIFO queue changes (a client
  /// starts, approves, disconnects or times out), so the master UI can show
  /// the sync progress.
  void Function()? onSyncQueueChanged;

  /// Records the song opened on the device hosting the server so the live
  /// state can be re-published to clients that connect later. A new song
  /// starts at the first slide, so the live slide index is cleared.
  void setCurrentLiveSong(String songId) {
    _currentSongId = songId;
    _currentSlideIndex = null;
    onStatusChanged?.call();
  }

  /// Records the slide index currently shown on the device hosting the
  /// server.
  void setCurrentLiveSlide(int slideIndex) {
    _currentSlideIndex = slideIndex;
    onStatusChanged?.call();
  }

  // -- Team notes aggregation -------------------------------------------------

  /// The aggregated team notes of [songId] (empty when nobody contributed).
  List<TeamNoteEntry> teamNotesForSong(String songId) =>
      _teamNotes[songId]?.values.toList() ?? const [];

  /// Records a `note_update` from the connected client [clientId]: replaces
  /// that participant's entry for [songId] (an empty note removes it) and
  /// re-broadcasts the song's aggregation to every authorized client. The
  /// author key is the announced `profileId` when present, otherwise the
  /// connection id (a device without an active profile still gets one slot).
  void recordNoteUpdate({
    required String clientId,
    required String songId,
    String? profileId,
    required String name,
    required String role,
    required String note,
  }) {
    final connection = _clients[clientId];
    if (connection == null || !connection.authorized) return;
    final authorKey =
        (profileId == null || profileId.isEmpty) ? clientId : profileId;
    _clientAuthorKeys[clientId] = authorKey;
    _applyNoteUpdate(
      authorKey: authorKey,
      profileId: (profileId == null || profileId.isEmpty) ? null : profileId,
      songId: songId,
      name: name,
      role: role,
      note: note,
    );
  }

  /// Records the note of the device hosting the master itself (it is not a
  /// member of [_clients]): same aggregation and broadcast as
  /// [recordNoteUpdate], keyed by its active `profileId`.
  void recordLocalNoteUpdate({
    required String songId,
    required String profileId,
    required String name,
    required String role,
    required String note,
  }) {
    _applyNoteUpdate(
      authorKey: profileId,
      profileId: profileId,
      songId: songId,
      name: name,
      role: role,
      note: note,
    );
  }

  /// Applies one author's note for [songId] to the aggregation and, when
  /// anything changed, broadcasts `team_notes` for the song and notifies
  /// [onTeamNotesChanged] (the master device's own UI).
  void _applyNoteUpdate({
    required String authorKey,
    String? profileId,
    required String songId,
    required String name,
    required String role,
    required String note,
  }) {
    final songNotes = _teamNotes.putIfAbsent(songId, () => {});
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      songNotes.remove(authorKey);
    } else {
      final entry = TeamNoteEntry(
        profileId: profileId,
        name: name,
        role: role,
        note: trimmed,
      );
      if (songNotes[authorKey] == entry) return; // no change, no broadcast
      songNotes[authorKey] = entry;
    }

    _broadcastTeamNotes(songId);
    onTeamNotesChanged?.call(songId, teamNotesForSong(songId));
  }

  /// Sends the current aggregation of [songId] as a `team_notes` message to
  /// every authorized client.
  void _broadcastTeamNotes(String songId) {
    final encoded = jsonEncode({
      'type': NetworkMessageType.teamNotes,
      'payload': {
        'songId': songId,
        'notes': teamNotesForSong(songId)
            .map((entry) => entry.toJson())
            .toList(),
      },
    });
    for (final client in _clients.values) {
      if (client.authorized) client.channel.sink.add(encoded);
    }
  }

  /// Removes every note contribution of the client [clientId] (it left the
  /// session) and re-broadcasts each affected song's aggregation.
  void _removeClientNotes(String clientId) {
    final authorKey = _clientAuthorKeys.remove(clientId);
    if (authorKey == null) return;
    for (final songId in _teamNotes.keys.toList()) {
      if (_teamNotes[songId]?.remove(authorKey) != null) {
        _broadcastTeamNotes(songId);
        onTeamNotesChanged?.call(songId, teamNotesForSong(songId));
      }
    }
  }

  /// Re-broadcasts the aggregation of [songId] to every authorized client
  /// (used when a participant joins or the live song switches, so late
  /// arrivals catch up with what is already known).
  void broadcastTeamNotes(String songId) {
    _broadcastTeamNotes(songId);
  }

  /// Drops the team-notes aggregation of [songId] (a live deletion removed
  /// the song) and re-broadcasts the now-empty card, so no client keeps
  /// rendering notes of a song that no longer exists.
  void dropTeamNotesForSong(String songId) {
    if (_teamNotes.remove(songId) == null) return;
    _broadcastTeamNotes(songId);
    onTeamNotesChanged?.call(songId, const []);
  }

  List<ConnectedClient> get clients {
    final snapshots = _clients.values
        .map(
          (client) => ConnectedClient(
            id: client.id,
            deviceName: client.deviceName,
            role: client.role,
            authorized: client.authorized,
            connectedAt: _connectedAt[client.id] ?? DateTime.now(),
          ),
        )
        .toList()
      ..sort((a, b) => a.connectedAt.compareTo(b.connectedAt));
    return snapshots;
  }

  final Map<String, DateTime> _connectedAt = {};

  /// Binds the server on [defaultPort] (or the first free port up to
  /// [maxPortAttempts] further) on any IPv4 interface and returns the port
  /// actually used. When [port] is given, that exact port is used instead
  /// (`0` = OS-assigned ephemeral port, handy for tests) after a single
  /// bind attempt.
  Future<int> start({
    required String password,
    String sessionName = 'BandSync Master',
    int? port,
  }) async {
    if (isRunning) {
      throw StateError('Serwer Master jest już uruchomiony');
    }
    _sessionPassword = password;
    _sessionName = sessionName;
    _clients.clear();
    _connectedAt.clear();
    _issuedTokens.clear();
    _teamNotes.clear();
    _clientAuthorKeys.clear();
    _currentSongId = null;
    _currentSlideIndex = null;

    HttpServer? server;
    final attempts = port == null ? maxPortAttempts : 1;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        server = await shelf_io.serve(
          _buildHandler(),
          InternetAddress.anyIPv4,
          port ?? defaultPort + attempt,
        );
        break;
      } catch (_) {
        // Port busy — try the next one.
      }
    }
    if (server == null) {
      throw StateError(
        port == null
            ? 'Nie udało się uruchomić serwera na żadnym z portów '
                '$defaultPort-${defaultPort + maxPortAttempts - 1}'
            : 'Nie udało się uruchomić serwera na porcie $port',
      );
    }
    _server = server;
    // Periodically drop client sessions that went silent for longer than the
    // grace timeout (e.g. a device whose socket the OS closed during sleep
    // without the stream ever reporting done).
    _sweepTimer?.cancel();
    _sweepTimer = Timer.periodic(_sweepInterval, (_) => _sweepStaleClients());
    onStatusChanged?.call();
    return server.port;
  }

  /// Closes every client connection, stops the HTTP server and forgets all
  /// issued tokens.
  Future<void> stop() async {
    _stopSweep();
    final server = _server;
    _server = null;
    if (server == null) return;
    for (final client in _clients.values.toList()) {
      await client.channel.sink.close();
    }
    _clients.clear();
    _connectedAt.clear();
    _issuedTokens.clear();
    _teamNotes.clear();
    _clientAuthorKeys.clear();
    _currentSongId = null;
    _currentSlideIndex = null;
    _resetSyncQueueState();
    await server.close(force: true);
    onStatusChanged?.call();
  }

  /// Drops every trace of the sync mutex, the FIFO queue and the pending
  /// rounds — used when the server stops or re-binds and all client sockets
  /// are gone with it.
  void _resetSyncQueueState() {
    _syncLockTimer?.cancel();
    _syncLockTimer = null;
    _activeSyncClientId = null;
    _syncQueue.clear();
    _pendingSyncs.clear();
    _pendingRequests.clear();
  }

  Handler _buildHandler() {
    final webSocketConnect = webSocketHandler(
      (channel, subprotocol) => _onConnection(channel),
    );
    return (Request request) async {
      // Plain HTTP health probe: lets a second machine confirm server reachability
      // in a browser at http://<master-ip>:<port>/health.
      final isUpgrade = request.headers['upgrade']?.toLowerCase() == 'websocket';
      if (request.method == 'GET' &&
          request.url.path.endsWith('health') &&
          !isUpgrade) {
        return Response.ok(
          'BandSync master OK session=$_sessionName clients=${_clients.length}\n',
          headers: {'content-type': 'text/plain; charset=utf-8'},
        );
      }
      final response = await webSocketConnect(request);
      return response;
    };
  }

  void _onConnection(WebSocketChannel channel) {
    final connection = _ClientConnection(
      id: _uuid.v4(),
      channel: channel,
    );
    _clients[connection.id] = connection;
    _connectedAt[connection.id] = DateTime.now();
    // No unsolicited greeting here: the client sends its first
    // `auth_request` immediately, and every `auth_response` is correlated to
    // the request that produced it (via the echoed `requestId`). An
    // uncorrelated "password_required" greeting used to be indistinguishable
    // from a reply, so a reply to the first request could complete the
    // pending future of a second one and the real success reply was dropped.
    onStatusChanged?.call();

    connection.channel.stream.listen(
      (event) => _handleMessage(connection, event),
      onDone: () => _removeConnection(connection),
      onError: (_) => _removeConnection(connection),
      cancelOnError: true,
    );
  }

  void _removeConnection(_ClientConnection connection, {bool closeChannel = false}) {
    final removed = _clients.remove(connection.id);
    _connectedAt.remove(connection.id);
    // The participant left: drop its note contributions so the "Notatki
    // zespołu" cards of the remaining devices refresh.
    _removeClientNotes(connection.id);
    // The participant left mid-sync: release the sync mutex (or drop it from
    // the queue) so the next client is not blocked by a dead socket.
    final releasedLock = _dropSyncClient(connection.id);
    if (closeChannel) {
      // Closing the socket makes the client notice the break on its side and
      // start auto-reconnecting (it still holds its session token).
      unawaitedGuarded(connection.channel.sink.close());
    }
    if (removed != null || releasedLock) onStatusChanged?.call();
  }

  /// Drops [clientId] from the sync bookkeeping. When the client held the
  /// sync lock, the lock is released immediately and the next queued client
  /// starts its round. Returns `true` when anything changed.
  bool _dropSyncClient(String clientId) {
    var changed = false;
    if (_activeSyncClientId == clientId) {
      _activeSyncClientId = null;
      _syncLockTimer?.cancel();
      _syncLockTimer = null;
      changed = true;
      _startNextSync();
    } else if (_syncQueue.remove(clientId)) {
      changed = true;
    }
    if (_pendingSyncs.remove(clientId) != null) changed = true;
    if (_pendingRequests.remove(clientId) != null) changed = true;
    if (changed) onSyncQueueChanged?.call();
    return changed;
  }

  void _handleMessage(_ClientConnection connection, Object? raw) {
    final message = NetworkMessage.tryDecode(raw);
    if (message == null) return;

    // Any message from the client counts as contact: it refreshes the
    // timestamp the stale-client sweep compares against.
    connection.lastSeen = DateTime.now();

    switch (message.type) {
      case NetworkMessageType.authRequest:
        _handleAuthRequest(connection, message);
      case NetworkMessageType.liveSongChanged:
      case NetworkMessageType.liveSlideChanged:
        _handleLiveMessage(connection, message);
      case NetworkMessageType.liveSongUpsert:
        unawaitedGuarded(_handleLiveSongUpsert(connection, message));
      case NetworkMessageType.liveSongDelete:
        unawaitedGuarded(_handleLiveSongDelete(connection, message));
      case NetworkMessageType.noteUpdate:
        _handleNoteUpdate(connection, message);
      case NetworkMessageType.syncRequest:
        unawaitedGuarded(_handleSyncRequest(connection, message));
      case NetworkMessageType.syncAck:
        unawaitedGuarded(_handleSyncAck(connection, message));
      case NetworkMessageType.ping:
        // Keep-alive probe: answer so the client knows this end is alive.
        connection.channel.sink.add(
          jsonEncode(const NetworkMessage(type: NetworkMessageType.pong).toJson()),
        );
    }
  }

  /// Handles `note_update`: records the participant's note for the song in
  /// the aggregation (the re-broadcast to every client happens inside). The
  /// author identity falls back to what the connection announced in its
  /// `auth_request` when the payload omits it.
  void _handleNoteUpdate(_ClientConnection connection, NetworkMessage message) {
    if (!connection.authorized) return;
    final songId = (message.payload['songId'] as String?)?.trim();
    if (songId == null || songId.isEmpty) return;
    recordNoteUpdate(
      clientId: connection.id,
      songId: songId,
      profileId: (message.payload['profileId'] as String?)?.trim(),
      name: (message.payload['name'] as String?)?.trim() ?? connection.deviceName,
      role: (message.payload['role'] as String?)?.trim() ?? connection.role,
      note: message.payload['note'] as String? ?? '',
    );
  }

  /// Drops every client session silent for longer than the grace timeout and
  /// closes its socket, so the affected client starts auto-reconnecting.
  void _sweepStaleClients() {
    final now = DateTime.now();
    for (final client in _clients.values.toList()) {
      if (now.difference(client.lastSeen) > _graceTimeout) {
        _removeConnection(client, closeChannel: true);
      }
    }
  }

  void _stopSweep() {
    _sweepTimer?.cancel();
    _sweepTimer = null;
  }

  /// Closes the socket of one connected client (by [clientId] from
  /// [clients]) without clearing its session bookkeeping or issued tokens —
  /// models the OS tearing a single connection down during sleep. The client
  /// sees the break and can re-authenticate with its stored token.
  Future<void> closeClientSocket(String clientId) async {
    final connection = _clients[clientId];
    if (connection == null) return;
    await connection.channel.sink.close();
  }

  /// Probes the listening socket with a local TCP connect to detect that the
  /// OS closed it while the device slept. Returns `false` when the server is
  /// not running or nothing answers on its port anymore.
  Future<bool> isSocketAlive() async {
    final port = _server?.port;
    if (port == null) return false;
    try {
      final socket = await Socket.connect(
        '127.0.0.1',
        port,
        timeout: const Duration(seconds: 2),
      );
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Closes only the listening socket, keeping the session state (password,
  /// name, issued tokens) intact — models what happens when the OS tears the
  /// server socket down during sleep. [rebind] restores service afterwards.
  Future<void> closeListeningSocket() async {
    final server = _server;
    _server = null;
    if (server == null) return;
    await server.close(force: true);
  }

  /// Re-binds the HTTP server on [port] after the OS closed the socket during
  /// sleep, preserving the session password, name and issued tokens so
  /// already-authorized clients can re-authenticate with their stored token.
  /// Existing client sockets are dead together with the old server, so they
  /// are dropped (their sessions and tokens survive). When [port] is no
  /// longer available, the usual default-port scan is used as a fallback.
  Future<int> rebind({required int port}) async {
    _stopSweep();
    final old = _server;
    _server = null;
    if (old != null) {
      try {
        await old.close(force: true);
      } catch (_) {
        // The socket may already be gone.
      }
    }
    for (final client in _clients.values.toList()) {
      await client.channel.sink.close();
    }
    _clients.clear();
    _connectedAt.clear();
    // Every client socket died with the old server; their note contributions
    // come back when they re-authenticate and re-publish.
    _teamNotes.clear();
    _clientAuthorKeys.clear();
    // No socket survives a re-bind, so no sync round can complete either.
    _resetSyncQueueState();

    HttpServer? server;
    try {
      server = await shelf_io.serve(_buildHandler(), InternetAddress.anyIPv4, port);
    } catch (_) {
      // The preferred port is busy again: fall back to the default scan.
      for (var attempt = 0; attempt < maxPortAttempts; attempt++) {
        try {
          server = await shelf_io.serve(
            _buildHandler(),
            InternetAddress.anyIPv4,
            defaultPort + attempt,
          );
          break;
        } catch (_) {
          // Port busy — try the next one.
        }
      }
    }
    if (server == null) {
      throw StateError('Nie udało się przywrócić serwera Master');
    }
    _server = server;
    _sweepTimer?.cancel();
    _sweepTimer = Timer.periodic(_sweepInterval, (_) => _sweepStaleClients());
    onStatusChanged?.call();
    return server.port;
  }

  /// Handles `sync_request` through the FIFO sync mutex: only one client
  /// ([_activeSyncClientId]) may run a sync round at a time, every other
  /// request waits in [_syncQueue] in arrival order and receives a
  /// `sync_queued` status with its position and the active device's name.
  /// The round itself merges the client's snapshot (attached under the
  /// `snapshot` key) into the master database, replies with the full
  /// resulting snapshot and spreads it to the other clients; the lock is
  /// released when the client's `sync_ack` arrives, its socket breaks, or
  /// the idle fuse ([_syncLockTimeout]) fires.
  Future<void> _handleSyncRequest(
    _ClientConnection connection,
    NetworkMessage message,
  ) async {
    if (!connection.authorized) return;

    // Correlation id echoed back in the reply so the requesting client can
    // tell its own response apart from broadcasts meant for other devices.
    final requestId = message.payload['requestId'] as String?;
    final rawSnapshot = message.payload['snapshot'];

    final activeId = _activeSyncClientId;
    if (activeId == null) {
      // The lock is free: this client takes it and starts its round.
      await _runSyncRound(connection, requestId, rawSnapshot);
      return;
    }
    if (activeId == connection.id) {
      // A second request from the client that already holds the lock (e.g.
      // the user pressed "sync now" again): restart the round for it.
      _syncLockTimer?.cancel();
      _syncLockTimer = null;
      _pendingSyncs.remove(connection.id);
      await _runSyncRound(connection, requestId, rawSnapshot);
      return;
    }
    // Someone else is synchronizing: queue this client behind them and
    // remember the request so the round can be replayed when the lock frees.
    if (!_syncQueue.contains(connection.id)) {
      _syncQueue.add(connection.id);
    }
    _pendingRequests[connection.id] = _QueuedSyncRequest(
      requestId: requestId,
      rawSnapshot: rawSnapshot,
    );
    _sendSyncQueued(connection);
    onSyncQueueChanged?.call();
  }

  /// Runs one sync round for [connection] while holding the sync lock:
  /// merges the uploaded snapshot, builds the resulting snapshot, parks the
  /// merge conflicts in the pending record awaiting `sync_ack`, replies to
  /// the requester and broadcasts the snapshot to the remaining clients.
  Future<void> _runSyncRound(
    _ClientConnection connection,
    String? requestId,
    Object? rawSnapshot,
  ) async {
    _activeSyncClientId = connection.id;
    _syncQueue.remove(connection.id);
    _pendingSyncs.remove(connection.id);
    onSyncQueueChanged?.call();

    // 1. Merge the client's snapshot into the master database (best effort:
    //    a malformed payload must not break the sync round trip). The
    //    client's active profile is protected from automatic note overwrite
    //    (its own notes go through the Warstwa C conflict instead).
    List<SyncConflict> conflicts = const [];
    if (rawSnapshot is Map && snapshotMerger != null) {
      try {
        final result = await snapshotMerger!(
          SyncSnapshot.fromJson(Map<String, dynamic>.from(rawSnapshot)),
          protectedProfileId: connection.profileId,
        );
        conflicts = result?.conflicts ?? const [];
      } catch (_) {
        // Ignore a failing merge; the master still answers below.
      }
    }

    // 2. Build the full resulting snapshot; fall back to an empty snapshot
    //    when no builder is configured or it fails.
    SyncSnapshot snapshot;
    try {
      snapshot =
          await snapshotBuilder?.call() ?? SyncSnapshot(sentAt: DateTime.now());
    } catch (_) {
      snapshot = SyncSnapshot(sentAt: DateTime.now());
    }

    // 3. Park the round's conflicts until the client approves. When the
    //    merge produced no conflicts the client acks on its own right away,
    //    so this record usually lives only for a moment.
    _pendingSyncs[connection.id] = _PendingSync(
      clientId: connection.id,
      requestId: requestId,
      snapshot: snapshot,
      conflicts: conflicts,
    );

    // 4. Reply to the requester and spread the merged database to the other
    //    authorized clients. The echoed `requestId` lets the requesting
    //    client match the payload against its own pending sync; other
    //    clients merge it as a background update.
    final encoded = jsonEncode({
      'type': NetworkMessageType.syncPayload,
      'payload': {
        'status': 'ok',
        'data': snapshot.toJson(),
        'requestId': ?requestId,
      },
    });
    connection.channel.sink.add(encoded);
    for (final client in _clients.values) {
      if (client.authorized && client.id != connection.id) {
        client.channel.sink.add(encoded);
      }
    }

    // 5. Start the idle fuse: a client that never acks (app killed, user
    //    walked away from the conflict screen) must not block the band.
    _syncLockTimer?.cancel();
    _syncLockTimer = Timer(_syncLockTimeout, _releaseSyncLock);
  }

  /// Handles `sync_ack` from the active client: the client approved the sync
  /// round — its conflict-screen decisions (if any) are applied to the master
  /// database here — after which the agreed snapshot is broadcast to every
  /// remaining client, the sync lock is released and the next queued client
  /// starts its round automatically.
  Future<void> _handleSyncAck(
    _ClientConnection connection,
    NetworkMessage message,
  ) async {
    if (!connection.authorized) return;
    // A stale ack from a client that no longer holds the lock is ignored.
    if (_activeSyncClientId != connection.id) return;

    final pending = _pendingSyncs.remove(connection.id);
    _syncLockTimer?.cancel();
    _syncLockTimer = null;

    var agreed = pending?.snapshot;
    if (pending != null && pending.conflicts.isNotEmpty) {
      final resolutions = message.payload['resolutions'];
      if (resolutions is List) {
        await _applyClientResolutions(
          pending,
          resolutions,
          connection.profileId,
        );
      }
      // The decisions changed the master database: the remaining clients
      // must receive the freshly rebuilt state, not the pre-resolution one.
      try {
        agreed = await snapshotBuilder?.call() ?? pending.snapshot;
      } catch (_) {
        agreed = pending.snapshot;
      }
    }

    // Broadcast the agreed snapshot to every remaining client. Carries no
    // requestId: recipients merge it in the background (echo-loop
    // protection — their own conflict dialogs are never re-opened).
    if (agreed != null) {
      try {
        broadcastSyncPayload(agreed);
      } catch (_) {
        // Best effort: a failed broadcast must not hold the lock.
      }
    }

    _releaseSyncLock();
  }

  /// Releases the sync lock and automatically starts the round for the next
  /// client waiting in the FIFO queue (if any).
  void _releaseSyncLock() {
    if (_activeSyncClientId == null) return;
    _activeSyncClientId = null;
    _syncLockTimer?.cancel();
    _syncLockTimer = null;
    _pendingSyncs.clear();
    _startNextSync();
    onSyncQueueChanged?.call();
  }

  /// Starts the sync round for the client at the head of the FIFO queue.
  /// Clients whose socket died meanwhile are skipped.
  void _startNextSync() {
    while (_syncQueue.isNotEmpty) {
      final nextId = _syncQueue.first;
      final nextConnection = _clients[nextId];
      if (nextConnection == null || !nextConnection.authorized) {
        _syncQueue.removeAt(0);
        continue;
      }
      final queued = _pendingRequests[nextId];
      _pendingRequests.remove(nextId);
      _syncQueue.removeAt(0);
      if (queued == null) {
        // The queued client vanished before its request could be picked up.
        continue;
      }
      unawaitedGuarded(
        _runSyncRound(nextConnection, queued.requestId, queued.rawSnapshot),
      );
      return;
    }
  }

  /// Tells the queued client [connection] that its sync request is waiting
  /// behind another device: carries the 1-based queue position and the
  /// active device's name (plus its profile id) so the client UI can render
  /// "Oczekiwanie na zakończenie synchronizacji urządzenia: …".
  void _sendSyncQueued(_ClientConnection connection) {
    final position = _syncQueue.indexOf(connection.id) + 1;
    final activeConnection = _activeSyncClientId == null
        ? null
        : _clients[_activeSyncClientId!];
    connection.channel.sink.add(
      jsonEncode({
        'type': NetworkMessageType.syncQueued,
        'payload': {
          'queuePosition': position <= 0 ? 1 : position,
          'activeDeviceName':
              activeConnection?.deviceName ?? 'urządzenie Master',
          'activeProfileId': ?activeConnection?.profileId,
        },
      }),
    );
  }

  /// Applies the conflict decisions the client sent with `sync_ack` to the
  /// conflicts the master's own merge produced for this round.
  ///
  /// The wire values carry the CLIENT's perspective ('local' = the client's
  /// device, 'remote' = the master), while the master's [SyncConflict] object
  /// is the mirror image (local = master, remote = client's uploaded bundle)
  /// — so every decision is inverted here:
  ///  * text 'local'     → write the client's bundle over the master's song;
  ///  * text 'remote'    → keep the master's version (no-op);
  ///  * text 'create_new'→ insert the client's bundle as a separate song
  ///    under a new UUID (its layers B and C are skipped, both songs live on);
  ///  * chord 'add_new'  → insert the client's chord set as a new row;
  ///  * chord 'replace'  → overwrite the master's set identified by
  ///    (key, capo), merging the profile assignments; falls back to
  ///    'add_new' when no local set matches;
  ///  * chord 'skip'     → no-op;
  ///  * note 'keep_local'→ write the client's note over the master's;
  ///  * note 'use_remote'→ keep the master's note (no-op);
  ///  * note 'merge_both'→ join both notes with a separator.
  /// Deferred Warstwa C notes (other profiles' notes for this song, held in
  /// [SyncConflict.remoteNotes]) are merged newest-wins afterwards, except
  /// for the 'create_new' text decision.
  Future<void> _applyClientResolutions(
    _PendingSync pending,
    List<dynamic> resolutions,
    String? protectedProfileId,
  ) async {
    final applier = resolutionApplier;
    if (applier == null) return;
    try {
      await applier(pending.conflicts, resolutions, protectedProfileId);
    } catch (_) {
      // A failing application must not hold the sync lock: the release in
      // _handleSyncAck runs regardless.
    }
  }

  /// Sends a `sync_payload` carrying [snapshot] to every authorized client.
  void broadcastSyncPayload(SyncSnapshot snapshot) {
    final encoded = jsonEncode({
      'type': NetworkMessageType.syncPayload,
      'payload': {'status': 'ok', 'data': snapshot.toJson()},
    });
    for (final client in _clients.values) {
      if (client.authorized) client.channel.sink.add(encoded);
    }
  }

  /// Forwards an already encoded live message to every authorized client.
  /// Used by the master UI when the device hosting the server opens a song
  /// or changes the live slide.
  void broadcastLiveMessage(NetworkMessage message) {
    for (final client in _clients.values) {
      if (client.authorized) {
        client.channel.sink.add(jsonEncode(message.toJson()));
      }
    }
  }

  void _handleAuthRequest(_ClientConnection connection, NetworkMessage message) {
    final token = message.payload['token'] as String?;
    final password = message.payload['password'] as String?;
    // Correlation id echoed back in the reply so the client can tell this
    // answer apart from replies to its other (earlier or later) requests.
    // Pre-update clients do not send one; the reply then carries none, and
    // their answer-less matching still works.
    final requestId = message.payload['requestId'] as String?;
    final deviceName = (message.payload['deviceName'] as String?)?.trim();
    final role = (message.payload['role'] as String?)?.trim();
    final profileId = (message.payload['profileId'] as String?)?.trim();
    if (deviceName != null && deviceName.isNotEmpty) {
      connection.deviceName = deviceName;
    }
    if (role != null && role.isNotEmpty) {
      connection.role = role;
    }
    if (profileId != null && profileId.isNotEmpty) {
      // Remembered so the sync merger can protect this profile's own notes
      // from automatic overwrites (Warstwa C conflict handling).
      connection.profileId = profileId;
    }

    String? issuedToken;
    String? reason;
    if (token != null && _issuedTokens.contains(token)) {
      // Previously authorized device reconnecting with its stored token.
      issuedToken = token;
    } else if (password == null) {
      reason = 'password_required';
    } else if (password == _sessionPassword) {
      issuedToken = _uuid.v4();
      _issuedTokens.add(issuedToken);
    } else {
      reason = 'invalid_password';
    }

    final success = issuedToken != null;
    connection.authorized = success;
    connection.channel.sink.add(
      jsonEncode({
        'type': NetworkMessageType.authResponse,
        'payload': {
          'success': success,
          'token': ?issuedToken,
          'reason': ?reason,
          'sessionName': _sessionName,
          'requestId': ?requestId,
          // The connection id assigned to this client: the master stamps the
          // `live_song_*` relays it forwards with `originClientId`, so the
          // client can recognise (and ignore) its own echo.
          'clientId': connection.id,
        },
      }),
    );
    onStatusChanged?.call();

    // A newly authorized participant catches up with the team notes of the
    // song currently shown live (if any); it re-publishes its own note in
    // reaction to the `live_song_changed` broadcast that follows.
    if (success) {
      final liveSongId = _currentSongId;
      if (liveSongId != null) broadcastTeamNotes(liveSongId);
    }

    // An authorized client that announced its active profile gets a
    // profile-matching verdict: a `profile_match` hint when the master
    // database already holds a profile with the same name and role under a
    // different id (the client can offer to merge into it), or a
    // `profile_match_clear` otherwise. The verdict always arrives after the
    // `auth_response` and before the client is allowed to upload its
    // snapshot, so a duplicate profile can never reach the master database
    // ahead of the user's decision.
    if (success && profileId != null && profileId.isNotEmpty) {
      unawaitedGuarded(_sendProfileMatchVerdict(connection, profileId));
    }
  }

  /// Checks the master database for a profile matching the client's active
  /// profile by name and role (case-insensitive) and sends the verdict:
  /// `profile_match` when found under a different id, `profile_match_clear`
  /// when there is nothing to merge into.
  Future<void> _sendProfileMatchVerdict(
    _ClientConnection connection,
    String profileId,
  ) async {
    final matcher = profileMatcher;
    if (matcher == null) {
      _sendProfileMatchClear(connection);
      return;
    }
    final name = connection.deviceName;
    final role = connection.role;
    if (name == 'Nieznany klient' || role == '?') {
      _sendProfileMatchClear(connection);
      return;
    }
    String? matched;
    try {
      matched = await matcher(profileId: profileId, name: name, role: role);
    } catch (_) {
      // A failing lookup must never break the connection: fall back to the
      // "no match" verdict so the client sync is not left waiting.
      matched = null;
    }
    if (!connection.authorized) return;
    if (matched == null || matched == profileId) {
      _sendProfileMatchClear(connection);
      return;
    }
    connection.channel.sink.add(
      jsonEncode({
        'type': NetworkMessageType.profileMatch,
        'payload': {
          'matchedProfileId': matched,
          'name': name,
          'role': role,
        },
      }),
    );
  }

  /// Sends the "no matching profile" verdict to [connection].
  void _sendProfileMatchClear(_ClientConnection connection) {
    if (!connection.authorized) return;
    connection.channel.sink.add(
      jsonEncode({'type': NetworkMessageType.profileMatchClear, 'payload': {}}),
    );
  }

  void _handleLiveMessage(_ClientConnection connection, NetworkMessage message) {
    if (!connection.authorized) return;
    final songChanged = message.type == NetworkMessageType.liveSongChanged;
    if (songChanged) {
      _currentSongId = message.payload['songId'] as String?;
      _currentSlideIndex = null;
    } else {
      _currentSongId = message.payload['songId'] as String? ?? _currentSongId;
      final slideIndex = message.payload['slideIndex'];
      _currentSlideIndex = slideIndex is int ? slideIndex : int.tryParse('$slideIndex');
    }
    _relay(message, originId: connection.id);
    // The live song switched: refresh every client's "Notatki zespołu" card
    // with the aggregation already known for that song (each client also
    // re-publishes its own note in reaction to the change).
    if (songChanged) {
      final liveSongId = _currentSongId;
      if (liveSongId != null) broadcastTeamNotes(liveSongId);
    }
    onStatusChanged?.call();
  }

  /// Forwards a live message to every other authorized client.
  void _relay(NetworkMessage message, {required String originId}) {
    final encoded = jsonEncode(message.toJson());
    for (final client in _clients.values) {
      if (client.authorized && client.id != originId) {
        client.channel.sink.add(encoded);
      }
    }
  }

  /// Handles `live_song_upsert` from [connection]: a mid-session song edit.
  /// Writes the carried package straight into the master database (no
  /// conflict round, no sync lock), relays it to every other authorized
  /// client — stamped with the originating connection id so no client can
  /// mistake the relay for its own edit — and refreshes the song's team
  /// notes.
  Future<void> _handleLiveSongUpsert(
    _ClientConnection connection,
    NetworkMessage message,
  ) async {
    if (!connection.authorized) return;
    final rawSong = message.payload['song'];
    if (rawSong is! Map) return;
    final SyncSongBundle song;
    final List<SyncNoteBundle> notes;
    try {
      song = SyncSongBundle.fromJson(Map<String, dynamic>.from(rawSong));
      final rawNotes = message.payload['notes'];
      notes = rawNotes is List
          ? rawNotes
                .whereType<Map>()
                .map(
                  (row) => SyncNoteBundle.fromJson(
                    Map<String, dynamic>.from(row),
                  ),
                )
                .toList()
          : const <SyncNoteBundle>[];
    } catch (_) {
      // A malformed package is dropped: no point relaying garbage.
      return;
    }

    final applier = liveSongUpsertApplier;
    if (applier != null) {
      try {
        await applier(
          song: song,
          notes: notes,
          originProfileId: (message.payload['originProfileId'] as String?)
              ?.trim(),
        );
      } catch (_) {
        // The master's own write failed (its database diverges until the
        // next full sync round); the other clients can still apply it.
      }
    }

    _relay(
      NetworkMessage(
        type: NetworkMessageType.liveSongUpsert,
        payload: {...message.payload, 'originClientId': connection.id},
      ),
      originId: connection.id,
    );
    // Refresh every client's "Notatki zespołu" card for the song.
    broadcastTeamNotes(song.id);
  }

  /// Handles `live_song_delete` from [connection]: removes the songs
  /// cascade-style from the master database, relays the deletion to every
  /// other authorized client (stamped with the originating connection id)
  /// and drops the deleted songs from the team-notes aggregation.
  Future<void> _handleLiveSongDelete(
    _ClientConnection connection,
    NetworkMessage message,
  ) async {
    if (!connection.authorized) return;
    final rawIds = message.payload['songIds'];
    if (rawIds is! List) return;
    final songIds = rawIds.whereType<String>().where((id) => id.isNotEmpty).toList();
    if (songIds.isEmpty) return;

    final applier = liveSongDeleteApplier;
    if (applier != null) {
      try {
        await applier(songIds);
      } catch (_) {
        // As above: the relay still helps the other clients.
      }
    }

    _relay(
      NetworkMessage(
        type: NetworkMessageType.liveSongDelete,
        payload: {...message.payload, 'originClientId': connection.id},
      ),
      originId: connection.id,
    );

    for (final songId in songIds) {
      dropTeamNotesForSong(songId);
    }
  }
}
/// Fire-and-forget helper for best-effort async server operations.
void unawaitedGuarded(Future<void> future) {
  future.catchError((_) {});
}
