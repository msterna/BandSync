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