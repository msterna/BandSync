import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app_projekt/features/songs/domain/chord_script_parser.dart';

/// Builds the renderable span tree for chord text that uses the `^`
/// (superscript) / `_` (subscript) script markers, together with the exact
/// [PlaceholderDimensions] the AUTO [TextPainter] measurement must use.
///
/// Geometry contract (per the chord-script rendering spec):
///
/// * EVERY script token gets a box that is exactly ONE rendered line tall
///   (the engine's own `preferredLineHeight` of the base style, scaler-
///   adjusted) and bottom-aligned with [PlaceholderAlignment.bottom] — the
///   box bottom sits on the text's bottom edge, so nothing is ever clipped
///   by the line's StrutStyle; the box may stretch the line by the font's
///   descent (~2 px), which the `fontSize × height` formula would make
///   worse because the engine quantises the real line height.
/// * A SINGLE superscript (`^`) sits at the TOP of that box, lowered by an
///   internal top inset ([superscriptTopInsetFactor] × the line height) so
///   it does not hang above the base letter's cap — it slightly overlaps
///   the letter's upper half, mirroring the subscript — and a SINGLE
///   subscript (`_`) to the BOTTOM edge (`Alignment.bottomLeft`), both
///   drawn at ~0.65x the base font with `height: 1.0` — the runs hug the
///   line edges instead of floating in the vertical middle. The inset only
///   moves the run INSIDE the box: the box itself stays exactly one line
///   tall, so the line height and the AUTO 2D scaling are untouched.
/// * A STACKED block (`C^7+_d`) puts both parts inside the same one-line
///   box: each part is drawn at 0.46x the base font with `height: 1.0`, so
///   the two together occupy 0.92x and always fit inside the 1.0–1.35x line
///   box (the top inset fits in the remaining slack). They are laid out
///   with `MainAxisAlignment.spaceBetween` (upper on top — lowered by the
///   same inset as a single superscript — lower on the bottom) inside a
///   fixed `SizedBox`.
/// * Widths hug the RENDERED index, not the base grid: every box is
///   `glyphs × charWidth`, where `charWidth` is ONE glyph advance of the
///   INDEX font — 0.65x for a single run, 0.46x for a stacked block —
///   measured with the very same monospace [TextPainter] and scaler the
///   base probe uses. A stacked block adds a 1 px sub-pixel slack
///   ([stackedWidthSlackPx]) so its `Text`s can never wrap or clip. A box
///   therefore ends right behind the last index glyph: the single space
///   between `F^7+_c` and `G^6` reads as ONE space instead of being
///   stretched by the old base-glyph columns (~2 base glyphs of dead air
///   to the right of every index).
/// * Measure/render identity: [buildSpan] (render) and
///   [placeholderDimensions] (AUTO measurement) derive every box from the
///   SAME shared formulas — the fitted line can never cross the card
///   margins and the boxes the painter sees are the boxes that get drawn.
///
/// This layout is used exclusively for the chord section; lyrics and notes
/// never parse the markers (they render them literally).
class ChordScriptLayout {
  /// The chord text this layout was built from (tabs are already
  /// normalised by the caller, exactly like the plain path).
  final String text;

  /// Parsed tokens — computed once per layout instance.
  final List<ChordScriptToken> _tokens;

  /// Parses [text] into tokens (callers gate on
  /// [ChordScriptParser.hasMarkers] first, so a marker-free sheet never
  /// reaches the rich path).
  ChordScriptLayout(this.text) : _tokens = ChordScriptParser.parse(text);

  /// Relative size of a single superscript/subscript run: ~0.65x of the
  /// base chord font.
  static const double scriptScale = 0.65;

  /// Relative size of EACH line of a stacked block: 0.46x of the base font
  /// with `height: 1.0`, so the two lines together occupy 0.92x — always
  /// inside the one-line box (1.0–1.35x the base font) without overflow
  /// and without any part being clipped by the line's StrutStyle.
  static const double stackedScale = 0.46;

