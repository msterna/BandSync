import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';

/// Renders a block of lyrics (or chords) with the active font-size mode.
///
/// In AUTO mode the largest font that fits the available space is computed
/// with a [TextPainter] binary search, so the text never needs scrolling.
/// When [horizontal] is set the block keeps [Text.softWrap] disabled
/// (chords: exact whitespace) and scrolls horizontally instead.
class LyricsText extends ConsumerWidget {
  final String text;
  final Color color;
  final bool horizontal;
  final bool monospace;
  final EdgeInsets padding;

  /// Extra vertical space reserved at the bottom (e.g. the slide counter or
  /// the bottom touch zone) that AUTO mode must keep the text clear of.
  final double bottomReserve;

  const LyricsText({
    super.key,
    required this.text,
    this.color = const Color(0xFFEDEDED),
    this.horizontal = false,
    this.monospace = false,
    this.padding = EdgeInsets.zero,
    this.bottomReserve = 0,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref
        .watch(songFontSizeModeProvider)
        .when(
          data: (mode) => mode,
          loading: () => SongFontSizeMode.medium,
          error: (_, _) => SongFontSizeMode.medium,
        );

    // Reading the screen size here makes this widget rebuild directly on
    // window resizes, so AUTO mode re-fits immediately even in layouts
    // whose constraints do not change on their own.
    final screenSize = MediaQuery.sizeOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // A horizontal scroller (or unbounded layout) must not constrain
        // the width: the text block then only has to fit the height.
        final maxWidth = horizontal || !constraints.maxWidth.isFinite
            ? double.infinity
            : constraints.maxWidth;
        // AUTO must fit both dimensions: the available height shrinks by the
        // vertical padding and the reserved bottom space.
        final reservedHeight =
            padding.vertical + (horizontal ? 0.0 : bottomReserve);
        final maxHeight = constraints.maxHeight.isFinite
            ? math.max(0.0, constraints.maxHeight - reservedHeight)
            : math.max(0.0, screenSize.height - reservedHeight);

        final fixedSize = mode.fixedSize;
        final fontSize = fixedSize ?? _autoFit(text, maxWidth, maxHeight);

        final style = TextStyle(
          fontSize: fontSize,
          height: 1.35,
          color: color,
          fontFamily: monospace ? 'Menlo' : null,
          fontFamilyFallback: monospace
              ? const ['Courier New', 'monospace']
              : null,
        );

        final content = Text(
          text,
          style: style,
          textAlign: TextAlign.center,
          softWrap: !horizontal,
        );

        if (horizontal) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: padding,
              child: Align(alignment: Alignment.centerLeft, child: content),
            ),
          );
        }

        return SingleChildScrollView(
          child: Padding(
            padding: padding,
            child: Center(child: content),
          ),
        );
      },
    );
  }

  /// Finds the largest font size (12–96) that renders the whole block inside
  /// the available width and height (binary search with [TextPainter]).
  ///
  /// A size is accepted only when BOTH hold:
  ///  * the widest single line measured without any width limit
  ///    (`maxWidth: double.infinity`) fits [maxWidth], so no line is forced
  ///    to wrap into a shorter-but-taller shape, and
  ///  * the full multi-line block laid out at [maxWidth] has
  ///    `textPainter.height <= maxHeight`.
  static double _autoFit(String text, double maxWidth, double maxHeight) {
    bool fits(double size) {
      final style = TextStyle(fontSize: size, height: 1.35);

      // Natural width of the longest single line: no wrapping, no width cap.
      final natural = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: double.infinity);
      if (natural.width > maxWidth) return false;

      // Total height of the wrapped multi-line block at the available width.
      final block = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
      return block.height <= maxHeight;
    }

    const double minSize = 12;
    const double maxSize = 96;
    if (fits(maxSize)) return maxSize;
    if (!fits(minSize)) return minSize;

    var low = minSize;
    var high = maxSize;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2;
      if (fits(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return math.min(low, maxSize);
  }
}
