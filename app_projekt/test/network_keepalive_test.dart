import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/data/network_message.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

/// Keep-alive and auto-reconnect tests of the BandSync Wi-Fi session.
///
/// The handshake runs in plain `test(...)` with a [ProviderContainer]: the
/// IOWebSocketChannel needs a real dart:io event loop, which the FakeAsync
/// clock of `testWidgets` would block for the client's TCP stream (same
/// pattern as network_profile_match_integration_test.dart). The 15-minute
/// grace window is exercised through the injectable short windows of
/// [MasterServerService] and [ClientConnectionNotifier], which run the exact
/// same code path as the production constants.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('client auto-reconnect', () {
    test(
      'reconnects after an unexpected socket break using the stored token, '
      'without a password prompt',
      () async {
        final server = MasterServerService();
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
        });

        final clientDb = AppDatabase(NativeDatabase.memory());
        addTearDown(() => clientDb.close());

        final notifier = ClientConnectionNotifier();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(clientDb),
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        container.read(clientConnectionProvider);

        String status() {
          final s = notifier.state.value;
          return 'state=${s?.state} err=${s?.errorMessage} sync=${s?.syncState}';
        }

        // First authentication has no stored token: the server answers
        // `password_required` and the client submits the session password.
        await notifier.connectToServer(host: '127.0.0.1', port: port);
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
          diagnostic: status,
        );
        await notifier.submitPassword('abc123');
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.connected,
          diagnostic: status,
        );

        // The first authentication stored the session token for this server.
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('bandsync_token_127.0.0.1_$port'),
          isNotNull,
        );

        // The OS tears the client socket down during sleep: the master keeps
        // its session bookkeeping and issued tokens.
        final clientId = server.clients.single.id;
        await server.closeClientSocket(clientId);

        // The client notices the break and starts auto-reconnecting...
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.reconnecting,
          diagnostic: status,
        );

        // ...and re-authenticates with the stored token: no password prompt.
        var sawAwaitingPassword = false;
        await _until(
          () {
            final state = notifier.state.value?.state;
            if (state == ClientConnectionState.awaitingPassword) {
              sawAwaitingPassword = true;
            }
            return state == ClientConnectionState.connected;
          },
          diagnostic: status,
        );
        expect(
          sawAwaitingPassword,
          isFalse,
          reason: 'a token-based reconnect must not ask for the password',
        );

        // The automatic post-authentication sync runs again after the
        // reconnect, so live data resumes in the background.
        await _until(
          () => notifier.state.value?.syncState == SyncState.success,
          diagnostic: status,
        );

        await notifier.disconnect();
      },
    );

    test('does not auto-reconnect after a manual disconnect', () async {
      final server = MasterServerService();
      final port = await server.start(password: 'abc123', port: 0);
      addTearDown(() async {
        await server.stop();
      });

      final clientDb = AppDatabase(NativeDatabase.memory());
      addTearDown(() => clientDb.close());

      final notifier = ClientConnectionNotifier();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(clientDb),
          clientConnectionProvider.overrideWith(() => notifier),
        ],
      );
      addTearDown(container.dispose);
      container.read(clientConnectionProvider);

      await notifier.connectToServer(host: '127.0.0.1', port: port);
      await _until(
        () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
      );
      await notifier.submitPassword('abc123');
      await _until(
        () => notifier.state.value?.state == ClientConnectionState.connected,
      );

      // The user explicitly chooses "Rozłącz".
      await notifier.disconnect();
      expect(
        notifier.state.value?.state,
        ClientConnectionState.disconnected,
      );
      // The session token is forgotten with a manual disconnect.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('bandsync_token_127.0.0.1_$port'), isNull);

      // No reconnect loop starts: the state stays disconnected well past one
      // retry interval (3 s).
      var sawReconnecting = false;
      for (var i = 0; i < 24; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (notifier.state.value?.state == ClientConnectionState.reconnecting) {
          sawReconnecting = true;
        }
      }
      expect(sawReconnecting, isFalse);
      expect(
        notifier.state.value?.state,
        ClientConnectionState.disconnected,
      );
    });

    test(
      'gives up with a clear message after the grace window without contact',
      () async {
        final server = MasterServerService();
        final port = await server.start(password: 'abc123', port: 0);

        final clientDb = AppDatabase(NativeDatabase.memory());
        addTearDown(() => clientDb.close());

        // Short window: the same code path as the 15-minute production
        // constant, compressed to seconds.
        final notifier = ClientConnectionNotifier(
          reconnectWindow: const Duration(seconds: 4),
        );
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(clientDb),
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        container.read(clientConnectionProvider);

        String status() {
          final s = notifier.state.value;
          return 'state=${s?.state} err=${s?.errorMessage}';
        }

        await notifier.connectToServer(host: '127.0.0.1', port: port);
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
          diagnostic: status,
        );
        await notifier.submitPassword('abc123');
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.connected,
          diagnostic: status,
        );

        // The master goes away entirely: the socket breaks and no retry can
        // reach it anymore.
        await server.stop();

        await _until(
          () => notifier.state.value?.state == ClientConnectionState.reconnecting,
          diagnostic: status,
        );

        // After the 4 s window (plus one retry tick) the client gives up.
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.disconnected,
          diagnostic: status,
        );
        expect(
          notifier.state.value?.errorMessage,
          contains('Utracono połączenie z Masterem'),
        );
      },
    );

    test(
      'onAppResumed keeps a live connection and wakes an in-flight '
      'auto-reconnect',
      () async {
        final server = MasterServerService();
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
        });

        final clientDb = AppDatabase(NativeDatabase.memory());
        addTearDown(() => clientDb.close());

        final notifier = ClientConnectionNotifier();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(clientDb),
            clientConnectionProvider.overrideWith(() => notifier),
          ],
        );
        addTearDown(container.dispose);
        container.read(clientConnectionProvider);

        String status() {
          final s = notifier.state.value;
          return 'state=${s?.state} err=${s?.errorMessage}';
        }

        await notifier.connectToServer(host: '127.0.0.1', port: port);
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
          diagnostic: status,
        );
        await notifier.submitPassword('abc123');
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.connected,
          diagnostic: status,
        );

        // A live connection survives the wake-up check (ping/pong round trip)
        // instead of being needlessly torn down.
        await notifier.onAppResumed();
        expect(
          notifier.state.value?.state,
          ClientConnectionState.connected,
        );

        // A broken connection is re-established right after the wake-up.
        final clientId = server.clients.single.id;
        await server.closeClientSocket(clientId);
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.reconnecting,
          diagnostic: status,
        );
        await notifier.onAppResumed();
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.connected,
          diagnostic: status,
        );

        await notifier.disconnect();
      },
    );
  });

  group('master keep-alive', () {
    test(
      'answers pings with pong and drops silent clients only after the '
      'grace window',
      () async {
        // Short windows: the same sweep code path as the 15-minute production
        // constant, compressed to seconds.
        final server = MasterServerService(
          graceTimeout: const Duration(seconds: 3),
          sweepInterval: const Duration(milliseconds: 500),
        );
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
        });

        final channel = WebSocketChannel.connect(
          Uri.parse('ws://127.0.0.1:$port/'),
        );
        await channel.ready;

        final received = <NetworkMessage>[];
        final subscription = channel.stream.listen((event) {
          final message = NetworkMessage.tryDecode(event);
          if (message != null) received.add(message);
        });
        addTearDown(() async {
          await subscription.cancel();
          await channel.sink.close();
        });

        // ping -> pong.
        channel.sink.add(
          jsonEncode(const NetworkMessage(type: NetworkMessageType.ping).toJson()),
        );
        await _until(
          () => received.any((message) => message.type == NetworkMessageType.pong),
        );

        // An active client (regular pings refresh lastSeen) is kept inside
        // the window...
        final keepAlive = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) {
            channel.sink.add(
              jsonEncode(const NetworkMessage(type: NetworkMessageType.ping).toJson()),
            );
          },
        );
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(
          server.clients,
          hasLength(1),
          reason: 'an active client must not be dropped before the grace window',
        );
        keepAlive.cancel();

        // ...and is dropped once it stays silent longer than the window.
        await _until(() => server.clients.isEmpty);
      },
    );

    test(
      'rebinds after the OS closed the listening socket and keeps issued '
      'tokens',
      () async {
        final server = MasterServerService();
        final port = await server.start(password: 'abc123', port: 0);
        addTearDown(() async {
          await server.stop();
        });

        // A client authenticates with the password and receives a token.
        final channel = WebSocketChannel.connect(
          Uri.parse('ws://127.0.0.1:$port/'),
        );
        await channel.ready;
        final received = <NetworkMessage>[];
        final subscription = channel.stream.listen((event) {
          final message = NetworkMessage.tryDecode(event);
          if (message != null) received.add(message);
        });
        channel.sink.add(
          jsonEncode(
            NetworkMessage(
              type: NetworkMessageType.authRequest,
              payload: {'password': 'abc123', 'deviceName': 'Test', 'role': '?'},
            ).toJson(),
          ),
        );
        await _until(
          () => received.any((message) => message.type == NetworkMessageType.authResponse),
        );
        final token = received
            .firstWhere((message) => message.type == NetworkMessageType.authResponse)
            .payload['token'] as String;
        await subscription.cancel();
        await channel.sink.close();

        // The OS closes the listening socket during sleep.
        await server.closeListeningSocket();
        expect(await server.isSocketAlive(), isFalse);

        // Wake-up: the server re-binds on the same port, preserving the
        // session state.
        final reboundPort = await server.rebind(port: port);
        expect(reboundPort, port);
        expect(await server.isSocketAlive(), isTrue);

        // A new connection authenticates with the stored token (no password).
        final channel2 = WebSocketChannel.connect(
          Uri.parse('ws://127.0.0.1:$port/'),
        );
        await channel2.ready;
        final received2 = <NetworkMessage>[];
        final subscription2 = channel2.stream.listen((event) {
          final message = NetworkMessage.tryDecode(event);
          if (message != null) received2.add(message);
        });
        addTearDown(() async {
          await subscription2.cancel();
          await channel2.sink.close();
        });
        channel2.sink.add(
          jsonEncode(
            NetworkMessage(
              type: NetworkMessageType.authRequest,
              payload: {'token': token},
            ).toJson(),
          ),
        );
        await _until(
          () => received2.any((message) => message.type == NetworkMessageType.authResponse),
        );
        expect(
          received2
              .firstWhere((message) => message.type == NetworkMessageType.authResponse)
              .payload['success'],
          isTrue,
        );
      },
    );
  });
}

/// Polls through real async time until [probe] holds (the WebSocket traffic
/// is real, so a fake clock cannot be used).
Future<void> _until(
  bool Function() probe, {
  String Function()? diagnostic,
}) async {
  var attempts = 0;
  while (!probe() && attempts < 400) {
    attempts++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  final diag = diagnostic;
  final context = diag == null ? '' : '; status: ${diag()}';
  expect(probe(), isTrue, reason: 'the awaited condition was not met in time$context');
}
