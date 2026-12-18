import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/network/data/master_server_service.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/screens/network_session_screen.dart';

/// Tests of the persisted session credentials:
///  * master side — the proposed `BandSync <profile>` name on first run and
///    the one-click restart with remembered name + password;
///  * client side — the session password remembered per master, used
///    automatically on reconnect and replaced when the master changed it.
///
/// The connection tests run in plain `test(...)` with a [ProviderContainer]:
/// the IOWebSocketChannel needs a real dart:io event loop, which the
/// FakeAsync clock of `testWidgets` would block for the client's TCP stream
/// (same pattern as network_keepalive_test.dart). The screen tests use
/// `testWidgets` but never start a real server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('defaultMasterSessionName', () {
    test('proposes BandSync <profile> for a named profile', () {
      expect(defaultMasterSessionName('Kasia'), 'BandSync Kasia');
    });

    test('trims the profile name', () {
      expect(defaultMasterSessionName('  Kasia  '), 'BandSync Kasia');
    });

    test('falls back to BandSync Master without a usable profile name', () {
      expect(defaultMasterSessionName(null), 'BandSync Master');
      expect(defaultMasterSessionName(''), 'BandSync Master');
      expect(defaultMasterSessionName('   '), 'BandSync Master');
    });
  });

  group('master session defaults', () {
    test(
      'persists the confirmed name and password when the server starts, '
      'and updates them on a later start with edited values',
      () async {
        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(() => database.close());

        final repository = MusicianProfileRepositoryImpl(database: database);
        final profile = await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Kasia'),
        );
        await repository.setActiveProfile(profile.profileId);

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
        );
        addTearDown(container.dispose);

        // First run: nothing saved yet, so the proposal comes from the
        // active profile.
        final defaults = await container.read(
          masterSessionDefaultsProvider.future,
        );
        expect(defaults.name, isNull);
        expect(defaults.password, isNull);
        final proposed = defaultMasterSessionName(profile.name);
        expect(proposed, 'BandSync Kasia');

        // The user confirms the proposed name and a password: starting the
        // server makes them the persisted defaults.
        final notifier = container.read(masterServerProvider.notifier);
        await notifier.start(password: 'abc123', sessionName: proposed);
        await _until(
          () => notifier.state.value?.isRunning == true,
          diagnostic: () => 'state=${notifier.state}',
        );

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('master_session_name'), 'BandSync Kasia');
        expect(prefs.getString('master_session_password'), 'abc123');

        // A later start with edited values updates the defaults again.
        await notifier.stop();
        await _until(() => notifier.state.value?.isRunning == false);
        await notifier.start(password: 'xyz789', sessionName: 'Moja sesja');
        await _until(
          () => notifier.state.value?.isRunning == true,
          diagnostic: () => 'state=${notifier.state}',
        );
        expect(prefs.getString('master_session_name'), 'Moja sesja');
        expect(prefs.getString('master_session_password'), 'xyz789');

        await notifier.stop();
      },
    );
  });

  group('NetworkSessionScreen master fields', () {
    testWidgets(
      'proposes BandSync <profile> when no master name is saved yet',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(() => database.close());

        final repository = MusicianProfileRepositoryImpl(database: database);
        final profile = await repository.createProfile(
          MusicianProfileEntity.newProfile(role: 'Wokal', name: 'Kasia'),
        );
        await repository.setActiveProfile(profile.profileId);

        await _pumpScreen(tester, database);
        await _switchToMasterMode(tester);

        // The name field carries the profile-based proposal; the password
        // field is still empty (nothing was ever saved).
        expect(find.widgetWithText(TextField, 'BandSync Kasia'), findsOneWidget);
        final passwordField = tester.widget<TextField>(
          find.byWidgetPredicate(
            (widget) => widget is TextField &&
                widget.decoration?.labelText == 'Hasło sesji (4–6 znaków)',
          ),
        );
        expect(passwordField.controller?.text, isEmpty);
      },
    );

    testWidgets(
      'pre-fills the persisted name and password on reopen',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'master_session_name': 'Moja sesja',
          'master_session_password': 'xyz789',
        });

        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(() => database.close());

        await _pumpScreen(tester, database);
        await _switchToMasterMode(tester);

        expect(find.widgetWithText(TextField, 'Moja sesja'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'xyz789'), findsOneWidget);
      },
    );
  });

  group('client remembered password', () {
    test(
      'reconnects without a prompt after the master restarts with the same password',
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

        // First connection: no remembered password yet, so the user enters
        // it (the dialog is driven by the UI; here submitPassword directly).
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

        // The successful password authentication was remembered for this
        // master.
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('bandsync_password_127.0.0.1_$port'), 'abc123');

        // The user disconnects (the session token is forgotten) and the
        // master restarts, losing its issued tokens.
        await notifier.disconnect();
        await server.stop();
        final restarted = MasterServerService();
        addTearDown(() async {
          await restarted.stop();
        });
        final samePort = await restarted.start(password: 'abc123', port: port);
        expect(samePort, port);

        // Reconnecting to the same master: the remembered password
        // authenticates automatically — no password prompt at all.
        var sawAwaitingPassword = false;
        await notifier.connectToServer(host: '127.0.0.1', port: port);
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
          reason: 'the remembered password must reconnect without a prompt',
        );

        await notifier.disconnect();
      },
    );

    test(
      'falls back to the prompt and updates the stored value when the master changed its password',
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

        // First connection stores the password.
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

        // The master restarts with a new session password.
        await notifier.disconnect();
        await server.stop();
        final restarted = MasterServerService();
        addTearDown(() async {
          await restarted.stop();
        });
        await restarted.start(password: 'xyz789', port: port);

        // The remembered password is stale now: the automatic retry fails,
        // the stored value is cleared as wrong and the user prompt appears.
        await notifier.connectToServer(host: '127.0.0.1', port: port);
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.awaitingPassword,
          diagnostic: status,
        );
        expect(
          notifier.state.value?.errorMessage,
          'Nieprawidłowe hasło sesji.',
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('bandsync_password_127.0.0.1_$port'), isNull);

        // The user enters the new password; it becomes the remembered one.
        await notifier.submitPassword('xyz789');
        await _until(
          () => notifier.state.value?.state == ClientConnectionState.connected,
          diagnostic: status,
        );
        expect(prefs.getString('bandsync_password_127.0.0.1_$port'), 'xyz789');

        await notifier.disconnect();
      },
    );
  });
}

/// Builds a fresh router for every test (a shared GoRouter would carry the
/// navigation state over between tests).
GoRouter _createRouter() {
  return GoRouter(
    initialLocation: '/network',
    routes: [
      GoRoute(
        path: '/network',
        builder: (context, state) => const NetworkSessionScreen(),
      ),
      GoRoute(
        path: '/network/conflicts',
        builder: (context, state) => const Scaffold(body: Text('CONFLICTS')),
      ),
    ],
  );
}

/// Pumps the network screen on top of a real in-memory Drift database.
Future<void> _pumpScreen(WidgetTester tester, AppDatabase database) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp.router(
        title: 'BandSync',
        theme: ThemeData(useMaterial3: true),
        routerConfig: _createRouter(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps the "Master" segment of the mode switcher and settles.
Future<void> _switchToMasterMode(WidgetTester tester) async {
  await tester.tap(find.text('Master'));
  await tester.pumpAndSettle();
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
