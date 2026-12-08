import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:app_projekt/features/network/data/network_message.dart';

/// Transport-level WebSocket connection to a BandSync master server.
/// Authentication and discovery live in the Riverpod notifiers; this class
/// only owns the channel, message decoding and delivery.
class ClientConnectionService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;

  bool get isConnected => _channel != null;

  /// Opens a WebSocket connection to `ws://[host]:[port]` and forwards every
  /// decodable [NetworkMessage] to [onMessage]. Throws when the connection
  /// cannot be established.
  Future<void> connect({
    required String host,
    required int port,
    required void Function(NetworkMessage message) onMessage,
    required void Function() onDisconnected,
  }) async {
    await disconnect();
    final uri = Uri.parse('ws://${sanitizeHost(host)}:$port/');
    final channel = WebSocketChannel.connect(uri);
    try {
      await channel.ready.timeout(const Duration(seconds: 5));
    } catch (_) {
      await channel.sink.close();
      rethrow;
    }
    _channel = channel;
    _subscription = channel.stream.listen(
      (event) {
        final message = NetworkMessage.tryDecode(event);
        if (message != null) onMessage(message);
      },
      onDone: () {
        _channel = null;
        onDisconnected();
      },
      onError: (_) {
        _channel = null;
        onDisconnected();
      },
      cancelOnError: true,
    );
  }

  /// Makes [host] safe to embed in a WebSocket URI: an IPv6 literal (any
  /// host containing ':') must be wrapped in square brackets `[...]`, and a
  /// trailing interface suffix (e.g. `%en0` on link-local addresses) is
  /// stripped first. Without this, `Uri.parse` throws `FormatException:
  /// Invalid port` for addresses like `fe80::1%en0`.
  static String sanitizeHost(String host) {
    var clean = host;
    if (clean.contains(':')) {
      final percent = clean.indexOf('%');
      if (percent != -1) clean = clean.substring(0, percent);
      if (!clean.startsWith('[')) clean = '[$clean]';
    }
    return clean;
  }

  /// Encodes [message] and sends it to the connected master.
  void send(NetworkMessage message) {
    _channel?.sink.add(jsonEncode(message.toJson()));
  }

  Future<void> disconnect() async {
    final subscription = _subscription;
    final channel = _channel;
    _subscription = null;
    _channel = null;
    await subscription?.cancel();
    await channel?.sink.close();
  }
}
