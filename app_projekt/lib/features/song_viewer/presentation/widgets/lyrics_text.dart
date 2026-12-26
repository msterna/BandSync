import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/songs/domain/chord_script_parser.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/chord_script_layout.dart';

/// The horizontal alignment of a lyrics block and its lines.
enum LyricsAlignment {
  /// Centered block, centered lines (the Vocalist slide view: the text is
  /// read from a distance and should sit in the middle of the screen).
  center,

  /// Left-aligned block, left-aligned lines (instrumental views: the text and
  /// chords stay pinned to the left edge so the chord-over-syllable layout is
  /// never broken).
  left,
}

/// Renders a block of lyrics (or chords) with the active font-size mode.
///
/// In AUTO mode the largest font that fits the available space is computed
/// with a [TextPainter] binary search against the card window measured by
/// the outer [LayoutBuilder] (above the scroll views), so the font fits the
/// visible card instead of growing beyond it. The fit box is always the
/// smaller of the finite parent constraint and the SAFE area (the media
/// padding — Dynamic Island / notch insets — is excluded in every path),
/// minus the widget's own horizontal [padding] and a 2 px sub-pixel slack
/// ([autoFitSlackPx]) for the iOS CoreText rendering, so a fitted line
/// never crosses the screen edge and the horizontal scroll view below
/// stays at zero scroll extent. When [horizontal] is set the block keeps
/// [Text.softWrap] disabled (chords: exact whitespace) and scrolls
/// horizontally only as a safety net for manual font sizes: in AUTO mode
/// the chord floor (6 px) is low enough that even a 90-glyph line fits a
/// 393 px portrait screen, so a fitted chord sheet never scrolls.
///
/// Measure/render contract: the AUTO fit is computed with
/// `TextScaler.noScaling`, and the rendered [Text] is pinned to
/// `TextScaler.noScaling` as well — the iOS system Dynamic Type scaler
/// must not multiply the already screen-exact size at render time (it
/// applied only to manual font modes, where the size is a fixed choice).
class LyricsText extends ConsumerWidget {
  final String text;
  final Color color;
  final bool horizontal;
  final bool monospace;
  final EdgeInsets padding;

  /// Horizontal alignment of the block and its lines in the wrapped
  /// (non-horizontal) layout. The horizontal chord layout is ALWAYS left —
  /// the chords sit above their syllables with exact whitespace and must
  /// never be re-aligned.
  final LyricsAlignment alignment;

  /// Upper bound of the AUTO binary search for this widget. The Vocalist
  /// slide view raises it (projector / iPad) so the text can fill a large
  /// screen; chord sheets and continuous lyrics keep the default.
  final double maxAutoSize;

  /// Line-height multiplier for the rendered AND measured text (the
  /// measure/render contract requires both to agree). The Vocalist slide
  /// view tightens it toward PowerPoint proportions; the default keeps the
  /// existing 1.35 for chords and continuous lyrics.
  final double lineHeight;

  /// Parse the `^` (superscript) / `_` (subscript) chord-script markers in
  /// this text and render them as reduced-size runs (stacked `^…_…` pairs
  /// as one vertical column). ONLY the chord sheet (the chords card) turns
  /// this on: song lyrics, vocalist slides and musician notes keep the
  /// markers as literal text. A text without any parseable marker keeps the
  /// plain single-[TextSpan] path — measurement and render stay
  /// byte-identical to the pre-script behaviour.
  final bool parseChordScript;

  const LyricsText({
    super.key,
    required this.text,
    this.color = const Color(0xFFEDEDED),
    this.horizontal = false,
    this.monospace = false,
    this.padding = EdgeInsets.zero,
    this.alignment = LyricsAlignment.center,
    this.maxAutoSize = _defaultMaxAutoSize,
    this.lineHeight = _defaultLineHeight,
    this.parseChordScript = false,
  });

  /// Default upper bound of the AUTO binary search (chord sheets and
  /// continuous lyrics). The Vocalist slide view overrides it.
  static const double _defaultMaxAutoSize = 96.0;

