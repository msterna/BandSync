import 'dart:async';

import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/screens/sync_conflict_diff_screen.dart';

/// Widget tests of `SyncConflictDiffScreen`: the three conflict layers are
/// rendered only when they actually dispute, the batch confirm button stays
/// disabled until every disputed layer carries a decision, and confirming
/// sends the whole batch to the master with a single `sync_ack`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
  });

  late AppDatabase db;
  late _FakeClientConnectionNotifier client;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    client = _FakeClientConnectionNotifier();
    addTearDown(() async => db.close());
  });

  // -- Fixtures ---------------------------------------------------------------

  SyncSongBundle bundle(
    String id, {
    String title = 'Utwór',
    String lyrics = 'tekst',
    List<SyncChordSet> chordSets = const [],
    DateTime? updatedAt,
  }) => SyncSongBundle(
    id: id,
    title: title,
    lyrics: lyrics,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: updatedAt ?? DateTime(2026, 2, 1),
    chordSets: chordSets,
  );

  SyncChordSet chordSet(String key, {String chords = 'C|F|G'}) => SyncChordSet(
    key: key,
    capo: 0,
    chords: chords,
    isDefault: true,
  );

  /// A conflict disputing the requested layers. Warstwa A always differs in
  /// lyrics; Warstwa B/C are attached only when their fixtures are given.
  SyncConflict conflict({
    String songId = 'song-x',
    String localLyrics = 'wersja lokalna',
    String remoteLyrics = 'wersja zdalna',
    List<SyncChordSet> localChordSets = const [],
    List<SyncChordSet> remoteChordSets = const [],
    SyncNoteConflict? noteConflict,
  }) => SyncConflict(
    songId: songId,
    title: 'Wino',
    local: bundle(
      'local-$songId',
      lyrics: localLyrics,
      chordSets: localChordSets,
    ),
    remote: bundle(
      'remote-$songId',
      lyrics: remoteLyrics,
      chordSets: remoteChordSets,
    ),
    chordSetConflicts: [
      for (final remoteSet in remoteChordSets)
        SyncChordSetConflict(
          remoteSet: remoteSet,
          localOptions: List.of(localChordSets),
        ),
    ],
    noteConflict: noteConflict,
  );

  SyncConflict fullConflict() => conflict(
    localChordSets: [chordSet('C')],
    remoteChordSets: [chordSet('G', chords: 'G|D|Em')],
    noteConflict: SyncNoteConflict(
      localNote: 'notatka A',
      remoteNote: 'notatka B',
    ),
  );

  // -- Harness ----------------------------------------------------------------

  Future<void> pumpScreen(WidgetTester tester, List<SyncConflict> conflicts) async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clientConnectionProvider.overrideWith(() => client),
      ],
    );
    addTearDown(container.dispose);
    container.read(syncConflictsProvider.notifier).replaceConflicts(conflicts);
    final router = _buildRouter();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    // Open the conflict screen on top of a home route so the stack has a
    // previous entry — the screen pops itself after a successful confirm.
    unawaited(router.push('/network/conflicts'));
    await tester.pumpAndSettle();
  }

  /// Taps a decision button by its label. Decision buttons render as
  /// `OutlinedButton.icon` while unselected, so the widget type disambiguates
  /// them from the identical `Wersja A/B` labels of the version rows. The card
  /// lives in a ListView, so the button is scrolled into view first.
  Future<void> tapDecision(WidgetTester tester, String label) async {
    final finder = find.widgetWithText(OutlinedButton, label);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  // -- Tests ------------------------------------------------------------------

  group('SyncConflictDiffScreen', () {
    testWidgets('empty state when nothing conflicted', (tester) async {
      await pumpScreen(tester, const []);

      expect(find.text('Konflikty synchronizacji'), findsOneWidget);
      expect(
        find.text('Brak konfliktów — wszystkie wersje utworów są zgodne.'),
        findsOneWidget,
      );
      // No batch bar without conflicts.
      expect(find.text('Uzupełnij wszystkie decyzje, aby zatwierdzić'),
          findsNothing);
    });

    testWidgets('renders only the layers that actually dispute', (tester) async {
      // Warstwa A only.
      await pumpScreen(tester, [conflict()]);

      expect(find.text('Warstwa A — Tekst i metadane'), findsOneWidget);
      expect(find.text('Warstwa B — Zestawy akordów'), findsNothing);
      expect(find.text('Warstwa C — Twoje notatki'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());

      // All three layers disputed.
      await pumpScreen(tester, [fullConflict()]);

      expect(find.text('Warstwa A — Tekst i metadane'), findsOneWidget);
      expect(find.text('Warstwa B — Zestawy akordów'), findsOneWidget);
      expect(find.text('Warstwa C — Twoje notatki'), findsOneWidget);
      // Polish UI only — no Cyrillic in any rendered string (the lib/ scan in
      // localization_audit_test.dart is the exhaustive guard; this checks the
      // actually rendered widget tree).
      expect(find.text('Wino'), findsWidgets);
      expectNoCyrillic(tester);
    });

    testWidgets('"Utwórz nowy" hides layers B and C and shows the split hint',
        (tester) async {
      await pumpScreen(tester, [fullConflict()]);
      expect(find.text('Warstwa B — Zestawy akordów'), findsOneWidget);
      expect(find.text('Warstwa C — Twoje notatki'), findsOneWidget);

      await tapDecision(tester, 'Utwórz nowy');

      expect(find.text('Warstwa B — Zestawy akordów'), findsNothing);
      expect(find.text('Warstwa C — Twoje notatki'), findsNothing);
      expect(
        find.textContaining('Warstwy B i C są pomijane dla tej pary'),
        findsOneWidget,
      );
    });

    testWidgets(
        'batch confirm activates only when every disputed layer has a decision',
        (tester) async {
      await pumpScreen(tester, [fullConflict()]);

      // Disabled until every layer is decided.
      expect(
        find.text('Uzupełnij wszystkie decyzje, aby zatwierdzić'),
        findsOneWidget,
      );

      await tapDecision(tester, 'Wersja B (zdalna / Master)'); // Warstwa A.
      expect(
        find.text('Uzupełnij wszystkie decyzje, aby zatwierdzić'),
        findsOneWidget,
        reason: 'Warstwa B i C wciąż bez decyzji',
      );
      expect(find.text('Warstwa B — Zestawy akordów'), findsOneWidget);

      await tapDecision(tester, 'Dodaj jako nowy zestaw'); // Warstwa B.
      expect(
        find.text('Uzupełnij wszystkie decyzje, aby zatwierdzić'),
        findsOneWidget,
        reason: 'Warstwa C wciąż bez decyzji',
      );

      await tapDecision(tester, 'Połącz'); // Warstwa C.
      expect(
        find.text('Zatwierdź wybory i wyślij do Mastera'),
        findsOneWidget,
      );
    });

    testWidgets('confirm sends the whole batch to the master with sync_ack',
        (tester) async {
      final only = conflict();
      await pumpScreen(tester, [only]);

      await tapDecision(tester, 'Wersja B (zdalna / Master)');
      await tester.tap(find.text('Zatwierdź wybory i wyślij do Mastera'));
      await tester.pumpAndSettle();

      // One sync_ack carrying one wire resolution.
      expect(client.sentAcks, hasLength(1));
      final resolution = client.sentAcks.single.single as Map;
      expect(resolution['songId'], 'song-x');
      expect(resolution['text'], 'remote');
      expect(resolution['chordSets'], isEmpty);
      expect(resolution['note'], isNull);
      // Success feedback (the batch bar disappears once conflicts are cleared)
      // and the screen pops back to the previous route.
      expect(
        find.text('Wysłano decyzje konfliktów do Mastera.'),
        findsOneWidget,
      );
      expect(find.text('TEST_STRONA'), findsOneWidget);
    });
  });

  // -- Diff preview: ±2-line trimming, toggle, responsive layout -------------

  group('lyrics diff preview', () {
    // Two change blocks far apart (indices 2 and 9 of 12 lines) so the
    // trimmed preview hides the untouched middle (lines 6–7) and joins the
    // blocks with a `…` separator.
    const longLocal =
        'wiersz 1\nwiersz 2\nSTARY A\nwiersz 4\nwiersz 5\nwiersz 6\n'
        'wiersz 7\nwiersz 8\nwiersz 9\nSTARY B\nwiersz 11\nwiersz 12';
    const longRemote =
        'wiersz 1\nwiersz 2\nNOWY A\nwiersz 4\nwiersz 5\nwiersz 6\n'
        'wiersz 7\nwiersz 8\nwiersz 9\nNOWY B\nwiersz 11\nwiersz 12';
    // Single mid-text change — everything fits, so nothing is trimmed.
    const shortLocal = 'linia 1\nlinia 2\nSTARY A\nlinia 4\nlinia 5';
    const shortRemote = 'linia 1\nlinia 2\nNOWY A\nlinia 4\nlinia 5';

    testWidgets('trims to ±2 context lines and separates distant blocks',
        (tester) async {
      await pumpScreen(tester, [
        conflict(localLyrics: longLocal, remoteLyrics: longRemote),
      ]);

      // Context around both change blocks is kept (once per column).
      expect(find.text('wiersz 1'), findsNWidgets(2));
      expect(find.text('wiersz 2'), findsNWidgets(2));
      expect(find.text('wiersz 4'), findsNWidgets(2));
      expect(find.text('wiersz 5'), findsNWidgets(2));
      expect(find.text('wiersz 8'), findsNWidgets(2));
      expect(find.text('wiersz 9'), findsNWidgets(2));
      // Changed lines stay visible in their own version columns.
      expect(find.text('STARY A'), findsOneWidget);
      expect(find.text('NOWY A'), findsOneWidget);
      expect(find.text('STARY B'), findsOneWidget);
      expect(find.text('NOWY B'), findsOneWidget);
      // The untouched middle is cut and the gap shows a separator per column.
      expect(find.text('wiersz 6'), findsNothing);
      expect(find.text('wiersz 7'), findsNothing);
      expect(find.text('…'), findsNWidgets(2));
      expect(find.text('Pokaż cały tekst'), findsOneWidget);
    });

    testWidgets('toggle expands the full text and collapses back',
        (tester) async {
      // Tall surface so the expanded 14-row columns fit without scrolling.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, [
        conflict(localLyrics: longLocal, remoteLyrics: longRemote),
      ]);
      expect(find.text('wiersz 6'), findsNothing);

      await tester.tap(find.text('Pokaż cały tekst'));
      await tester.pumpAndSettle();

      expect(find.text('Pokaż tylko różnice'), findsOneWidget);
      expect(find.text('Pokaż cały tekst'), findsNothing);
      // Full lyrics of both versions now render, separators are gone.
      expect(find.text('wiersz 6'), findsNWidgets(2));
      expect(find.text('wiersz 7'), findsNWidgets(2));
      expect(find.text('wiersz 12'), findsNWidgets(2));
      expect(find.text('…'), findsNothing);
      // Changed lines keep their highlighting rows.
      expect(find.text('STARY A'), findsOneWidget);
      expect(find.text('NOWY A'), findsOneWidget);

      await tester.tap(find.text('Pokaż tylko różnice'));
      await tester.pumpAndSettle();

      expect(find.text('Pokaż cały tekst'), findsOneWidget);
      expect(find.text('wiersz 6'), findsNothing);
      expect(find.text('…'), findsNWidgets(2));
    });

    testWidgets('no toggle when nothing was trimmed', (tester) async {
      await pumpScreen(tester, [
        conflict(localLyrics: shortLocal, remoteLyrics: shortRemote),
      ]);

      expect(find.text('Pokaż cały tekst'), findsNothing);
      expect(find.text('Pokaż tylko różnice'), findsNothing);
      expect(find.text('linia 1'), findsNWidgets(2));
      expect(find.text('STARY A'), findsOneWidget);
      expect(find.text('NOWY A'), findsOneWidget);
    });

    testWidgets('wide screens place the versions side by side',
        (tester) async {
      // Default 800×600 surface — the preview gets well over 600 px.
      await pumpScreen(tester, [
        conflict(localLyrics: longLocal, remoteLyrics: longRemote),
      ]);

      // The label texts appear three times per side (version row, diff
      // preview column, decision button); the preview column is the second.
      final localLabel = find.text('Wersja A (lokalna)').at(1);
      final remoteLabel = find.text('Wersja B (zdalna / Master)').at(1);
      final localRect = tester.getRect(localLabel);
      final remoteRect = tester.getRect(remoteLabel);
      // Same vertical band, different horizontal bands.
      expect(localRect.top, remoteRect.top);
      expect(localRect.left, lessThan(remoteRect.left));
      expect(localRect.right, lessThanOrEqualTo(remoteRect.left));
    });

    testWidgets('narrow screens stack the versions vertically',
        (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, [
        conflict(localLyrics: longLocal, remoteLyrics: longRemote),
      ]);

      final localLabel = find.text('Wersja A (lokalna)').at(1);
      final remoteLabel = find.text('Wersja B (zdalna / Master)').at(1);
      final localRect = tester.getRect(localLabel);
      final remoteRect = tester.getRect(remoteLabel);
      // Wersja B sits below Wersja A, in the same horizontal band.
      expect(localRect.top, lessThan(remoteRect.top));
      expect(localRect.left, remoteRect.left);
    });
  });
}

