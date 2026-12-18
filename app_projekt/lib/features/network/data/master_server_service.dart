import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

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
  bool authorized = false;

  /// Time of the last message received from this client (any type, `ping`
  /// included). The stale-client sweep drops sessions silent for longer than
  /// the grace timeout; a live client refreshes this with every heartbeat.
  DateTime lastSeen;
}

/// Local HTTP/WebSocket server that acts as the BandSync master: it verifies
/// the session password, issues persistent session tokens, tracks connected
/// client devices, merges client database snapshots received with
/// `sync_request` into its own database and relays live song/slide updates
/// to every authorized client.
class MasterServerService {
  /// [graceTimeout] is how long a client session may stay silent (no message,
  /// no `pong`) before the sweep drops it; [sweepInterval] is how often that
  /// check runs. Both default to the protocol constants and are injectable so
  /// tests can exercise the same code path with short windows.
  MasterServerService({
    Duration? graceTimeout,
    Duration? sweepInterval,
  }) : _graceTimeout = graceTimeout ?? connectionGraceTimeout,
       _sweepInterval = sweepInterval ?? staleClientSweepInterval;

  /// Preferred port; when busy, the next [maxPortAttempts] ports are tried.
  static const int defaultPort = 8765;
  static const int maxPortAttempts = 10;

  final Duration _graceTimeout;
  final Duration _sweepInterval;

  final Map<String, _ClientConnection> _clients = {};
  final Set<String> _issuedTokens = {};
  final _uuid = const Uuid();

  Timer? _sweepTimer;
  HttpServer? _server;
  String? _sessionPassword;
  String _sessionName = 'BandSync Master';
  String? _currentSongId;
  int? _currentSlideIndex;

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
  Future<void> Function(SyncSnapshot snapshot)? snapshotMerger;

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
    Future<void> Function(SyncSnapshot snapshot)? merger,
  }) {
    snapshotBuilder = builder;
    snapshotMerger = merger;
  }

  bool get isRunning => _server != null;
  int? get port => _server?.port;
  String get sessionName => _sessionName;
  String? get currentSongId => _currentSongId;
  int? get currentSlideIndex => _currentSlideIndex;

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
    await server.close(force: true);
    onStatusChanged?.call();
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
    if (closeChannel) {
      // Closing the socket makes the client notice the break on its side and
      // start auto-reconnecting (it still holds its session token).
      unawaitedGuarded(connection.channel.sink.close());
    }
    if (removed != null) onStatusChanged?.call();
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
      case NetworkMessageType.noteUpdate:
        _handleNoteUpdate(connection, message);
      case NetworkMessageType.syncRequest:
        unawaitedGuarded(_handleSyncRequest(connection, message));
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

  /// Handles `sync_request` in both directions: merges the client's local
  /// snapshot (attached under the `snapshot` key) into the master database,
  /// then replies with the full resulting snapshot and distributes it to the
  /// other connected clients, so songs added on any device reach every
  /// device and the master.
  Future<void> _handleSyncRequest(
    _ClientConnection connection,
    NetworkMessage message,
  ) async {
    if (!connection.authorized) return;

    // Correlation id echoed back in the reply so the requesting client can
    // tell its own response apart from broadcasts meant for other devices.
    final requestId = message.payload['requestId'] as String?;

    // 1. Merge the client's snapshot into the master database (best effort:
    //    a malformed payload must not break the sync round trip).
    final rawSnapshot = message.payload['snapshot'];
    if (rawSnapshot is Map && snapshotMerger != null) {
      try {
        await snapshotMerger!(
          SyncSnapshot.fromJson(Map<String, dynamic>.from(rawSnapshot)),
        );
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

    // 3. Reply to the requester and spread the merged database to the other
    //    authorized clients. The echoed `requestId` lets every recipient
    //    match the payload against its own pending sync; payloads that do
    //    not match are merged as background updates.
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
}
/// Fire-and-forget helper for best-effort async server operations.
void unawaitedGuarded(Future<void> future) {
  future.catchError((_) {});
}