  /// Default line-height multiplier (chord sheets and continuous lyrics).
  static const double _defaultLineHeight = 1.35;

  /// Sub-pixel slack subtracted from the AUTO fit box in BOTH dimensions.
  /// iOS CoreText renders a line a hair wider/taller than the
  /// [TextPainter] measurement (advance rounding); the slack keeps a
  /// fitted line inside the screen edges so that, in the horizontal
  /// layout, the surrounding [SingleChildScrollView] has zero scroll
  /// extent and the margins can never be dragged off screen.
  static const double autoFitSlackPx = 2.0;

  /// Readable lower bound for AUTO continuous text: very long lyrics stay
  /// scrollable instead of shrinking below legibility.
  static const double _minAutoSize = 14.0;

  /// Lower bound for AUTO monospace chord sheets — deliberately far below
  /// the continuous-text floor. A chord line is a fixed-width diagram, not
  /// prose: on a narrow screen (393 px portrait, safe width minus the 16 px
  /// card margins is 359 px) a long spaced-out line must shrink to the full
  /// safe width — in Menlo (0.6 em/glyph) an 85-glyph line fits at ~7 px
  /// — instead of stopping at 13 px, spilling out of the screen and
  /// forcing a horizontal scroll. Only manual font sizes keep the
  /// scrollable fallback; AUTO always fits.
  static const double _minAutoChordsSize = 6.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Chord sheets are stored with whitespace preserved verbatim. A tab
    // typed or pasted into the editor would be measured by the AUTO
    // TextPainter with Flutter's own tab stops but rendered by iOS
    // CoreText with its own, and the two widths disagree — exactly the
    // measure/render mismatch that lets a "fitted" line cross the screen
    // edge. Normalize tabs to single spaces in the monospace (chord) path
    // so measurement and render always agree. Wrapped lyrics keep their
    // original characters: there the width of a tab line never escapes
    // the viewport because the text reflows anyway.
    final text = monospace ? this.text.replaceAll('\t', ' ') : this.text;

    // Chord-script markers (^ / _) are parsed ONLY for the chord section
    // (the chords card sets [parseChordScript]): a sheet without any
    // parseable marker keeps the plain single-[TextSpan] path — measure and
    // render stay byte-identical to the pre-script behaviour — and lyrics,
    // slides and notes never enable it, so their markers stay literal.
    final ChordScriptLayout? scriptLayout =
        monospace && parseChordScript && ChordScriptParser.hasMarkers(text)
            ? ChordScriptLayout(text)
            : null;

    final mode = ref
        .watch(songFontSizeModeProvider)
        .when(
          data: (mode) => mode,
          loading: () => SongFontSizeMode.medium,
          error: (_, _) => SongFontSizeMode.medium,
        );

    // Reading the media query here makes this widget rebuild directly on
    // window resizes, so AUTO mode re-fits immediately even in layouts
    // whose constraints do not change on their own. The fallback box is
    // the SAFE area, never the raw screen size: in landscape the
    // left/right padding is the Dynamic Island / notch and must not be
    // counted as usable space.
    final mediaQuery = MediaQuery.of(context);
    // Named `mediaPadding` (not `padding`!) — this must not shadow the
    // widget's own [padding] field used for the text box below.
    final mediaPadding = mediaQuery.padding;
    final safeWidth = mediaQuery.size.width -
        math.max(0.0, mediaPadding.left + mediaPadding.right);
    final safeHeight = mediaQuery.size.height -
        math.max(0.0, mediaPadding.top + mediaPadding.bottom);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Card window: the SMALLER of the finite parent constraint and the
        // safe area, in every path. A constraint backed by a surrounding
        // SafeArea is already exactly the safe size (the `min` never
        // double-subtracts the insets); a constraint that is NOT backed by
        // a SafeArea ancestor still spans the media padding (the Dynamic
        // Island / notch in landscape) and must not be counted as usable
        // space; when the parent hands out an unbounded axis (e.g. the
        // width inside a horizontal scroll view) only the safe area is
        // known.
        final viewportWidth = math.min(
          constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : double.infinity,
          safeWidth,
        );
        final viewportHeight = math.min(
          constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : double.infinity,
          safeHeight,
        );