  /// Sub-pixel slack added to the WIDTH of a stacked block only: the two
  /// reduced-size `Text`s are measured with the same painter as the box,
  /// but the engine's advance rounding can make the rendered run a hair
  /// wider than the measurement — the slack guarantees neither part ever
  /// wraps or clips inside the fixed box. Single runs keep the exact
  /// `glyphs × charWidth` box.
  static const double stackedWidthSlackPx = 1.0;

  /// Internal TOP inset of a superscript run, as a fraction of the measured
  /// line height (~0.14 × lineHeight ≈ 0.19 × the base font). Pinned to the
  /// very top edge (`Alignment.topLeft`), a superscript would hang above
  /// the base letter's cap; this inset lowers it so the run slightly
  /// overlaps the upper half of the base letter — vertically mirroring the
  /// subscript, which rests on the letter's bottom edge. The inset moves
  /// the run INSIDE the box only: the box (and [placeholderDimensions])
  /// stays exactly one line tall, so the line height and the AUTO 2D
  /// scaling are untouched. Derived from the ENGINE-measured line height,
  /// so it scales with the text scaler exactly like the box does.
  static const double superscriptTopInsetFactor = 0.14;

  /// The style a single superscript/subscript run is drawn with: the base
  /// chord style shrunk to [scriptScale], same monospace family + fallback
  /// and same chord colour, with `height: 1.0` so the run's line box is
  /// exactly its font size.
  static TextStyle scriptStyleOf(TextStyle base) =>
      _scaledStyleOf(base, scriptScale);

  /// The style each line of a stacked block is drawn with — same as
  /// [scriptStyleOf] but at [stackedScale], small enough for BOTH lines to
  /// share the one-line box (2 × 0.46 = 0.92 ≤ 1.0).
  static TextStyle stackedStyleOf(TextStyle base) =>
      _scaledStyleOf(base, stackedScale);

  static TextStyle _scaledStyleOf(TextStyle base, double scale) {
    return TextStyle(
      inherit: false,
      fontSize: (base.fontSize ?? 0.0) * scale,
      height: 1.0,
      letterSpacing: 0.0,
      fontWeight: base.fontWeight ?? FontWeight.w400,
      color: base.color,
      fontFamily: base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
    );
  }

  /// One probe of the rendering metrics, all measured with the SAME
  /// monospace [TextPainter] under [textScaler]:
  ///
  /// * [lineHeight] — the engine's own rendered line height
  ///   (`preferredLineHeight` of the base style), deliberately taken FROM
  ///   THE ENGINE instead of the `fontSize × height` formula: the engine
  ///   quantises the line box (e.g. 24 px × 1.35 lays out as 32.0, not
  ///   32.4), so a formula-sized box is a hair TALLER than the line, grows
  ///   it by a couple of pixels and never coincides with it.
  ///   `preferredLineHeight` is exactly the height the surrounding line
  ///   gets, so a bottom-aligned box of this height overlaps the line
  ///   perfectly at every font size, font and Dynamic Type scaler — and
  ///   the AUTO measurement (same painter path) sees the same number.
  /// * [singleScriptCharWidth] — ONE glyph advance of the 0.65x single
  ///   index font, and [stackedScriptCharWidth] — one of the 0.46x stacked
  ///   font: the boxes are sized with the index font's OWN advance (not
  ///   the base grid's), so every box ends right behind the last rendered
  ///   index glyph and never leaves dead air to its right.
  static ({
    double lineHeight,
    double singleScriptCharWidth,
    double stackedScriptCharWidth,
  }) _probeMetrics(
    TextStyle base,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: base),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final lineHeight = painter.preferredLineHeight;

    painter.text = TextSpan(text: 'M', style: scriptStyleOf(base));
    painter.layout();
    final singleScriptCharWidth = painter.size.width;

    painter.text = TextSpan(text: 'M', style: stackedStyleOf(base));
    painter.layout();
    final stackedScriptCharWidth = painter.size.width;

