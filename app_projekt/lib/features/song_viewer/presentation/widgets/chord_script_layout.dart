import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_projekt/features/songs/domain/chord_script_parser.dart';

/// Builds the renderable span tree for chord text that uses the `^`
/// (superscript) / `_` (subscript) script markers, together with the exact
/// [PlaceholderDimensions] the AUTO [TextPainter] measurement must use.
///
/// Measure/render contract: [buildSpan] and [placeholderDimensions] derive
/// every geometry value from the SAME [TextStyle] and the same
/// [TextPainter] measurement of the very strings the rendered widgets draw
/// — the fitted line can therefore never cross the card margins, and the
/// stacked blocks keep the monospace columns aligned (a block is exactly
/// `max(upper.length, lower.length)` monospace glyph widths wide).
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

  /// Relative size of a script run: ~0.68x of the base chord font.
  static const double scriptScale = 0.68;

  /// The style every script run is drawn with: the base chord style shrunk
  /// to [scriptScale], same monospace family + fallback and same chord
  /// colour, with `height: 1.0` so each part's line box (and therefore the
  /// measured placeholder height) is exactly its font size.
  static TextStyle scriptStyleOf(TextStyle base) {
    return TextStyle(
      inherit: false,
      fontSize: (base.fontSize ?? 0.0) * scriptScale,
      height: 1.0,
      letterSpacing: 0.0,
      fontWeight: base.fontWeight ?? FontWeight.w400,
      color: base.color,
      fontFamily: base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
    );
  }

  /// Width and height of [content] drawn at [scriptStyle] under
  /// [textScaler] — the exact size the rendered [Text] widget (and
  /// therefore the placeholder box) takes. [textScaler] must be the same
  /// scaler the surrounding text renders with (AUTO: `noScaling`; manual:
  /// the resolved MediaQuery scaler) so the box and the drawn child never
  /// disagree under Dynamic Type.
  static Size _measure(
    String content,
    TextStyle scriptStyle,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: content, style: scriptStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    return painter.size;
  }

  /// The full span tree for [base]: plain runs become [TextSpan]s with the
  /// base style, script runs become [WidgetSpan]s whose placeholder boxes
  /// match [placeholderDimensions] one-for-one.
  ///
  /// [textScaler] must be the scaler the surrounding text renders with
  /// (AUTO: `TextScaler.noScaling`; manual: the resolved MediaQuery
  /// scaler): the child [Text]s and the placeholder geometry then agree on
  /// the drawn size under Dynamic Type too.
  InlineSpan buildSpan(TextStyle base, {TextScaler textScaler = TextScaler.noScaling}) {
    final scriptStyle = scriptStyleOf(base);
    final children = <InlineSpan>[];
    for (final token in _tokens) {
      switch (token) {
        case ChordScriptText(:final String text):
          children.add(TextSpan(text: text, style: base));
        case ChordScriptSuperscript(:final String content):
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.aboveBaseline,
              baseline: TextBaseline.alphabetic,
              child: Text(
                content,
                style: scriptStyle,
                textScaler: textScaler,
              ),
            ),
          );
        case ChordScriptSubscript(:final String content):
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.belowBaseline,
              baseline: TextBaseline.alphabetic,
              child: Text(
                content,
                style: scriptStyle,
                textScaler: textScaler,
              ),
            ),
          );
        case ChordScriptStacked(:final String upper, :final String lower):
          final upperSize = _measure(upper, scriptStyle, textScaler);
          final lowerSize = _measure(lower, scriptStyle, textScaler);
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: _StackedScriptBlock(
                width:
                    upperSize.width > lowerSize.width
                        ? upperSize.width
                        : lowerSize.width,
                upperHeight: upperSize.height,
                lowerHeight: lowerSize.height,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      upper,
                      style: scriptStyle,
                      textScaler: textScaler,
                    ),
                    Text(
                      lower,
                      style: scriptStyle,
                      textScaler: textScaler,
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
    final scriptStyle = scriptStyleOf(base);
    final dimensions = <PlaceholderDimensions>[];
    for (final token in _tokens) {
      switch (token) {
        case ChordScriptText():
          break;
        case ChordScriptSuperscript(:final String content):
          final size = _measure(content, scriptStyle, textScaler);
          dimensions.add(
            PlaceholderDimensions(
              size: size,
              alignment: PlaceholderAlignment.aboveBaseline,
              baseline: TextBaseline.alphabetic,
            ),
          );
        case ChordScriptSubscript(:final String content):
          final size = _measure(content, scriptStyle, textScaler);
          dimensions.add(
            PlaceholderDimensions(
              size: size,
              alignment: PlaceholderAlignment.belowBaseline,
              baseline: TextBaseline.alphabetic,
            ),
          );
        case ChordScriptStacked(:final String upper, :final String lower):
          final upperSize = _measure(upper, scriptStyle, textScaler);
          final lowerSize = _measure(lower, scriptStyle, textScaler);
          dimensions.add(
            PlaceholderDimensions(
              size: Size(
                upperSize.width > lowerSize.width
                    ? upperSize.width
                    : lowerSize.width,
                upperSize.height + lowerSize.height,
              ),
              // Baseline-aligned: the split between the two parts sits
              // exactly on the chord baseline (upper above, lower below).
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              baselineOffset: upperSize.height,
            ),
          );
      }
    }
    return dimensions;
  }
}

/// Fixed-size box for a stacked superscript+subscript block: it enforces
/// the measured placeholder size on its [Column] child and reports
/// [upperHeight] as its alphabetic baseline, so the paragraph engine places
/// the split between the two parts exactly on the chord baseline — the
/// same value [ChordScriptLayout.placeholderDimensions] feeds to the
/// measurement painter.
class _StackedScriptBlock extends SingleChildRenderObjectWidget {
  const _StackedScriptBlock({
    required this.width,
    required this.upperHeight,
    required this.lowerHeight,
    required super.child,
  });

  final double width;
  final double upperHeight;
  final double lowerHeight;

  @override
  _RenderStackedScriptBlock createRenderObject(BuildContext context) {
    return _RenderStackedScriptBlock(
      width: width,
      upperHeight: upperHeight,
      lowerHeight: lowerHeight,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStackedScriptBlock renderObject,
  ) {
    renderObject
      ..width = width
      ..upperHeight = upperHeight
      ..lowerHeight = lowerHeight;
  }
}

class _RenderStackedScriptBlock extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderStackedScriptBlock({
    required this.width,
    required this.upperHeight,
    required this.lowerHeight,
  });

  double width;
  double upperHeight;
  double lowerHeight;

  /// The block always takes the measured placeholder size; the [Column]
  /// child's natural size is exactly that size (its two line boxes were
  /// measured with the same [TextPainter] path), so nothing overflows.
  @override
  void performLayout() {
    child!.layout(
      BoxConstraints.tight(Size(width, upperHeight + lowerHeight)),
    );
    size = Size(width, upperHeight + lowerHeight);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    return baseline == TextBaseline.alphabetic
        ? upperHeight
        : super.computeDistanceToActualBaseline(baseline);
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    return baseline == TextBaseline.alphabetic ? upperHeight : null;
  }
}