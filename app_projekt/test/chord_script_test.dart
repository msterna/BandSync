// Chord-script tests for the `^` (superscript) / `_` (subscript) markers:
//
// 1. Parser unit tests — `G^sus4`, `C^7/G`, stacked `C^7+_d`,
//    markers right after a slash (`C/_d`, `C^7+ /_d`, `C/^7`),
//    whitespace/newline preservation, lone-marker literals and `hasMarkers`,
//    plus the refined marker rules: `_` opens a subscript iff the character
//    directly before it exists and is not whitespace (`C_a` / `a_c` parse,
//    `C _a` / `_a` at the start / `___` stay text), a slash DIRECTLY after
//    the marker joins the run (`C_/a` → subscript `/a`) while a later slash
//    ends it and starts the bass chord (`C^7/G`, `C_a/G`).
// 2. Render tests — a chord sheet with markers renders WidgetSpans inside
//    the card (393 x 852 AUTO), the line never crosses the card margins,
//    stacked blocks keep their column order, and a marker-free sheet stays
//    on the plain single-[TextSpan] path.
// 3. Literal rendering — lyrics (ContinuousLyricsView) keep `^` and `_`
//    as visible characters (the script is chords-only).
// 4. Geometry tests — the REAL rendered boxes in a fixed-size mode: the
//    stacked `C^7+_d a` keeps both parts visible (`7+` above `d`, `a` right
//    of the column), a single `^` run sits at the TOP of the line lowered
//    by the internal top inset (slightly overlapping the base letter's cap
//    instead of hanging above it), a single `_` run hugs the BOTTOM edge
//    (never vertically centred, never clipped by the line's StrutStyle),
//    and the narrowed index boxes leave exactly ONE space between
//    `F^7+_c` and `G^6` (plus the 2D AUTO fit into a narrow box).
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

    test('subscript examples: C_a and /_a', () {
      _expectTokens(ChordScriptParser.parse('C_a'), [
        ChordScriptText('C'),
        ChordScriptSubscript('a'),
      ]);
      // The `/` directly before the `_` is plain text; the `_` opens the
      // subscript right behind it.
      _expectTokens(ChordScriptParser.parse('/_a'), [
        ChordScriptText('/'),
        ChordScriptSubscript('a'),
      ]);
    });

    test('`_` after whitespace or at the start stays plain text', () {
      _expectTokens(ChordScriptParser.parse('C _a'), [
        ChordScriptText('C _a'),
      ]);
      _expectTokens(ChordScriptParser.parse('_a'), [
        ChordScriptText('_a'),
      ]);
      _expectTokens(ChordScriptParser.parse('___'), [
        ChordScriptText('___'),
      ]);
      // Tab and newline are whitespace too.
      _expectTokens(ChordScriptParser.parse('C\t_a'), [
        ChordScriptText('C\t_a'),
      ]);
      _expectTokens(ChordScriptParser.parse('C\n_a'), [
        ChordScriptText('C\n_a'),
      ]);
    });

    test('a slash DIRECTLY after the marker joins the run: C_/a, C^/7', () {
      _expectTokens(ChordScriptParser.parse('C_/a'), [
        ChordScriptText('C'),
        ChordScriptSubscript('/a'),
      ]);
      _expectTokens(ChordScriptParser.parse('C^/7'), [
        ChordScriptText('C'),
        ChordScriptSuperscript('/7'),
      ]);
    });

    test('a slash AFTER other run content ends the run: C_a/G', () {
      _expectTokens(ChordScriptParser.parse('C_a/G'), [
        ChordScriptText('C'),
        ChordScriptSubscript('a'),
        ChordScriptText('/G'),
      ]);
    });

    test('full line mixes: a a_c F^7+ G^6 and F^7+_c G^6', () {
      _expectTokens(ChordScriptParser.parse('a a_c F^7+ G^6'), [
        ChordScriptText('a a'),
        ChordScriptSubscript('c'),
        ChordScriptText(' F'),
        ChordScriptSuperscript('7+'),
        ChordScriptText(' G'),
        ChordScriptSuperscript('6'),
      ]);
      _expectTokens(ChordScriptParser.parse('F^7+_c G^6'), [
        ChordScriptText('F'),
        ChordScriptStacked(upper: '7+', lower: 'c'),
        ChordScriptText(' G'),
        ChordScriptSuperscript('6'),
      ]);
    });

    test('subscript attaches to the last chord word: C G_e', () {
      _expectTokens(ChordScriptParser.parse('C G_e'), [
        ChordScriptText('C G'),
        ChordScriptSubscript('e'),
      ]);
    });

    test('`_` after ANY non-whitespace character opens a subscript', () {
      // The subscript rule is purely positional: a `_` directly behind a
      // non-whitespace character always opens a subscript run — there is
      // no chord-like restriction (CHORDS_A, word_e, a_c all parse).
      _expectTokens(ChordScriptParser.parse('CHORDS_A'), [
        ChordScriptText('CHORDS'),
        ChordScriptSubscript('A'),
      ]);
      _expectTokens(ChordScriptParser.parse('word_e'), [
        ChordScriptText('word'),
        ChordScriptSubscript('e'),
      ]);
      _expectTokens(ChordScriptParser.parse('a_c'), [
        ChordScriptText('a'),
        ChordScriptSubscript('c'),
      ]);
    });

    test('stacked pair (vertical merge): C^7+_d', () {
      _expectTokens(ChordScriptParser.parse('C^7+_d'), [
        ChordScriptText('C'),
        ChordScriptStacked(upper: '7+', lower: 'd'),
      ]);
    });

    test('marker-first `_` at the very start stays literal: _d^7', () {
      // The `_` rule needs a preceding non-whitespace character — at
      // position 0 there is none, so the underscore stays text and only
      // the `^7` run parses. Marker-first stacking still works once a
      // preceding character exists (`C/_d^7`).
      _expectTokens(ChordScriptParser.parse('_d^7'), [
        ChordScriptText('_d'),
        ChordScriptSuperscript('7'),
      ]);
      _expectTokens(ChordScriptParser.parse('C/_d^7'), [
        ChordScriptText('C/'),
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

    test('subscript right after a slash: C/_d', () {
      // The `/` chord separator stays plain text; the `_` directly behind
      // it opens a subscript run (the word before the marker — after the
      // last whitespace OR slash — is empty).
      _expectTokens(ChordScriptParser.parse('C/_d'), [
        ChordScriptText('C/'),
        ChordScriptSubscript('d'),
      ]);
    });

    test('superscript and subscript around a spaced slash: C^7+ /_d', () {
      _expectTokens(ChordScriptParser.parse('C^7+ /_d'), [
        ChordScriptText('C'),
        ChordScriptSuperscript('7+'),
        ChordScriptText(' /'),
        ChordScriptSubscript('d'),
      ]);
    });

    test('superscript right after a slash: C/^7', () {
      _expectTokens(ChordScriptParser.parse('C/^7'), [
        ChordScriptText('C/'),
        ChordScriptSuperscript('7'),
      ]);
    });

    test('subscript after a slash chord attaches to the bass note: C/G_e', () {
      _expectTokens(ChordScriptParser.parse('C/G_e'), [
        ChordScriptText('C/G'),
        ChordScriptSubscript('e'),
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
      expect(ChordScriptParser.hasMarkers('C/_d'), isTrue);
      expect(ChordScriptParser.hasMarkers('C^7+ /_d'), isTrue);
    });

    test('true for a `_` after any non-whitespace character', () {
      expect(ChordScriptParser.hasMarkers('CHORDS_A'), isTrue);
      expect(ChordScriptParser.hasMarkers('word_e'), isTrue);
      expect(ChordScriptParser.hasMarkers('CHORDS_B1'), isTrue);
    });

    test('false for `_` after whitespace or at the start', () {
      expect(ChordScriptParser.hasMarkers('C _a'), isFalse);
      expect(ChordScriptParser.hasMarkers('_a'), isFalse);
      expect(ChordScriptParser.hasMarkers('___'), isFalse);
    });
  });

  group('ChordScriptLayout placeholder geometry', () {
    /// One monospace glyph advance of the SINGLE script font (0.65x of
    /// [base]) — the width unit the layout uses for single `^` / `_` boxes.
    double singleScriptCharWidthOf(TextStyle base) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'M',
          style: ChordScriptLayout.scriptStyleOf(base),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      return painter.size.width;
    }

    /// One monospace glyph advance of the STACKED script font (0.46x of
    /// [base]) — the width unit of the vertical `^_` block.
    double stackedScriptCharWidthOf(TextStyle base) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'M',
          style: ChordScriptLayout.stackedStyleOf(base),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      return painter.size.width;
    }

    /// The engine's rendered line height of [base] — the layout takes its
    /// box height from `preferredLineHeight` (not the `fontSize × height`
    /// formula, which the engine quantises), so the tests must too.
    double lineHeightOf(TextStyle base) {
      final painter = TextPainter(
        text: TextSpan(text: 'M', style: base),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      return painter.preferredLineHeight;
    }

    test('stacked block placeholder is max-width wide and exactly one full '
        'line tall, bottom-aligned (no baseline bookkeeping)', () {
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
      // Bottom alignment at the engine's own line height: the box bottom
      // sits on the text's bottom edge, so neither part can be clipped by
      // the line's StrutStyle.
      expect(placeholder.alignment, PlaceholderAlignment.bottom);
      expect(placeholder.baselineOffset, isNull);
      expect(placeholder.size.height, closeTo(lineHeightOf(base), 0.01),
          reason: 'stacked box must span exactly one rendered line');

      // Width = max(upper, lower) glyph counts ('7+' is 2 glyphs, 'd' is
      // 1 → 2 columns) × the STACKED script font advance + the 1 px
      // sub-pixel slack — the box hugs the rendered index instead of the
      // old base-grid columns.
      expect(placeholder.size.width,
          closeTo(2 * stackedScriptCharWidthOf(base) + 1.0, 0.01));
    });

    test('single superscript/subscript placeholders are full-line boxes', () {
      final base = const TextStyle(
        fontSize: 20,
        height: 1.35,
        letterSpacing: 0.0,
        fontFamily: 'Menlo',
      );
      final layout = ChordScriptLayout('C^7+ C_d');
      final placeholders = layout.placeholderDimensions(base);

      expect(placeholders.length, 2);
      for (final placeholder in placeholders) {
        expect(placeholder.alignment, PlaceholderAlignment.bottom);
        expect(placeholder.size.height, closeTo(lineHeightOf(base), 0.01),
            reason: 'every script box spans exactly one rendered line');
      }
      // '7+' is 2 glyphs wide, 'd' is 1 — measured with the SINGLE script
      // font advance (no slack on single runs).
      expect(placeholders[0].size.width,
          closeTo(2 * singleScriptCharWidthOf(base), 0.01));
      expect(placeholders[1].size.width,
          closeTo(1 * singleScriptCharWidthOf(base), 0.01));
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

      // The script run is drawn at 0.65x the base chord size.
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
      expect(scriptSize, closeTo(baseSize * 0.65, 0.01));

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

      // Both parts share the same left edge — the block is one
      // monospace-wide column.
      final upperBox =
          tester.getRect(find.text('7+'));
      final lowerBox = tester.getRect(find.text('d'));
      expect(upperBox.left, closeTo(lowerBox.left, 0.01),
          reason: 'stacked parts are not left-aligned in one column');
      // spaceBetween inside the full-line box: 7+ sits at the TOP of the
      // line (lowered by the internal top inset) and d to the BOTTOM, so
      // the upper part sits above the lower one with a gap between them —
      // both parts stay inside the one-line box (2 × 0.46 = 0.92 of the
      // line height plus the ~0.14 inset), nothing is clipped by the
      // line's StrutStyle.
      expect(upperBox.top, lessThan(lowerBox.top),
          reason: '7+ must sit above d');
      expect(lowerBox.top, greaterThan(upperBox.bottom),
          reason: 'spaceBetween must leave a visible gap between the parts');

      // The block stays inside the card margins.
      expect(upperBox.right, lessThanOrEqualTo(393 - 16 + 0.5));
      expect(lowerBox.right, lessThanOrEqualTo(393 - 16 + 0.5));

      expect(tester.takeException(), isNull);
      await database.close();
    });

    testWidgets('F^7+_c G^6 in 2D AUTO fits a narrow box without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: const Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 180,
                  height: 120,
                  child: LyricsText(
                    text: 'F^7+_c G^6',
                    monospace: true,
                    horizontal: true,
                    parseChordScript: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // All three index parts render…
      expect(find.text('7+'), findsOneWidget);
      expect(find.text('c'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      // …and the fitted line (base runs + the NARROWED placeholder boxes,
      // which the measurement painter sees one-for-one) never crosses the
      // 180 px box: the AUTO fit box is 180 − 2 px slack.
      final paragraph = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: find.byType(LyricsText),
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(paragraph.size.width, lessThanOrEqualTo(178.5),
          reason: 'AUTO must fit the line into the 180 px box (178 px '
              'after the 2 px slack); got ${paragraph.size.width}');

      expect(tester.takeException(), isNull);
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

  // -------------------------------------------------------------------------
  // Geometry tests (widget): the REAL rendered positions of the script runs
  // in a fixed-size mode ('large' = 24 px → line box 24 × 1.35 = 32.4 px),
  // so every assertion is exact geometry, not just "something rendered".
  // -------------------------------------------------------------------------

  group('chord-script geometry (rendered boxes)', () {
    setUp(() {
      // Fixed size mode: no AUTO binary search, deterministic geometry.
      SharedPreferences.setMockInitialValues(
        const {'song_font_size_mode': 'large'},
      );
    });

    Future<void> pumpChords(WidgetTester tester, String chords) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true),
            home: Scaffold(
              body: LyricsText(
                text: chords,
                monospace: true,
                horizontal: true,
                parseChordScript: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The chord sheet's own paragraph (the outer RichText — the script
    /// runs' inner RichTexts are its descendants, so `.first` is the sheet).
    Finder chordParagraph() => find
        .descendant(
          of: find.byType(LyricsText),
          matching: find.byType(RichText),
        )
        .first;

    testWidgets('C^7+_d a: both block parts render with non-zero size, 7+ '
        'sits above d, and a is right of the 7+/d column', (tester) async {
      await pumpChords(tester, 'C^7+_d a');

      final upperFinder = find.text('7+');
      final lowerFinder = find.text('d');
      expect(upperFinder, findsOneWidget);
      expect(lowerFinder, findsOneWidget);

      final upperBox = tester.getRect(upperFinder);
      final lowerBox = tester.getRect(lowerFinder);
      expect(upperBox.isEmpty, isFalse,
          reason: '7+ rendered with zero size (clipped block?)');
      expect(lowerBox.isEmpty, isFalse,
          reason: 'd rendered with zero size (clipped block?)');
      expect(upperBox.top, lessThan(lowerBox.top),
          reason: '7+ must sit above d in the vertical block');

      // The upper part is lowered from the top edge by the same internal
      // top inset as a single superscript — it no longer hangs flush with
      // the line's top — while the parts still keep a visible gap.
      final lineBox = tester.getRect(chordParagraph());
      final upperInset = upperBox.top - lineBox.top;
      expect(upperInset, greaterThan(2.0),
          reason: 'stacked 7+ must be lowered by the top inset '
              '(upperInset=$upperInset)');
      expect(lowerBox.top, greaterThan(upperBox.bottom),
          reason: 'spaceBetween must leave a visible gap between the '
              'parts even with the top inset applied');

      // 'a' lives in the plain TextSpan run after the block. The composed
      // text is 'C' + the WidgetSpan placeholder (ONE code unit) + ' a',
      // so 'a' sits at offset 3.
      final paragraph =
          tester.renderObject<RenderParagraph>(chordParagraph());
      final aBoxes = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 3, extentOffset: 4),
      );
      expect(aBoxes, isNotEmpty, reason: 'no box found for the "a" run');
      final aBox = aBoxes.first.toRect();
      final columnRight = upperBox.right > lowerBox.right
          ? upperBox.right
          : lowerBox.right;
      expect(aBox.left, greaterThanOrEqualTo(columnRight - 0.5),
          reason: 'a must sit right of the 7+/d column, got a.left='
              '${aBox.left} vs column right edge $columnRight');

      expect(tester.takeException(), isNull);
    });

    testWidgets('F^7+_c G^6: the gap between the 7+ column and G is ONE '
        'space — the narrowed box leaves no artificial dead air',
        (tester) async {
      await pumpChords(tester, 'F^7+_c G^6');

      final upperBox = tester.getRect(find.text('7+'));
      final paragraph =
          tester.renderObject<RenderParagraph>(chordParagraph());
      // Composed text: 'F' + placeholder + ' G' + placeholder — offsets
      // 0='F', 1=box, 2=' ', 3='G', 4=box.
      final spaceBox = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 2, extentOffset: 3),
      ).first.toRect();
      final gBox = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 3, extentOffset: 4),
      ).first.toRect();

      // The horizontal distance from the right edge of '7+' to the left
      // edge of 'G' must equal a single space plus the 1 px sub-pixel
      // slack of the stacked box. The old base-grid width (2 base glyph
      // columns) stretched this gap by ~2 base characters — the assertion
      // below fails by tens of pixels on that geometry.
      final gap = gBox.left - upperBox.right;
      expect(gap, closeTo(spaceBox.width, 2.5),
          reason: 'the 7+ → G gap must be one space (+1 px slack), got '
              'gap=$gap vs space=${spaceBox.width}');
      // Sanity: the gap is NOT stretched by even one base glyph.
      expect(gap, lessThan(spaceBox.width + 12.0),
          reason: 'gap $gap must stay within slack of a single space');

      expect(tester.takeException(), isNull);
    });

    testWidgets('C^7+: a single superscript sits at the TOP of the line, '
        'lowered by the inset onto the upper half of the base letter',
        (tester) async {
      await pumpChords(tester, 'C^7+');

      final supBox = tester.getRect(find.text('7+'));
      final lineBox = tester.getRect(chordParagraph());
      expect(supBox.isEmpty, isFalse);

      // The run lives in a full-line box pinned topLeft: its centre is
      // clearly closer to the line's top edge than to its bottom edge —
      // a vertically CENTRED run (the old bug) would fail this.
      final toTop = supBox.center.dy - lineBox.top;
      final toBottom = lineBox.bottom - supBox.center.dy;
      expect(toTop, lessThan(toBottom),
          reason: '7+ must be closer to the top edge of the line than to '
              'the bottom edge (toTop=$toTop, toBottom=$toBottom)');
      // …but NOT flush with the top edge anymore: the internal top inset
      // (0.14 × the line height) lowers the run from the top towards the
      // middle of the line, so it no longer hangs above the base letter's
      // cap — while still staying a small fraction down from the top.
      final topInset = supBox.top - lineBox.top;
      expect(topInset, greaterThan(2.0),
          reason: '7+ must be lowered from the top edge by the top inset '
              '(topInset=$topInset)');
      expect(topInset, lessThan(lineBox.height / 3),
          reason: 'the inset must stay a small fraction of the line '
              '(topInset=$topInset, line=${lineBox.height})');

      // The lowered run now reaches into the base letter: its bottom sits
      // below the top of the 'C' glyph box — it slightly overlaps the
      // letter's upper half, vertically mirroring the subscript that
      // rests on the letter's bottom edge (see the `C_d` test).
      final paragraph =
          tester.renderObject<RenderParagraph>(chordParagraph());
      final cBox = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      expect(cBox, isNotEmpty, reason: 'no box found for the "C" run');
      final cTop = lineBox.top + cBox.first.toRect().top;
      expect(supBox.bottom, greaterThan(cTop),
          reason: '7+ must overlap the upper half of the base letter '
              '(sup.bottom=${supBox.bottom}, C.top=$cTop)');

      expect(tester.takeException(), isNull);
    });

    testWidgets('C_d: a single subscript hugs the BOTTOM edge of the line '
        '(closer to the bottom than to the top)', (tester) async {
      await pumpChords(tester, 'C_d');

      final subBox = tester.getRect(find.text('d'));
      final lineBox = tester.getRect(chordParagraph());
      expect(subBox.isEmpty, isFalse);

      final toTop = subBox.center.dy - lineBox.top;
      final toBottom = lineBox.bottom - subBox.center.dy;
      expect(toBottom, lessThan(toTop),
          reason: 'd must be closer to the bottom edge of the line than to '
              'the top edge (toTop=$toTop, toBottom=$toBottom)');
      // Flush target: the BASE text's bottom edge (the 'C' glyph box, which
      // sits on the baseline). PlaceholderAlignment.bottom pins the box's
      // bottom to the text bottom — the paragraph rect still carries the
      // font's descent region (~2 px) below it, so the glyph box — not the
      // paragraph rect — is the coincidence reference.
      final paragraph =
          tester.renderObject<RenderParagraph>(chordParagraph());
      final cBox = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      expect(cBox, isNotEmpty, reason: 'no box found for the "C" run');
      final cBottom = lineBox.top + cBox.first.toRect().bottom;
      expect((subBox.bottom - cBottom).abs(), lessThanOrEqualTo(0.5),
          reason: 'd should sit flush with the bottom edge of the base text '
              '(sub.bottom=${subBox.bottom}, C.bottom=$cBottom)');

      expect(tester.takeException(), isNull);
    });

    testWidgets('C/_d: the slash stays literal text and the subscript right '
        'behind it renders at the BOTTOM of the line', (tester) async {
      await pumpChords(tester, 'C/_d');

      // The captured subscript renders as its own run…
      expect(find.text('d'), findsOneWidget);
      // …and the plain runs keep the slash verbatim ('C/' + the subscript
      // column — the `_` marker itself is consumed, never drawn).
      final baseRunText = _collectSpanText(
        tester.widget<RichText>(chordParagraph()).text,
      );
      expect(baseRunText, 'C/');

      // The subscript hugs the bottom edge like every other `_` run.
      final subBox = tester.getRect(find.text('d'));
      final lineBox = tester.getRect(chordParagraph());
      expect(subBox.isEmpty, isFalse);
      final toTop = subBox.center.dy - lineBox.top;
      final toBottom = lineBox.bottom - subBox.center.dy;
      expect(toBottom, lessThan(toTop),
          reason: 'd must be closer to the bottom edge of the line than to '
              'the top edge (toTop=$toTop, toBottom=$toBottom)');

      expect(tester.takeException(), isNull);
    });

    testWidgets('C^7+ /_d: superscript before the slash and subscript after '
        'it both render in their halves', (tester) async {
      await pumpChords(tester, 'C^7+ /_d');

      expect(find.text('7+'), findsOneWidget);
      expect(find.text('d'), findsOneWidget);
      // Plain runs: 'C' + ' /' (the spaced slash separator stays text).
      final baseRunText = _collectSpanText(
        tester.widget<RichText>(chordParagraph()).text,
      );
      expect(baseRunText, 'C /');

      // The superscript column sits above the subscript column…
      final supBox = tester.getRect(find.text('7+'));
      final subBox = tester.getRect(find.text('d'));
      expect(supBox.top, lessThan(subBox.top),
          reason: '7+ must sit above d when the slash splits the line');
      // …and each keeps its own half: 7+ near the top, d near the bottom.
      final lineBox = tester.getRect(chordParagraph());
      expect(supBox.center.dy - lineBox.top,
          lessThan(lineBox.bottom - supBox.center.dy),
          reason: '7+ must stay in the top half of the line');
      expect(lineBox.bottom - subBox.center.dy,
          lessThan(subBox.center.dy - lineBox.top),
          reason: 'd must stay in the bottom half of the line');

      expect(tester.takeException(), isNull);
    });
  });
}