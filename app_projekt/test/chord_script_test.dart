// Chord-script tests for the `^` (superscript) / `_` (subscript) markers:
//
// 1. Parser unit tests — `G^sus4`, `C^7/G`, stacked `C^7+_d` / `_d^7`,
//    whitespace/newline preservation, lone-marker literals, `hasMarkers`,
//    and the glued-underscore rule (a `_` inside a word, as in the
//    `CHORDS_A` fixtures, stays literal).
// 2. Render tests — a chord sheet with markers renders WidgetSpans inside
//    the card (393 x 852 AUTO), the line never crosses the card margins,
//    stacked blocks keep their column order, and a marker-free sheet stays
//    on the plain single-[TextSpan] path.
// 3. Literal rendering — lyrics (ContinuousLyricsView) keep `^` and `_`
//    as visible characters (the script is chords-only).
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/domain/chord_script_parser.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/chord_script_layout.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/continuous_lyrics_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/guitarist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

// ---------------------------------------------------------------------------
// Parser unit tests
// ---------------------------------------------------------------------------

/// Asserts [tokens] equals the expected token sequence, comparing the
/// concrete token types and their captured strings.
void _expectTokens(List<ChordScriptToken> tokens, List<Object> expected) {
  expect(tokens.length, expected.length,
      reason: 'token count: $tokens');
  for (var i = 0; i < expected.length; i++) {
    final want = expected[i];
    final got = tokens[i];
    expect(got.runtimeType, want.runtimeType, reason: 'token $i type');
    switch (want) {
      case ChordScriptText(:final String text):
        expect((got as ChordScriptText).text, text, reason: 'token $i text');
      case ChordScriptSuperscript(:final String content):
        expect(
            (got as ChordScriptSuperscript).content, content,
            reason: 'token $i content');
      case ChordScriptSubscript(:final String content):
        expect(
            (got as ChordScriptSubscript).content, content,
            reason: 'token $i content');
      case ChordScriptStacked(:final String upper, :final String lower):
        final gotStacked = got as ChordScriptStacked;
        expect(gotStacked.upper, upper, reason: 'token $i upper');
        expect(gotStacked.lower, lower, reason: 'token $i lower');
    }
  }
}

