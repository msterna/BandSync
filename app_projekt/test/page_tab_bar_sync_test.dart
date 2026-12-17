// PageTabBar / landing-card synchronization tests:
//
// Every musician role view opens on its middle (or right) card via
// `PageController(initialPage: 1)`. The bottom PageTabBar must highlight the
// matching tab from the very first frame. Before the fix it fell back to page
// 0: `controller.page` is only readable after the first layout pass, and the
// initial offset is applied during layout via a non-notifying `correctPixels`,
// so the bar's AnimatedBuilder never re-ran with the real page. (In the full
// views an async settings provider resolving after frame 1 happened to rebuild
// the bar and mask the bug — that is why these tests assert on frame 1, right
// after `pumpWidget`, before any settle.)
//
// The active tab is the one whose TextButton is disabled (onPressed == null);
// tapping an inactive label animates the page view and moves the highlight.
// drift exports its own `isNull`/`isNotNull` query operators and a `Column`
// DSL class — hide them so the matcher versions (and Flutter's Column) win.
import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/draggable_page_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/drummer_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/guitarist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/instrumentalist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/sound_engineer_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/violinist_view.dart';

SongModel _fixtureSong() {
  return SongModel(
    id: 'tab-sync-song-1',
    title: 'Testowy utwór',
    lyrics: 'Zwrotka testowa',
    bpm: 120,
    timeSignature: '4/4',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

/// The TextButton of the tab labelled [label] inside the bottom PageTabBar.
Finder _tab(String label) {
  final text = find.descendant(
    of: find.byType(PageTabBar),
    matching: find.text(label),
  );
  return find.ancestor(of: text, matching: find.byType(TextButton));
}

TextButton _tabWidget(WidgetTester tester, String label) {
  final finder = _tab(label);
  expect(finder, findsOneWidget, reason: 'tab "$label" in PageTabBar');
  return tester.widget<TextButton>(finder);
}

/// The active tab is the one whose button is disabled (onPressed == null).
void expectActiveTab(WidgetTester tester, String label) {
  expect(
    _tabWidget(tester, label).onPressed,
    isNull,
    reason: 'tab "$label" should be highlighted',
  );
}

void expectInactiveTab(WidgetTester tester, String label) {
  expect(
    _tabWidget(tester, label).onPressed,
    isNotNull,
    reason: 'tab "$label" should not be highlighted',
  );
}

/// Pumps [view] over an in-memory database with empty SharedPreferences, so
/// the settings providers resolve to their defaults (bottom tab bar visible,
/// medium font size) and no metronome auto-start is stored.
///
/// Deliberately does NOT settle: the caller asserts on the very first frame,
/// before any async provider transition can rebuild the tab bar and mask a
/// wrong initial highlight.
Future<void> _pumpRoleView(WidgetTester tester, Widget view) async {
  final database = AppDatabase(NativeDatabase.memory());
  addTearDown(database.close);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: Scaffold(body: view),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Every test builds its own in-memory database; silence drift's warning.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('PageTabBar first-frame contract', () {
    testWidgets(
        'highlights controller.initialPage on the first frame, before any '
        'user interaction', (tester) async {
      final controller = PageController(initialPage: 1);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: DraggablePageView(
                    controller: controller,
                    children: const [SizedBox(), SizedBox(), SizedBox()],
                  ),
                ),
                PageTabBar(
                  controller: controller,
                  labels: const ['Tekst', 'Akordy', 'Notatki'],
                  pageCount: 3,
                ),
              ],
            ),
          ),
        ),
      );

      // Frame 1: the tab matching initialPage is already highlighted, even
      // though controller.page only becomes readable after layout.
      expectActiveTab(tester, 'Akordy');
      expectInactiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');

      // Still correct once everything has settled.
      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Akordy');

      // Programmatic navigation moves the highlight. (Not awaited: in widget
      // tests the animation future only completes once frames are pumped, so
      // awaiting it here would deadlock — pumpAndSettle drives the animation.)
      controller.animateToPage(
        2,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
      );
      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Notatki');
      expectInactiveTab(tester, 'Akordy');
    });
  });

  group('PageTabBar highlights the landing card (index 1) on open', () {
    testWidgets('Gitara: Akordy is active right after opening', (tester) async {
      await _pumpRoleView(
        tester,
        GuitaristView(
          song: _fixtureSong(),
          chordSets: const [],
          activeProfile: null,
        ),
      );

      // Frame 1 — no flicker to the first tab.
      expectActiveTab(tester, 'Akordy');
      expectInactiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');

      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Akordy');

      // Tapping Tekst moves the highlight to it.
      await tester.tap(_tab('Tekst'));
      await tester.pumpAndSettle();

      expectActiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Akordy');
    });

    testWidgets('Instrument: Akordy is active right after opening', (
      tester,
    ) async {
      await _pumpRoleView(
        tester,
        InstrumentalistView(
          song: _fixtureSong(),
          chordSets: const [],
          activeProfile: null,
        ),
      );

      expectActiveTab(tester, 'Akordy');
      expectInactiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');

      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Akordy');

      await tester.tap(_tab('Tekst'));
      await tester.pumpAndSettle();

      expectActiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Akordy');
    });

    testWidgets('Perkusja: Metronom is active right after opening', (
      tester,
    ) async {
      await _pumpRoleView(
        tester,
        DrummerView(song: _fixtureSong(), activeProfile: null),
      );

      expectActiveTab(tester, 'Metronom');
      expectInactiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');

      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Metronom');

      await tester.tap(_tab('Tekst'));
      await tester.pumpAndSettle();

      expectActiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Metronom');
    });

    testWidgets('Skrzypce: Tytuł is active right after opening', (
      tester,
    ) async {
      await _pumpRoleView(
        tester,
        ViolinistView(
          song: _fixtureSong(),
          chordSets: const [],
          activeProfile: null,
        ),
      );

      expectActiveTab(tester, 'Tytuł');
      expectInactiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');

      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Tytuł');

      await tester.tap(_tab('Tekst'));
      await tester.pumpAndSettle();

      expectActiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Tytuł');
    });

    testWidgets('Realizator: Notatki is active right after opening', (
      tester,
    ) async {
      await _pumpRoleView(
        tester,
        SoundEngineerView(song: _fixtureSong(), activeProfile: null),
      );

      expectActiveTab(tester, 'Notatki');
      expectInactiveTab(tester, 'Tekst');

      await tester.pumpAndSettle();
      expectActiveTab(tester, 'Notatki');

      await tester.tap(_tab('Tekst'));
      await tester.pumpAndSettle();

      expectActiveTab(tester, 'Tekst');
      expectInactiveTab(tester, 'Notatki');
    });
  });
}