/// Minimal app shell: a home page plus the conflict screen at its own route,
/// so the screen behaves as inside the real app (MaterialApp.router + GoRouter).
GoRouter _buildRouter() => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) =>
          const Scaffold(body: Center(child: Text('TEST_STRONA'))),
    ),
    GoRoute(
      path: '/network/conflicts',
      builder: (context, state) => const SyncConflictDiffScreen(),
    ),
  ],
);

/// Fails when any rendered [Text] widget carries a Cyrillic character — the
/// widget-tree complement to the lib/ scan in `localization_audit_test.dart`.
void expectNoCyrillic(WidgetTester tester) {
  final cyrillic = RegExp(r'[\u0400-\u04FF]');
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final data = text.data;
    if (data != null) {
      expect(cyrillic.hasMatch(data), isFalse, reason: 'Cyrylica w: $data');
    }
  }
}

/// Test double for [ClientConnectionNotifier]: reports a connected status
/// without any network and records the `sync_ack` batches instead of sending
/// them.
class _FakeClientConnectionNotifier extends ClientConnectionNotifier {
  final List<List<dynamic>> sentAcks = [];

  @override
  Future<ClientStatus> build() async {
    return const ClientStatus(state: ClientConnectionState.connected);
  }

  @override
  Future<void> sendSyncAckWithResolutions(List<dynamic> resolutions) async {
    sentAcks.add(resolutions);
  }
}