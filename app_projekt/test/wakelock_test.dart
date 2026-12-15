// Wake-lock (wakelock_plus) tests:
//
//  * `keepScreenOnProvider` persists the "Podtrzymuj włączony ekran"
//    setting in SharedPreferences under `keep_screen_on` and defaults to
//    `true` (the screen must stay on during a live set);
//  * `WakeLockManager` (app root) enables the wake-lock when the setting
//    resolves, follows every switch, and re-applies it after
//    `AppLifecycleState.resumed`, so returning from the background never
//    loses the lock;
//  * the settings screen shows the switch, and toggling it persists the
//    value and drives the wake-lock on/off.
//
// `WakelockPlus` calls are verified through a fake platform interface
// (the static `WakelockPlus` API delegates to the swappable
// `wakelockPlusPlatformInstance`): no platform channel is needed, which is
// exactly what happens in widget tests and on web.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/settings/presentation/screens/settings_screen.dart';
import 'package:app_projekt/main.dart';

/// Records every `toggle` call instead of talking to a platform channel.
class FakeWakelockPlatform extends WakelockPlusPlatformInterface {
  final List<bool> toggles = <bool>[];

  @override
  Future<void> toggle({required bool enable}) async {
    toggles.add(enable);
  }

  @override
  Future<bool> get enabled async => toggles.isEmpty ? false : toggles.last;
}

