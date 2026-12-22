import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:app_projekt/features/network/data/database_sync_service.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/data/network_message.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';

const password = 'secret';

/// FIFO sync-queue and mutex tests of `MasterServerService`.
///
/// The three "devices" are raw WebSocket clients speaking the wire protocol
/// directly (no `ClientConnectionNotifier`), so the test controls exactly who
/// holds the sync lock and when the approvals arrive. The handshake runs in a
/// plain `test(...)`: the IOWebSocketChannel needs a real dart:io event loop
/// (same pattern as network_keepalive_test.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Starts a master with stub sync callbacks on an ephemeral port; the
  /// merger reports no conflicts, the builder an empty snapshot.
  Future<(MasterServerService, int)> startServer({
    Duration? syncLockTimeout,
  }) async {
    final server = MasterServerService(syncLockTimeout: syncLockTimeout);
    server.configureSync(
      builder: () async => SyncSnapshot(sentAt: DateTime.now()),
      merger: (snapshot, {protectedProfileId}) async => null,
    );
    final port = await server.start(password: password, port: 0);
    addTearDown(() async => server.stop());
    return (server, port);
  }

  group('master FIFO sync queue', () {
    test(
      'client 1 holds the lock while clients 2 and 3 get sync_queued with '
      'their position and the active device name; each sync_ack broadcasts '
      'the snapshot, releases the lock and starts the next queued client',
      () async {
        final (server, port) = await startServer();

        final client1 = _RawClient('Telefon Janka', port);
        final client2 = _RawClient('iPad Basisty', port);
        final client3 = _RawClient('Laptop Wokalu', port);
        addTearDown(() async {
          await client1.close();
          await client2.close();
          await client3.close();
        });
        await _authorize(client1);
        await _authorize(client2);
        await _authorize(client3);

        // Client 1 syncs first: it takes the lock and gets its own reply.
        client1.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-1',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        final reply1 = await client1.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-1',
        );
        expect(reply1.payload['status'], 'ok');
        expect(server.isSyncLocked, isTrue);
        expect(server.activeSyncClientId, clientIdOf(server, 'Telefon Janka'));

        // Client 2 arrives during the round: it queues behind client 1 and
        // learns its position plus the active device's name.
        client2.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-2',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        final queued2 = await client2.waitFor(NetworkMessageType.syncQueued);
        expect(queued2.payload['queuePosition'], 1);
        expect(queued2.payload['activeDeviceName'], 'Telefon Janka');
        expect(server.syncQueueLength, 1);

        // Client 3 queues behind client 2 (FIFO order).
        client3.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-3',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        final queued3 = await client3.waitFor(NetworkMessageType.syncQueued);
        expect(queued3.payload['queuePosition'], 2);
        expect(queued3.payload['activeDeviceName'], 'Telefon Janka');
        expect(server.syncQueueLength, 2);

        // Client 2 receives client 1's round as a background broadcast, but
        // its OWN sync reply must not arrive while client 1 runs its round.
        expect(
          client2.countOf(
            NetworkMessageType.syncPayload,
            where: (payload) => payload['requestId'] == 'req-2',
          ),
          0,
          reason: 'client 2 must not receive its own sync reply before '
              'client 1 approves the round',
        );

        // Client 1 approves: the master spreads the snapshot to the other
        // clients, releases the lock and automatically starts client 2's
        // round.
        client1.send(NetworkMessageType.syncAck, {'resolutions': <dynamic>[]});

        await client3.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == null,
        );
        final reply2 = await client2.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-2',
        );
        expect(reply2.payload['status'], 'ok');
        expect(server.activeSyncClientId, clientIdOf(server, 'iPad Basisty'));
        expect(server.syncQueueLength, 1, reason: 'client 3 still waits');

        // Client 2's approval starts client 3: the queue drains in order.
        client2.send(NetworkMessageType.syncAck, {'resolutions': <dynamic>[]});
        final reply3 = await client3.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-3',
        );
        expect(reply3.payload['status'], 'ok');
        expect(server.activeSyncClientId, clientIdOf(server, 'Laptop Wokalu'));
        expect(server.syncQueueLength, 0);
        expect(server.isSyncLocked, isTrue);
      },
    );

    test(
      'sync_ack with resolutions applies them on the master before the '
      'lock is released',
      () async {
        final server = MasterServerService();
        // The merger reports one conflict so the master parks a pending
        // round and waits for the client's decisions.
        server.configureSync(
          builder: () async => SyncSnapshot(sentAt: DateTime.now()),
          merger: (snapshot, {protectedProfileId}) async =>
              DatabaseSyncResult(conflicts: [_conflict()]),
        );
        List<dynamic>? appliedResolutions;
        server.resolutionApplier = (conflicts, resolutions, protectedProfileId) async {
          appliedResolutions = resolutions;
        };
        final port = await server.start(password: password, port: 0);
        addTearDown(() async => server.stop());

        final client = _RawClient('Telefon Janka', port);
        addTearDown(client.close);
        await _authorize(client);

        client.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-1',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        await client.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-1',
        );
        expect(server.isSyncLocked, isTrue);

        // The client resolved the Warstwa A conflict as "Wersja B" (remote
        // wins from the client's perspective) and approves the round.
        client.send(NetworkMessageType.syncAck, {
          'resolutions': [
            {
              'songId': 'conflicted-song',
              'text': 'remote',
            },
          ],
        });

        await _until(() => appliedResolutions != null);
        expect(appliedResolutions, hasLength(1));
        final resolution = appliedResolutions!.single as Map;
        expect(resolution['songId'], 'conflicted-song');
        expect(resolution['text'], 'remote');
        // The lock is free again once the decisions were applied.
        await _until(() => !server.isSyncLocked);
      },
    );

    test(
      'the active client socket breaking (onDone) releases the lock at once '
      'and starts the next queued client',
      () async {
        final (server, port) = await startServer();

        final client1 = _RawClient('Telefon Janka', port);
        final client2 = _RawClient('iPad Basisty', port);
        addTearDown(() async {
          await client1.close();
          await client2.close();
        });
        await _authorize(client1);
        await _authorize(client2);

        client1.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-1',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        await client1.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-1',
        );
        client2.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-2',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        await client2.waitFor(NetworkMessageType.syncQueued);
        expect(server.isSyncLocked, isTrue);

        // The OS kills client 1's socket: onDone drops it from the sync
        // bookkeeping and the queued client starts immediately.
        await client1.channel.sink.close();

        final reply2 = await client2.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-2',
        );
        expect(reply2.payload['status'], 'ok');
        expect(server.activeSyncClientId, clientIdOf(server, 'iPad Basisty'));
        expect(server.syncQueueLength, 0);
      },
    );

    test(
      'the sync-lock idle fuse releases a client that never acks and starts '
      'the next queued client',
      () async {
        // Short fuse: the same code path as the 3-minute production
        // constant, compressed to milliseconds.
        final (server, port) = await startServer(
          syncLockTimeout: const Duration(milliseconds: 300),
        );

        final client1 = _RawClient('Telefon Janka', port);
        final client2 = _RawClient('iPad Basisty', port);
        addTearDown(() async {
          await client1.close();
          await client2.close();
        });
        await _authorize(client1);
        await _authorize(client2);

        client1.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-1',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        await client1.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-1',
        );
        client2.send(NetworkMessageType.syncRequest, {
          'requestId': 'req-2',
          'snapshot': SyncSnapshot(sentAt: DateTime.now()).toJson(),
        });
        await client2.waitFor(NetworkMessageType.syncQueued);

        // Client 1 never acks (app killed, conflict screen abandoned): the
        // fuse fires and client 2's round starts on its own.
        final reply2 = await client2.waitFor(
          NetworkMessageType.syncPayload,
          where: (payload) => payload['requestId'] == 'req-2',
          timeout: const Duration(seconds: 5),
        );
        expect(reply2.payload['status'], 'ok');
        // The fuse released the lock and client 2's round is now running.
        expect(server.activeSyncClientId, clientIdOf(server, 'iPad Basisty'));
        // Client 1 is no longer the active sync client — its round ended when
        // the fuse released the lock.
        expect(
          server.activeSyncClientId,
          isNot(clientIdOf(server, 'Telefon Janka')),
        );
      },
    );
  });
}