/// Concatenates every [TextSpan] string in [span]'s tree (WidgetSpan
/// children excluded — they render their own [Text] widgets).
String _collectSpanText(InlineSpan span) {
  if (span is TextSpan) {
    final children = span.children;
    if (children == null) return span.text ?? '';
    return (span.text ?? '') +
        children.map(_collectSpanText).join();
  }
  return '';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChordScriptParser.parse', () {
    test('simple superscript: G^sus4', () {
      _expectTokens(ChordScriptParser.parse('G^sus4'), [
        ChordScriptText('G'),
        ChordScriptSuperscript('sus4'),
      ]);
    });

    test('slash breaks the capture: C^7/G', () {
      _expectTokens(ChordScriptParser.parse('C^7/G'), [
        ChordScriptText('C'),
        ChordScriptSuperscript('7'),
        ChordScriptText('/G'),
      ]);
    });

    test('simple subscript: C_e', () {
      _expectTokens(ChordScriptParser.parse('C_e'), [
        ChordScriptText('C'),
        ChordScriptSubscript('e'),
      ]);
    });

    test('subscript attaches to the last chord word: C G_e', () {
      _expectTokens(ChordScriptParser.parse('C G_e'), [
        ChordScriptText('C G'),
        ChordScriptSubscript('e'),
      ]);
    });

    test('`_` glued to a non-chord word stays literal (CHORDS_A)', () {
      // Stored names like the `CHORDS_A` fixtures of the visibility tests
      // must render exactly as saved — a `_` glued to a non-chord word is
      // never a subscript marker.
      _expectTokens(ChordScriptParser.parse('CHORDS_A'), [
        ChordScriptText('CHORDS_A'),
      ]);
      _expectTokens(ChordScriptParser.parse('word_e'), [
        ChordScriptText('word_e'),
      ]);
    });

    test('stacked pair (vertical merge): C^7+_d', () {
      _expectTokens(ChordScriptParser.parse('C^7+_d'), [
        ChordScriptText('C'),
        ChordScriptStacked(upper: '7+', lower: 'd'),
      ]);
    });

    test('stacked pair, marker-first: _d^7', () {
      _expectTokens(ChordScriptParser.parse('_d^7'), [
        ChordScriptStacked(upper: '7', lower: 'd'),
      ]);
    });

    test('stacked with numeric lower: C^7_3', () {
      _expectTokens(ChordScriptParser.parse('C^7_3'), [
        ChordScriptText('C'),
        ChordScriptStacked(upper: '7', lower: '3'),
      ]);
    });

    test('whitespace inside plain runs is preserved verbatim', () {
      _expectTokens(ChordScriptParser.parse('Am G^maj7 Bm7'), [
        ChordScriptText('Am G'),
        ChordScriptSuperscript('maj7'),
        ChordScriptText(' Bm7'),
      ]);
    });

    test('newlines inside plain runs are preserved verbatim', () {
      _expectTokens(ChordScriptParser.parse('Am G\nF^7'), [
        ChordScriptText('Am G\nF'),
        ChordScriptSuperscript('7'),
      ]);
    });

    test('lone markers stay literal characters', () {
      _expectTokens(ChordScriptParser.parse('C _ G'), [
        ChordScriptText('C _ G'),
      ]);
      _expectTokens(ChordScriptParser.parse('C^'), [
        ChordScriptText('C^'),
      ]);
      _expectTokens(ChordScriptParser.parse('Am G^'), [
        ChordScriptText('Am G^'),
      ]);
    });

    test('empty first capture, then a real one: C^^7', () {
      _expectTokens(ChordScriptParser.parse('C^^7'), [
        ChordScriptText('C^'),
        ChordScriptSuperscript('7'),
      ]);
    });

    test('stacked with empty lower stays literal: C^7_', () {
      _expectTokens(ChordScriptParser.parse('C^7_'), [
        ChordScriptText('C'),
        ChordScriptSuperscript('7'),
        ChordScriptText('_'),
      ]);
    });

    test('marker after a slash captures normally: /G^sus4', () {
      _expectTokens(ChordScriptParser.parse('/G^sus4'), [
        ChordScriptText('/G'),
        ChordScriptSuperscript('sus4'),
      ]);
    });

    test('mixed superscript and subscript in one line', () {
      _expectTokens(ChordScriptParser.parse('C^7+_d G_e Am'), [
        ChordScriptText('C'),
        ChordScriptStacked(upper: '7+', lower: 'd'),
        ChordScriptText(' G'),
        ChordScriptSubscript('e'),
        ChordScriptText(' Am'),
      ]);
    });

    test('plain text yields a single text token', () {
      _expectTokens(ChordScriptParser.parse('Am G F E'), [
        ChordScriptText('Am G F E'),
      ]);
    });
  });

  group('ChordScriptParser.hasMarkers', () {
    test('false for marker-free text', () {
      expect(ChordScriptParser.hasMarkers('Am G F E'), isFalse);
      expect(ChordScriptParser.hasMarkers(''), isFalse);
    });

    test('false for lone (unparseable) markers', () {
      expect(ChordScriptParser.hasMarkers('C ^'), isFalse);
      expect(ChordScriptParser.hasMarkers('C _ G'), isFalse);
      expect(ChordScriptParser.hasMarkers('C^'), isFalse);
    });

    test('true for parseable markers', () {
      expect(ChordScriptParser.hasMarkers('G^sus4'), isTrue);
      expect(ChordScriptParser.hasMarkers('C_e'), isTrue);
      expect(ChordScriptParser.hasMarkers('G_e'), isTrue);
      expect(ChordScriptParser.hasMarkers('C^7+_d'), isTrue);
      expect(ChordScriptParser.hasMarkers('Am G^sus4 Bm_e'), isTrue);
    });

    test('false for a `_` glued to a non-chord word (stored names)', () {
      expect(ChordScriptParser.hasMarkers('CHORDS_A'), isFalse);
      expect(ChordScriptParser.hasMarkers('word_e'), isFalse);
      expect(ChordScriptParser.hasMarkers('CHORDS_B1'), isFalse);
    });
  });

  group('ChordScriptLayout placeholder geometry', () {
    test('stacked block placeholder is max-width wide, upper+lower tall, '
        'baseline split at the upper part', () {
      final base = const TextStyle(
        fontSize: 20,
        height: 1.35,
        letterSpacing: 0.0,
        fontFamily: 'Menlo',
      );
      final layout = ChordScriptLayout('C^7+_d');
      final placeholders = layout.placeholderDimensions(base);

      // One placeholder for the single stacked token.
      expect(placeholders.length, 1);
      final placeholder = placeholders.single;
      expect(placeholder.alignment, PlaceholderAlignment.baseline);
      expect(placeholder.baseline, TextBaseline.alphabetic);

      // Width and heights measured with the very same script style the
      // render uses (0.68x base, height 1.0).
      final scriptStyle = ChordScriptLayout.scriptStyleOf(base);
      Size measure(String content) {
        final painter = TextPainter(
          text: TextSpan(text: content, style: scriptStyle),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        return painter.size;
      }

      final upper = measure('7+');
      final lower = measure('d');
      expect(placeholder.size.width, upper.width > lower.width ? upper.width : lower.width);
      expect(placeholder.size.height, upper.height + lower.height);
      expect(placeholder.baselineOffset, upper.height);
    });

    test('span tree has one WidgetSpan per script token', () {
      final base = const TextStyle(fontSize: 20, letterSpacing: 0.0);
      final layout = ChordScriptLayout('Am G^sus4 C_e');
      final span = layout.buildSpan(base);
      // Count WidgetSpans by walking the tree.
      var widgetSpans = 0;
      void walk(InlineSpan span) {
        if (span is WidgetSpan) widgetSpans++;
        if (span is TextSpan) {
          for (final child in span.children ?? const <InlineSpan>[]) {
            walk(child);
          }
        }
      }

      walk(span);
      expect(widgetSpans, 2);
      expect(layout.placeholderDimensions(base).length, 2);
    });
  });

  // -------------------------------------------------------------------------
  // Render tests (widget)
  // -------------------------------------------------------------------------

  group('chord sheet rendering with markers', () {
    setUp(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      // AUTO font-size mode for the widget tests.
      SharedPreferences.setMockInitialValues(
        const {'song_font_size_mode': 'auto'},
      );
    });

    testWidgets('G^sus4 renders as a superscript run inside the card, '
        'fitted within the 16 px margins', (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = AppDatabase(NativeDatabase.memory());
      final profile = MusicianProfileEntity.newProfile(
        role: 'Gitara',
        name: 'Test',
      );
      final song = SongModel(
        id: 'song-1',
        title: 'Test Song',
        lyrics: 'słowa',
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final chordSet = ChordSetModel(
        songId: 'song-1',
        key: 'Am',
        capo: 0,
        chords: 'Am G^sus4 F E',
        isDefault: true,
        visibleProfileIds: [profile.profileId],
        defaultProfileIds: [profile.profileId],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: GuitaristView(
                song: song,
                chordSets: [chordSet],
                activeProfile: profile,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The superscript content renders as its own run…
      expect(find.text('sus4'), findsOneWidget);
      // …and the plain base runs keep their text verbatim (they are
      // TextSpans inside the rich tree — collected here, since find.text
      // only sees the WidgetSpan children).
      final baseRunText = _collectSpanText(
        tester.widget<RichText>(
          find
              .descendant(
                of: find.byType(LyricsText),
                matching: find.byType(RichText),
              )
              .first,
        ).text,
      );
      expect(baseRunText, 'Am G F E');

      // The script run is drawn at 0.68x the base chord size.
      final baseRich = tester.widget<RichText>(
        find
            .descendant(
              of: find.byType(LyricsText),
              matching: find.byType(RichText),
            )
            .first,
      );
      final baseSize = baseRich.text.style!.fontSize!;
      final scriptRich = tester.widget<RichText>(
        find.descendant(
          of: find.text('sus4'),
          matching: find.byType(RichText),
        ),
      );
      final scriptSize = scriptRich.text.style!.fontSize!;
      expect(scriptSize, closeTo(baseSize * 0.68, 0.01));

      // The whole line (base runs + placeholder boxes) fits inside the
      // card's 16 px margins on the 393 px screen — AUTO measured the
      // placeholders exactly, so the fitted line cannot cross the edge.
      final paragraph = tester.renderObject(
        find
            .descendant(
              of: find.byType(LyricsText),
              matching: find.byType(RichText),
            )
            .first,
      ) as RenderParagraph;
      final leftEdge = paragraph.localToGlobal(Offset.zero).dx;
      final rightEdge = leftEdge + paragraph.size.width;
      expect(leftEdge, greaterThanOrEqualTo(16 - 0.5),
          reason: 'chord line left edge at $leftEdge px');
      expect(rightEdge, lessThanOrEqualTo(393 - 16 + 0.5),
          reason: 'chord line right edge at $rightEdge px crosses the '
              'card margin');

      expect(tester.takeException(), isNull);
      await database.close();
    });

    testWidgets('stacked C^7+_d keeps the column: 7+ above d, left-aligned, '
        'inside the margins', (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = AppDatabase(NativeDatabase.memory());
      final profile = MusicianProfileEntity.newProfile(
        role: 'Gitara',
        name: 'Test',
      );
      final song = SongModel(
        id: 'song-1',
        title: 'Test Song',
        lyrics: 'słowa',
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final chordSet = ChordSetModel(
        songId: 'song-1',
        key: 'C',
        capo: 0,
        chords: 'C^7+_d F G',
        isDefault: true,
        visibleProfileIds: [profile.profileId],
        defaultProfileIds: [profile.profileId],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: GuitaristView(
                song: song,
                chordSets: [chordSet],
                activeProfile: profile,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both parts of the stacked block render.
      expect(find.text('7+'), findsOneWidget);
      expect(find.text('d'), findsOneWidget);

      // The upper part sits directly above the lower one (no gap: the
      // Column is mainAxisSize.min with no spacing) and both share the
      // same left edge — the block is one monospace-wide column.
      final upperBox =
          tester.getRect(find.text('7+'));
      final lowerBox = tester.getRect(find.text('d'));
      expect(upperBox.left, closeTo(lowerBox.left, 0.01),
          reason: 'stacked parts are not left-aligned in one column');
      expect(lowerBox.top, closeTo(upperBox.bottom, 0.01),
          reason: 'lower part is not directly below the upper part');

      // The block stays inside the card margins.
      expect(upperBox.right, lessThanOrEqualTo(393 - 16 + 0.5));
      expect(lowerBox.right, lessThanOrEqualTo(393 - 16 + 0.5));

      expect(tester.takeException(), isNull);
      await database.close();
    });

    testWidgets('marker-free sheet keeps the plain single-Text path',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final database = AppDatabase(NativeDatabase.memory());
      final profile = MusicianProfileEntity.newProfile(
        role: 'Gitara',
        name: 'Test',
      );
      final song = SongModel(
        id: 'song-1',
        title: 'Test Song',
        lyrics: 'słowa',
        timeSignature: '4/4',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final chordSet = ChordSetModel(
        songId: 'song-1',
        key: 'Am',
        capo: 0,
        chords: 'Am G F E',
        isDefault: true,
        visibleProfileIds: [profile.profileId],
        defaultProfileIds: [profile.profileId],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: GuitaristView(
                song: song,
                chordSets: [chordSet],
                activeProfile: profile,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No markers → the sheet renders as ONE plain text run (the exact
      // pre-script behaviour): no WidgetSpans, the full line is one Text.
      expect(find.text('Am G F E'), findsOneWidget);
      expect(find.text('Am G'), findsNothing);

      expect(tester.takeException(), isNull);
      await database.close();
    });

    testWidgets('lyrics keep ^ and _ as literal characters', (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: const Scaffold(
              body: ContinuousLyricsView(lyrics: 'Tekst z ^ wykreślnikami'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The script is chords-only: lyrics render the markers verbatim.
      expect(find.text('Tekst z ^ wykreślnikami'), findsOneWidget);
      expect(find.textContaining('^'), findsWidgets);

      expect(tester.takeException(), isNull);
    });
  });
}