        // The text box lives inside [padding]; AUTO must fit both
        // dimensions of that box. The box spans the FULL available height —
        // no extra bottom reserve is subtracted (the Vocalist slide view
        // used to reserve the bottom touch band, which capped an 8-line
        // verse at ~642 px on a 1512x868 screen instead of filling it).
        // The [autoFitSlackPx] slack keeps the fitted text away from the
        // card edges despite sub-pixel rounding and the slightly wider iOS
        // CoreText rendering — with it, a fitted horizontal line is shorter
        // than the card, so the scroll view below can never scroll the
        // margins off screen.
        final boxWidth = math.max(
          0.0,
          viewportWidth - padding.horizontal - autoFitSlackPx,
        );
        final boxHeight = math.max(
          0.0,
          viewportHeight - padding.vertical - autoFitSlackPx,
        );

        final fixedSize = mode.fixedSize;
        final fontSize = fixedSize ??
            _autoFit(
              // With chord-script markers the fitted span tree carries
              // WidgetSpans; the measurement painter must see exactly the
              // placeholder boxes the render produces (same strings, same
              // script style, same TextPainter path) or the fit would
              // disagree with the drawn card.
              spanFor: scriptLayout != null
                  ? (style) => scriptLayout.buildSpan(style)
                  : (style) => TextSpan(text: text, style: style),
              placeholderFor: scriptLayout?.placeholderDimensions,
              maxWidth: boxWidth,
              maxHeight: boxHeight,
              noWrap: horizontal,
              maxAutoSize: maxAutoSize,
              // Measured with the very style the text is rendered with
              // (same fontFamily / fontFamilyFallback / height) — a
              // different measurement font underestimates the widest line
              // (the monospace chord font is wider than the UI default)
              // and lets chord lines overflow the card. The [lineHeight] is
              // pinned here too so the measure and render never disagree on
              // the line spacing.
              styleFor: (size) => _textStyle(
                size,
                color: color,
                monospace: monospace,
                lineHeight: lineHeight,
              ),
            );

        final style = _textStyle(
          fontSize,
          color: color,
          monospace: monospace,
          lineHeight: lineHeight,
        );

        // AUTO mode computed the size exactly against the card window with
        // the UNSCALED [TextPainter], so the iOS system Dynamic Type scaler
        // (`MediaQuery.textScalerOf`, e.g. 1.4x on an iPhone with an
        // increased text size) must NOT be applied on top of it: a scaled
        // render is larger than the fit and crosses the screen edges.
        // Manual modes keep the system scaler — their size is a fixed user
        // choice, not a fitted one.
        final TextScaler? textScaler =
            fixedSize == null ? TextScaler.noScaling : null;

        // The scaler the script runs must render with: AUTO fits (and
        // measures) with `noScaling`, manual mode lets the iOS system
        // scaler through — exactly the scaler the surrounding text gets,
        // so the placeholder boxes and the drawn children never disagree
        // under Dynamic Type.
        final TextScaler scriptScaler =
            fixedSize == null ? TextScaler.noScaling : mediaQuery.textScaler;

        // The horizontal chord layout is ALWAYS left-aligned (the chords sit
        // above their syllables with exact whitespace); the wrapped layout
        // follows the [alignment] parameter.
        final textAlign = horizontal || alignment == LyricsAlignment.left
            ? TextAlign.left
            : TextAlign.center;

        final content = scriptLayout != null
            ? Text.rich(
                scriptLayout.buildSpan(style, textScaler: scriptScaler),
                style: style,
                textScaler: textScaler,
                textAlign: textAlign,
                softWrap: !horizontal,
              )
            : Text(
                text,
                style: style,
                textScaler: textScaler,
                textAlign: textAlign,
                softWrap: !horizontal,
              );