    return (
      lineHeight: lineHeight,
      singleScriptCharWidth: singleScriptCharWidth,
      stackedScriptCharWidth: stackedScriptCharWidth,
    );
  }

  /// The placeholder box of a script token: [glyphs] index-font columns wide
  /// (plus the optional [widthSlack] sub-pixel margin) and the full
  /// [boxHeight] tall. THE single source of both box dimensions —
  /// [buildSpan] and [placeholderDimensions] call it for the same token,
  /// so the measured box and the rendered box are identical by construction.
  /// [charWidth] must be the advance of the INDEX font the token renders
  /// with (single: 0.65x, stacked: 0.46x) — never the base grid's.
  static Size _scriptBox({
    required int glyphs,
    required double charWidth,
    required double boxHeight,
    double widthSlack = 0.0,
  }) {
    return Size(glyphs * charWidth + widthSlack, boxHeight);
  }

  /// The full span tree for [base]: plain runs become [TextSpan]s with the
  /// base style, script runs become [WidgetSpan]s whose fixed boxes match
  /// [placeholderDimensions] one-for-one.
  ///
  /// [textScaler] must be the scaler the surrounding text renders with
  /// (AUTO: `TextScaler.noScaling`; manual: the resolved MediaQuery
  /// scaler): the child [Text]s and the placeholder geometry then agree on
  /// the drawn size under Dynamic Type too.
  InlineSpan buildSpan(
    TextStyle base, {
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final scriptStyle = scriptStyleOf(base);
    final stackedStyle = stackedStyleOf(base);
    final metrics = _probeMetrics(base, textScaler);
    final boxHeight = metrics.lineHeight;
    final singleCharWidth = metrics.singleScriptCharWidth;
    final stackedCharWidth = metrics.stackedScriptCharWidth;
    // The superscript top inset, derived from the ENGINE-measured line
    // height so it scales with the text scaler exactly like the box does.
    final topInset = superscriptTopInsetFactor * boxHeight;
    final children = <InlineSpan>[];
    for (final token in _tokens) {
      switch (token) {
        case ChordScriptText(:final String text):
          children.add(TextSpan(text: text, style: base));
        case ChordScriptSuperscript(:final String content):
          // Full-line bottom-aligned box; the run itself sits at the TOP
          // of the box, lowered by the top inset so it reads as a
          // superscript without hanging above the base letter's cap.
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.bottom,
              child: _SingleScriptBox(
                box: _scriptBox(
                  glyphs: content.length,
                  charWidth: singleCharWidth,
                  boxHeight: boxHeight,
                ),
                alignment: Alignment.topLeft,
                topInset: topInset,
                content: content,
                style: scriptStyle,
                textScaler: textScaler,
              ),
            ),
          );
        case ChordScriptSubscript(:final String content):
          // Full-line bottom-aligned box; the run is pinned to the BOTTOM
          // edge so it reads as a subscript (no inset — the subscript
          // already rests on the letter's bottom edge).
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.bottom,
              child: _SingleScriptBox(
                box: _scriptBox(
                  glyphs: content.length,
                  charWidth: singleCharWidth,
                  boxHeight: boxHeight,
                ),
                alignment: Alignment.bottomLeft,
                topInset: 0.0,
                content: content,
                style: scriptStyle,
                textScaler: textScaler,
              ),
            ),
          );
        case ChordScriptStacked(:final String upper, :final String lower):
          // One full-line box holding BOTH parts: spaceBetween pins the
          // upper line to the top (lowered by the same top inset as a
          // single superscript) and the lower line to the bottom; at
          // 0.46x each they occupy 0.92x of the ≥1.0x box plus the inset
          // (~0.14x) — no overflow, no StrutStyle clipping.
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.bottom,
              child: SizedBox(
                width: _scriptBox(
                  glyphs: math.max(upper.length, lower.length),
                  charWidth: stackedCharWidth,
                  boxHeight: boxHeight,
                  widthSlack: stackedWidthSlackPx,
                ).width,
                height: boxHeight,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: topInset),
                      child: Text(
                        upper,
                        style: stackedStyle,
                        textScaler: textScaler,
                        softWrap: false,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                      ),
                    ),
                    Text(
                      lower,
                      style: stackedStyle,
                      textScaler: textScaler,
                      softWrap: false,
                      maxLines: 1,
                      overflow: TextOverflow.visible,
                    ),
                  ],
                ),
              ),
            ),
          );
      }
    }
    return TextSpan(style: base, children: children);
  }

  /// The placeholder dimensions for every [WidgetSpan] of [buildSpan], in
  /// tree order — feed them to [TextPainter.setPlaceholderDimensions] so
  /// the AUTO measurement sees exactly the boxes the render produces.
  /// [textScaler] must match the one [buildSpan] renders with.
  List<PlaceholderDimensions> placeholderDimensions(
    TextStyle base, {
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final metrics = _probeMetrics(base, textScaler);
    final boxHeight = metrics.lineHeight;
    final singleCharWidth = metrics.singleScriptCharWidth;
    final stackedCharWidth = metrics.stackedScriptCharWidth;
    final dimensions = <PlaceholderDimensions>[];
    for (final token in _tokens) {
      final Size? box = switch (token) {
        ChordScriptText() => null,
        ChordScriptSuperscript(:final String content) => _scriptBox(
          glyphs: content.length,
          charWidth: singleCharWidth,
          boxHeight: boxHeight,
        ),
        ChordScriptSubscript(:final String content) => _scriptBox(
          glyphs: content.length,
          charWidth: singleCharWidth,
          boxHeight: boxHeight,
        ),
        ChordScriptStacked(:final String upper, :final String lower) =>
          _scriptBox(
            glyphs: math.max(upper.length, lower.length),
            charWidth: stackedCharWidth,
            boxHeight: boxHeight,
            widthSlack: stackedWidthSlackPx,
          ),
      };
      if (box == null) continue;
      // Bottom-aligned at the engine's own line height: the box coincides
      // with the line exactly — no baseline bookkeeping, no clipping, no
      // line growth — and the render-side SizedBox is the very same size.
      dimensions.add(
        PlaceholderDimensions(
          size: box,
          alignment: PlaceholderAlignment.bottom,
        ),
      );
    }
    return dimensions;
  }
}

