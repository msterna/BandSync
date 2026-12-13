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
  _ClientConnection({required this.id, required this.channel});

  final String id;
  final WebSocketChannel channel;
  String deviceName = 'Nieznany klient';
  String role = '?';
  bool authorized = false;
}

/// Local HTTP/WebSocket server that acts as the BandSync master: it verifies
/// the session password, issues persistent session tokens, tracks connected
/// client devices, merges client database snapshots received with
/// `sync_request` into its own database and relays live song/slide updates
/// to every authorized client.
class MasterServerService {
  MasterServerService();

  /// Preferred port; when busy, the next [maxPortAttempts] ports are tried.
  static const int defaultPort = 8765;
  static const int maxPortAttempts = 10;

  final Map<String, _ClientConnection> _clients = {};
  final Set<String> _issuedTokens = {};
  final _uuid = const Uuid();

  HttpServer? _server;
  String? _sessionPassword;
  String _sessionName = 'BandSync Master';
  String? _currentSongId;
  int? _currentSlideIndex;

  /// Invoked whenever the client list or live state changes.
  void Function()? onStatusChanged;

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
    onStatusChanged?.call();
    return server.port;
  }

  /// Closes every client connection, stops the HTTP server and forgets all
  /// issued tokens.
  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server == null) return;
    for (final client in _clients.values.toList()) {
      await client.channel.sink.close();
    }
    _clients.clear();
    _connectedAt.clear();
    _issuedTokens.clear();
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

  void _removeConnection(_ClientConnection connection) {
    final removed = _clients.remove(connection.id);
    _connectedAt.remove(connection.id);
    if (removed != null) onStatusChanged?.call();
  }

  void _handleMessage(_ClientConnection connection, Object? raw) {
    final message = NetworkMessage.tryDecode(raw);
    if (message == null) return;

    switch (message.type) {
      case NetworkMessageType.authRequest:
        _handleAuthRequest(connection, message);
      case NetworkMessageType.liveSongChanged:
      case NetworkMessageType.liveSlideChanged:
        _handleLiveMessage(connection, message);
      case NetworkMessageType.syncRequest:
        unawaitedGuarded(_handleSyncRequest(connection, message));
    }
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
    if (message.type == NetworkMessageType.liveSongChanged) {
      _currentSongId = message.payload['songId'] as String?;
      _currentSlideIndex = null;
    } else {
      _currentSongId = message.payload['songId'] as String? ?? _currentSongId;
      final slideIndex = message.payload['slideIndex'];
      _currentSlideIndex = slideIndex is int ? slideIndex : int.tryParse('$slideIndex');
    }
    _relay(message, originId: connection.id);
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