/// Installs a [FakeWakelockPlatform] as the wake-lock platform instance for
/// the duration of the current test and restores the original afterwards.
FakeWakelockPlatform installFakeWakelock() {
  final original = wakelockPlusPlatformInstance;
  final fake = FakeWakelockPlatform();
  wakelockPlusPlatformInstance = fake;
  addTearDown(() {
    wakelockPlusPlatformInstance = original;
  });
  return fake;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // A fresh empty SharedPreferences store per test.
    SharedPreferences.setMockInitialValues(const {});
    // Every test that constructs an in-memory database silences drift's
    // "database class instantiated multiple times" warning.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('keepScreenOnProvider', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('defaults to true when nothing was stored', () async {
      final value = await container.read(keepScreenOnProvider.future);
      expect(value, isTrue);
    });

    test('persists the value in SharedPreferences under keep_screen_on',
        () async {
      await container.read(keepScreenOnProvider.notifier).setValue(false);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('keep_screen_on'), isFalse);
    });

    test('respects a previously stored false value', () async {
      SharedPreferences.setMockInitialValues(const {'keep_screen_on': false});
      final value = await container.read(keepScreenOnProvider.future);
      expect(value, isFalse);
    });

    test('survives a provider container disposal (app restart)', () async {
      await container.read(keepScreenOnProvider.notifier).setValue(false);
      container.dispose();

      container = ProviderContainer();
      final value = await container.read(keepScreenOnProvider.future);
      expect(value, isFalse);
    });
  });

  group('WakeLockManager', () {
    testWidgets(
      'enables the wake-lock at startup when the setting is on by default',
      (tester) async {
        final fake = installFakeWakelock();

        await tester.pumpWidget(
          ProviderScope(
            child: WakeLockManager(
              // A bare tree (no MaterialApp/WidgetsApp): Scaffold needs a
              // Directionality ancestor, normally provided by the app root.
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: Scaffold(body: Text('scena')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(fake.toggles, const [true]);
      },
    );

    testWidgets(
      'disables the wake-lock when the setting switches off and re-enables '
      'it when it switches back on',
      (tester) async {
        final fake = installFakeWakelock();
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: WakeLockManager(
              // A bare tree (no MaterialApp/WidgetsApp): Scaffold needs a
              // Directionality ancestor, normally provided by the app root.
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: Scaffold(body: Text('scena')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(fake.toggles, const [true]);

        await container.read(keepScreenOnProvider.notifier).setValue(false);
        await tester.pumpAndSettle();
        expect(fake.toggles, const [true, false]);

        await container.read(keepScreenOnProvider.notifier).setValue(true);
        await tester.pumpAndSettle();
        expect(fake.toggles, const [true, false, true]);
      },
    );

    testWidgets(
      're-applies the wake-lock after AppLifecycleState.resumed',
      (tester) async {
        final fake = installFakeWakelock();

        await tester.pumpWidget(
          ProviderScope(
            child: WakeLockManager(
              // A bare tree (no MaterialApp/WidgetsApp): Scaffold needs a
              // Directionality ancestor, normally provided by the app root.
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: Scaffold(body: Text('scena')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(fake.toggles, const [true]);

        // Simulate the app going to the background (the screen may lock)
        // and coming back: the lock must be applied again.
        tester
            .binding
            .handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester
            .binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(fake.toggles, const [true, true]);
      },
    );

    testWidgets(
      'keeps the wake-lock off after resume when the setting is off',
      (tester) async {
        SharedPreferences.setMockInitialValues(const {'keep_screen_on': false});
        final fake = installFakeWakelock();

        await tester.pumpWidget(
          ProviderScope(
            child: WakeLockManager(
              // A bare tree (no MaterialApp/WidgetsApp): Scaffold needs a
              // Directionality ancestor, normally provided by the app root.
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: Scaffold(body: Text('scena')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(fake.toggles, const [false]);

        tester
            .binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(fake.toggles, const [false, false]);
      },
    );
  });

  group('SettingsScreen keep-screen-on toggle', () {
    /// The settings screen carries several `SwitchListTile`s (stage edit
    /// lock, the per-profile view toggles), so every finder is scoped to
    /// the "Podtrzymuj włączony ekran" tile through its title text.
    Finder keepScreenOnTile() => find.ancestor(
          of: find.text('Podtrzymuj włączony ekran'),
          matching: find.byType(SwitchListTile),
        );

    /// Pumps the settings screen on top of the real in-memory Drift database
    /// (the screen reads the active musician profile and several
    /// SharedPreferences-backed providers), wrapped in the real
    /// [WakeLockManager] so the switch also drives the wake-lock.
    Future<void> pumpSettings(
      WidgetTester tester, {
      required AppDatabase database,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: WakeLockManager(
            child: MaterialApp.router(
              title: 'BandSync',
              theme: ThemeData(useMaterial3: true),
              routerConfig: GoRouter(
                initialLocation: '/settings',
                routes: [
                  GoRoute(
                    path: '/settings',
                    builder: (context, state) => const SettingsScreen(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'shows the switch on by default and toggling it off persists false '
      'and disables the wake-lock',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(database.close);
        final fake = installFakeWakelock();

        await pumpSettings(tester, database: database);

        expect(find.text('Podtrzymuj włączony ekran'), findsOneWidget);
        expect(
          find.text(
            'Zapobiega automatycznemu blokowaniu ekranu podczas '
            'działania aplikacji',
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<SwitchListTile>(keepScreenOnTile()).value,
          isTrue,
        );
        // The wake-lock was enabled at startup (default on).
        expect(fake.toggles, const [true]);

        await tester.tap(keepScreenOnTile());
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('keep_screen_on'), isFalse);
        expect(
          tester.widget<SwitchListTile>(keepScreenOnTile()).value,
          isFalse,
        );
        expect(fake.toggles, const [true, false]);
      },
    );

    testWidgets(
      'starts off when the setting was previously disabled and toggling it '
      'on enables the wake-lock',
      (tester) async {
        SharedPreferences.setMockInitialValues(const {'keep_screen_on': false});
        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(database.close);
        final fake = installFakeWakelock();

        await pumpSettings(tester, database: database);

        expect(
          tester.widget<SwitchListTile>(keepScreenOnTile()).value,
          isFalse,
        );
        expect(fake.toggles, const [false]);

        await tester.tap(keepScreenOnTile());
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('keep_screen_on'), isTrue);
        expect(fake.toggles, const [false, true]);
      },
    );
  });
}