/// Fixed full-line box for a SINGLE superscript/subscript run: the script
/// text is pinned to the TOP (`Alignment.topLeft`, superscript) or BOTTOM
/// (`Alignment.bottomLeft`, subscript) edge of a box that is exactly one
/// rendered line tall, so the run hugs the line edge instead of floating
/// in the vertical middle of the line. A superscript is lowered from the
/// top edge by [topInset] so it does not hang above the base letter's cap;
/// the inset moves the run inside the box only — the box (and its
/// placeholder) keeps the full line height.
class _SingleScriptBox extends StatelessWidget {
  const _SingleScriptBox({
    required this.box,
    required this.alignment,
    required this.topInset,
    required this.content,
    required this.style,
    required this.textScaler,
  });

  /// The exact placeholder box (width × full-line height).
  final Size box;

  /// Where the script text sits inside the box: top-left for superscripts,
  /// bottom-left for subscripts.
  final Alignment alignment;

  /// Internal top inset: how far the run is lowered from the TOP edge of
  /// the box (superscripts: ~0.14 × the line height; subscripts: 0).
  final double topInset;

  /// The captured script content (`7+`, `e`, …).
  final String content;

  /// The reduced-size script style (0.65x base, `height: 1.0`).
  final TextStyle style;

  /// The scaler the surrounding text renders with.
  final TextScaler textScaler;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: box.width,
      height: box.height,
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: Align(
          alignment: alignment,
          child: Text(
            content,
            style: style,
            textScaler: textScaler,
            softWrap: false,
            maxLines: 1,
            overflow: TextOverflow.visible,
          ),
        ),
      ),
    );
  }
}