        if (horizontal) {
          // Safety net only: in AUTO mode the fitted line is at most
          // `viewport - padding - autoFitSlackPx` wide, so this scroll
          // view's content never exceeds the viewport and the margins
          // cannot be scrolled off the screen edge. It scrolls when the
          // text genuinely does not fit (manual font sizes, very long
          // lines at the legibility floor).
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: padding,
              child: Align(alignment: Alignment.centerLeft, child: content),
            ),
          );
        }

        // Wrapped layout: the block follows [alignment] — centered for the
        // Vocalist slide view, pinned to the top-left for instrumental views.
        final block = alignment == LyricsAlignment.left
            ? Align(alignment: Alignment.topLeft, child: content)
            : Center(child: content);

        return SingleChildScrollView(
          child: Padding(
            padding: padding,
            child: block,
          ),
        );
      },
    );
  }

  /// Shared AUTO-mode 2D auto-fit: the largest font size in
  /// `[minAutoSize, maxAutoSize]` for which [fits] returns true, found with
  /// a binary search (12 iterations). Callers supply the [TextPainter]
  /// fitting criterion so different layouts can reuse the search:
  ///
  /// - [LyricsText] (continuous text / chords) checks the longest line and
  ///   the whole block;
  /// - the violinist title card checks the longest single WORD against the
  ///   width (each title word sits on its own line, so no wrapping applies)
  ///   and the stacked words against the height.
  ///
  /// The result is clamped to the minimum [minAutoSize]: continuous lyrics
  /// stay oversized (and scrollable where wrapped) instead of shrinking
  /// below legibility, while chord sheets pass a lower
  /// [_minAutoChordsSize] so very long lines fit instead of scrolling.
  static double autoFitFontSize({
    required double maxWidth,
    required double maxHeight,
    required bool Function(double fontSize) fits,
    double maxAutoSize = 96.0,
    double minAutoSize = 14.0,
  }) {
    if (maxWidth <= 0 || maxHeight <= 0) return minAutoSize;

    if (fits(maxAutoSize)) return maxAutoSize;
    if (!fits(minAutoSize)) return minAutoSize;

    var low = minAutoSize;
    var high = maxAutoSize;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2;
      if (fits(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return math.min(low, maxAutoSize);
  }

  /// The AUTO font size a monospace chord sheet of [text] gets inside a
  /// [maxWidth] x [maxHeight] box: the largest size (down to the
  /// [_minAutoChordsSize] floor) for which every line — whitespace
  /// included — fits both dimensions. Public so tests can assert the
  /// fitted size of a concrete line against a concrete box without
  /// pumping the full view (the measurement goes through the exact
  /// rendering style: Menlo, letterSpacing 0.0, height 1.35).
  static double fitChordFontSize({
    required String text,
    required double maxWidth,
    required double maxHeight,
  }) {
    return _autoFit(
      spanFor: (style) => TextSpan(text: text, style: style),
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      noWrap: true,
      styleFor: (size) =>
          _textStyle(size, color: const Color(0xFFF5F5F5), monospace: true),
    );
  }

  /// The exact [TextStyle] the rendered text uses. The AUTO-mode
  /// [TextPainter] measurement must go through it as well: measuring with
  /// a different font (e.g. the UI default instead of the monospace chord
  /// font) underestimates the widest line and lets chord lines overflow
  /// the card into the horizontal scroll.
  ///
  /// [TextStyle.inherit] is `false` and every layout-relevant property
  /// (`fontSize`, `height`, `letterSpacing`, `fontWeight`, the monospace
  /// family + fallback) is pinned explicitly on purpose: a [Text] with
  /// `inherit: true` (the default) MERGES its style with the enclosing
  /// [DefaultTextStyle] at render time, so any property left `null` here
  /// — or any future theme change — would silently pick up the theme's
  /// value (Material 3 injects 0.25 px of letterSpacing per glyph!) while
  /// the [TextPainter] measurement, which sees only this style, would
  /// disagree with the render and let fitted lines cross the margins.
  /// The [TextPainter] ignores `inherit`, so pinning it here keeps the
  /// measurement and the render on the very same style. (The chord
  /// family is identical in both: 'Menlo' + the 'Courier New' /
  /// 'monospace' fallback, resolved the same way at measure and render
  /// time on iOS.)
  static TextStyle _textStyle(
    double fontSize, {
    required Color color,
    required bool monospace,
    double lineHeight = _defaultLineHeight,
  }) {
    return TextStyle(
      inherit: false,
      fontSize: fontSize,
      height: lineHeight,
      letterSpacing: 0.0,
      fontWeight: FontWeight.w400,
      color: color,
      fontFamily: monospace ? 'Menlo' : null,
      fontFamilyFallback: monospace
          ? const ['Courier New', 'monospace']
          : null,
    );
  }

  /// Finds the largest font size (in the readable range, up to
  /// [maxAutoSize]) that renders the whole block inside the given 2D box.
  ///
  /// A size is accepted only when BOTH hold:
  ///  * the widest single line measured without any width limit
  ///    (`maxWidth: double.infinity`) fits [maxWidth], so no line is forced
  ///    to wrap into a shorter-but-taller shape (chords: no line crosses the
  ///    viewport width at 100% preserved whitespace), and
  ///  * the full multi-line block laid out at [maxWidth] has
  ///    `textPainter.height <= maxHeight` (chords: the line count fits the
  ///    viewport height).
  ///
  /// [styleFor] produces the exact rendering style for a candidate size —
  /// the measurement and the render must never disagree on the font.
  ///
  /// [spanFor] builds the span tree that is measured AND rendered for a
  /// candidate style (a plain [TextSpan] for marker-free text; the chord
  /// script layout's `Text.rich` tree — with [WidgetSpan]s — when `^`/`_`
  /// markers are present). [placeholderFor], when non-null, supplies the
  /// [PlaceholderDimensions] the measurement painters must be given for the
  /// span tree's placeholders, so the fitted size is computed against
  /// exactly the boxes the render draws.
  static double _autoFit({
    required InlineSpan Function(TextStyle style) spanFor,
    List<PlaceholderDimensions> Function(TextStyle style)? placeholderFor,
    required double maxWidth,
    required double maxHeight,
    required bool noWrap,
    required TextStyle Function(double fontSize) styleFor,
    double maxAutoSize = _defaultMaxAutoSize,
  }) {
    // Readable lower bound: continuous text stays at 14 px, monospace
    // chord sheets at 13 px.
    final minSize = noWrap ? _minAutoChordsSize : _minAutoSize;

    bool fits(double size) {
      final style = styleFor(size);
      final span = spanFor(style);
      final placeholders = placeholderFor?.call(style);

      // Both painters pin `textScaler: TextScaler.noScaling` explicitly
      // (it is also the constructor default, but the pin makes the
      // measure/render contract visible in one place): the AUTO render is
      // unscaled too, so the iOS system Dynamic Type scaler must never be
      // applied to the fitted size in either direction of the pair.
      //
      // Natural width of the longest single line: no wrapping, no width cap.
      final natural = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )
        ..setPlaceholderDimensions(placeholders)
        ..layout(maxWidth: double.infinity);
      if (natural.width > maxWidth) return false;

      // Total height of the block at the available width. For no-wrap
      // (monospace) chords the width check above already guarantees that
      // no line wraps, so the height is (line count) x line height.
      final block = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )
        ..setPlaceholderDimensions(placeholders)
        ..layout(maxWidth: noWrap ? double.infinity : maxWidth);
      return block.height <= maxHeight;
    }

    return autoFitFontSize(
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      fits: fits,
      maxAutoSize: maxAutoSize,
      minAutoSize: minSize,
    );
  }
}