/// A raw WebSocket "device": sends protocol messages directly and records
/// everything the master pushes to it.
class _RawClient {
  _RawClient(this.deviceName, int port)
    : channel = WebSocketChannel.connect(
        Uri.parse('ws://127.0.0.1:$port'),
      ) {
    _subscription = channel.stream.listen(
      (event) {
        final message = NetworkMessage.tryDecode(event);
        if (message != null) received.add(message);
      },
      onError: (_) {},
    );
  }

  final String deviceName;
  final WebSocketChannel channel;
  final List<NetworkMessage> received = [];
  late final StreamSubscription<dynamic> _subscription;

  void send(String type, [Map<String, dynamic> payload = const {}]) {
    channel.sink.add(jsonEncode({'type': type, 'payload': payload}));
  }

  /// Awaits the first message of [type] (optionally filtered by a payload
  /// predicate) and returns it; fails the test after [timeout].
  Future<NetworkMessage> waitFor(
    String type, {
    bool Function(Map<String, dynamic> payload)? where,
    String? reason,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      for (final message in received) {
        if (message.type != type) continue;
        if (where != null && !where(message.payload)) continue;
        return message;
      }
      if (DateTime.now().isAfter(deadline)) {
        fail(
          'no "$type" message arrived for $deviceName'
          '${reason == null ? '' : ' ($reason)'}'
          ' — received: ${received.map((m) => m.type).toList()}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  /// Number of received messages of [type] (optionally filtered by a
  /// payload predicate).
  int countOf(
    String type, {
    bool Function(Map<String, dynamic> payload)? where,
  }) => received
      .where((m) => m.type == type && (where == null || where(m.payload)))
      .length;

  Future<void> close() async {
    await _subscription.cancel();
    await channel.sink.close();
  }
}

/// Authenticates [client] with the session password and announces its
/// device name (the master echoes the name in `sync_queued`).
Future<void> _authorize(_RawClient client) async {
  final requestId = 'auth-${client.deviceName}';
  client.send(NetworkMessageType.authRequest, {
    'password': password,
    'deviceName': client.deviceName,
    'role': 'Gitara',
    'requestId': requestId,
  });
  final response = await client.waitFor(
    NetworkMessageType.authResponse,
    where: (payload) => payload['requestId'] == requestId,
  );
  expect(
    response.payload['success'],
    isTrue,
    reason: '${client.deviceName}: ${response.payload['reason']}',
  );
}

/// Id of the connected client announcing [deviceName].
String clientIdOf(MasterServerService server, String deviceName) => server
    .clients
    .singleWhere((client) => client.deviceName == deviceName)
    .id;

/// One parkowany konflikt Warstwy A (dla testu `resolutionApplier`).
SyncConflict _conflict() {
  final local = SyncSongBundle(
    id: 'local-song',
    title: 'Wino',
    lyrics: 'lokalny tekst',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 2, 1),
  );
  final remote = SyncSongBundle(
    id: 'remote-song',
    title: 'Wino',
    lyrics: 'zdalny tekst',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 2, 1),
  );
  return SyncConflict(
    songId: 'conflicted-song',
    title: 'Wino',
    local: local,
    remote: remote,
  );
}

/// Polls through real async time until [probe] holds.
Future<void> _until(bool Function() probe) async {
  var attempts = 0;
  while (!probe() && attempts < 400) {
    attempts++;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  expect(probe(), isTrue, reason: 'the awaited condition was not met in time');
}