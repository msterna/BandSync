// Settings screen version footer tests:
//
//  * the discreet, centered `Wersja 0.1.1 (2)` line is displayed at the very
//    end of the settings list. The label is not hardcoded in the UI — it is
//    read from the platform through `package_info_plus`
//    (see `appVersionProvider`), which mirrors the `version:` entry in
//    `pubspec.yaml`;
//  * on an Android phone with the classic 3-button navigation bar (48 px
//    bottom inset) the version line still rests above the nav bar when the
//    list is scrolled to the bottom (the list carries the system inset in
//    its bottom padding), the same way the other main screens do — see
//    `android_navigation_bar_test.dart`;
//  * the provider falls back to `Wersja <version>` (no build suffix) when
//    the platform reports an empty build number.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/core/services/app_version_provider.dart';
import 'package:app_projekt/features/settings/presentation/screens/settings_screen.dart';

/// Android phone with a 3-button navigation bar: 412 x 915 logical px,
/// 24 px status bar on top, 48 px navigation bar on the bottom.
const Size _androidSize = Size(412, 915);
const EdgeInsets _androidPadding = EdgeInsets.only(top: 24, bottom: 48);

/// Bottom edge of the safe area: 915 - 48. Nothing may be covered by the
/// navigation bar below this line.
const double _safeBottom = 867.0;

/// Builds a fresh router for every test pointing straight at the settings
/// screen (the settings tiles only navigate on tap, which the tests never
/// do, so the single route is enough for `context.push` to resolve).
GoRouter _createRouter() {
  return GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
}

/// Pumps the settings screen on top of the real in-memory Drift database
/// (the screen reads the active musician profile and several
/// SharedPreferences-backed providers). When [withAndroidInsets] is true
/// the viewport is 412 x 915 and a MediaQuery override (applied in
/// `MaterialApp.router`'s builder, above the router) simulates the Android
/// window insets — on a real phone the window padding lands in BOTH
/// `padding` and `viewPadding`, so the override sets both (SafeArea reads
/// `padding` while `MediaQuery.viewPaddingOf(context)` reads
/// `viewPadding`).
Future<void> _pumpSettings(
  WidgetTester tester, {
  bool withAndroidInsets = false,
  required AppDatabase database,
}) async {
  if (withAndroidInsets) {
    tester.view.physicalSize = _androidSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp.router(
        title: 'BandSync',
        theme: ThemeData(useMaterial3: true),
        routerConfig: _createRouter(),
        builder: (context, child) {
          final content = child!;
          if (!withAndroidInsets) return content;
          return MediaQuery(
            data: MediaQueryData(
              size: _androidSize,
              padding: _androidPadding,
              viewPadding: _androidPadding,
            ),
            child: content,
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test constructs its own in-memory database; silence drift's
    // "database class instantiated multiple times" warning for that.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(const {});
    // Satisfy `PackageInfo.fromPlatform()` without native channels so the
    // version footer resolves in widget tests: the provider formats the
    // mocked values as `Wersja 0.1.1 (2)`.
    PackageInfo.setMockInitialValues(
      appName: 'BandSync',
      packageName: 'io.github.msterna.bandsync',
      version: '0.1.1',
      buildNumber: '2',
      // Required since package_info_plus 10.x; irrelevant to the label.
      buildSignature: '',
    );
  });

  group('SettingsScreen version footer', () {
    testWidgets(
      'shows the centered "Wersja 0.1.1 (2)" line at the end of the list',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _pumpSettings(tester, database: database);

        expect(find.text('Ustawienia'), findsOneWidget);

        // Scroll to the end of the settings list and reveal the version
        // footer (pumped asynchronously by `appVersionProvider`, hence
        // `dragUntilVisible`).
        await tester
            .dragUntilVisible(
              find.text('Wersja 0.1.1 (2)'),
              find.byType(ListView),
              const Offset(0, -300),
            );
        await tester.pumpAndSettle();

        final text = tester.widget<Text>(find.text('Wersja 0.1.1 (2)'));
        expect(text.data, 'Wersja 0.1.1 (2)');
        expect(text.textAlign, TextAlign.center);

        // The footer uses a muted color from the active theme, not the
        // primary text color.
        final colorScheme = Theme.of(tester.element(find.text('Wersja 0.1.1 (2)')))
            .colorScheme;
        expect(
          text.style?.color,
          colorScheme.onSurfaceVariant,
        );

        await database.close();
      },
    );

    testWidgets(
      'on Android (3-button navigation bar) the version line stays above '
      'the nav bar when scrolled to the bottom',
      (tester) async {
        final database = AppDatabase(NativeDatabase.memory());
        await _pumpSettings(tester, withAndroidInsets: true, database: database);

        // Reveal the version footer at the bottom of the list.
        await tester
            .dragUntilVisible(
              find.text('Wersja 0.1.1 (2)'),
              find.byType(ListView),
              const Offset(0, -300),
            );
        await tester.pumpAndSettle();

        // The render box of the version line (element.renderObject walks
        // up to the owning RenderParagraph, whatever the fork's Text
        // widget tree looks like).
        final renderBox = tester.renderObject(find.text('Wersja 0.1.1 (2)'))
            as RenderBox;
        final bottomEdge =
            renderBox.localToGlobal(Offset.zero).dy + renderBox.size.height;
        expect(
          bottomEdge,
          lessThanOrEqualTo(_safeBottom + 0.5),
          reason: 'bottom edge at $bottomEdge px but the safe area ends at '
              '$_safeBottom px — the 3-button navigation bar covers the '
              'version line',
        );

        await database.close();
      },
    );
  });

  group('appVersionProvider', () {
    test('falls back to "Wersja <version>" when the build number is empty',
        () async {
      PackageInfo.setMockInitialValues(
        appName: 'BandSync',
        packageName: 'io.github.msterna.bandsync',
        version: '0.1.1',
        buildNumber: '',
        buildSignature: '',
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(appVersionProvider.future), 'Wersja 0.1.1');
    });
  });
}
