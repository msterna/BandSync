import 'package:material_ui/material_ui.dart';

/// Vertical A-Z index strip shown on the right edge of the songbook.
///
/// Two ways to navigate:
///  * tap a letter, or
///  * press and drag along the bar — while the pointer is down, an enlarged
///    magnifier bubble floats to the left of the strip showing the letter
///    under the pointer; releasing picks that letter.
///
/// The strip measures its available height with a [LayoutBuilder] and scales
/// every cell to `availableHeight / letters.length`, so it can never overflow
/// even on very short (e.g. landscape) screens. When a cell would be lower
/// than `_compactThreshold` the strip renders every other letter (always
/// keeping the first and the last one), while touch positions are still
/// mapped against the full letter list, so every letter stays reachable.
class AlphabetBar extends StatefulWidget {
  /// Letters that currently have at least one song.
  final Set<String> activeLetters;

  /// Called when an active letter is tapped or picked by dragging.
  final ValueChanged<String> onLetterTap;

  const AlphabetBar({
    super.key,
    required this.activeLetters,
    required this.onLetterTap,
  });

  static const List<String> letters = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'Ł',
    'M',
    'N',
    'O',
    'P',
    'R',
    'S',
    'Ś',
    'T',
    'U',
    'W',
    'V',
    'Z',
    '#',
  ];

  @override
  State<AlphabetBar> createState() => _AlphabetBarState();
}

class _AlphabetBarState extends State<AlphabetBar> {
  /// Index of the letter under the pointer; `null` when not pressing.
  int? _hoveredIndex;

  static const double _barWidth = 28.0;
  static const double _bubbleSize = 38.0;
  static const double _bubbleGap = 8.0;

  /// Cell height below which the strip switches to compact mode.
  static const double _compactThreshold = 11.0;

  /// Fallback total height when the parent gives an unbounded constraint.
  static double get _fallbackHeight => AlphabetBar.letters.length * 18.0;

  /// Indices of the letters to render: all of them, or every other one
  /// (always keeping the first and the last) in compact mode.
  static List<int> _visibleIndices({required bool compact}) {
    final count = AlphabetBar.letters.length;
    if (!compact) return List<int>.generate(count, (index) => index);
    final indices = <int>[for (var i = 0; i < count; i += 2) i];
    if (indices.last != count - 1) indices.add(count - 1);
    return indices;
  }

  /// Maps a local [y] coordinate inside the bar to the full letter-list
  /// index: `(dy / totalHeight) * letters.length`, clamped to the range.
  static int _indexAtY({required double y, required double totalHeight}) {
    if (totalHeight <= 0) return 0;
    final normalized = (y / totalHeight).clamp(0.0, 1.0);
    final index = (normalized * AlphabetBar.letters.length).floor();
    return index.clamp(0, AlphabetBar.letters.length - 1);
  }

  /// Top offset of the magnifier bubble for the letter at [hovered],
  /// clamped so the bubble always stays within the strip's height.
  double _bubbleTop({
    required int hovered,
    required double itemHeight,
    required double totalHeight,
  }) {
    final center = (hovered + 0.5) * itemHeight;
    final maxTop = totalHeight > _bubbleSize ? totalHeight - _bubbleSize : 0.0;
    return (center - _bubbleSize / 2).clamp(0.0, maxTop);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : _fallbackHeight;
        final itemHeight = totalHeight / AlphabetBar.letters.length;
        final compact = itemHeight < _compactThreshold;
        final fontSize = (itemHeight * 0.65).clamp(8.0, 14.0).toDouble();
        final visibleIndices = _visibleIndices(compact: compact);
        final hovered = _hoveredIndex;

        return Align(
          alignment: Alignment.topRight,
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Builder(
                builder: (barContext) {
                  // Pointer handlers use the bar's own box, so the touch
                  // position maps 1:1 onto the full letter list.
                  void updateHover(PointerEvent event) {
                    final renderObject = barContext.findRenderObject();
                    if (renderObject is! RenderBox) return;
                    final local = renderObject.globalToLocal(event.position);
                    final index = _indexAtY(
                      y: local.dy,
                      totalHeight: totalHeight,
                    );
                    if (index != _hoveredIndex) {
                      setState(() => _hoveredIndex = index);
                    }
                  }

                  void endPointer(PointerEvent event) {
                    final index = _hoveredIndex;
                    setState(() => _hoveredIndex = null);
                    if (index == null) return;
                    final letter = AlphabetBar.letters[index];
                    // '#' always jumps to the tags section; other letters
                    // only when they have at least one song.
                    if (letter == '#' ||
                        widget.activeLetters.contains(letter)) {
                      widget.onLetterTap(letter);
                    }
                  }

                  void clearHover(PointerEvent event) {
                    if (_hoveredIndex != null) {
                      setState(() => _hoveredIndex = null);
                    }
                  }

                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: updateHover,
                    onPointerMove: updateHover,
                    onPointerUp: endPointer,
                    onPointerCancel: clearHover,
                    child: Container(
                      width: _barWidth,
                      height: totalHeight,
                      decoration: BoxDecoration(
                        color: const Color(0xE61C1C1E),
                        borderRadius: BorderRadius.circular(14.0),
                        border: Border.all(
                          color: const Color(0x40FFFFFF),
                          width: 1.0,
                        ),
                      ),
                      // Positioned cells (no RenderFlex involved), each
                      // exactly [itemHeight] tall, so the strip fills the
                      // available height without ever overflowing.
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final index in visibleIndices)
                            Positioned(
                              top: index * itemHeight,
                              left: 0,
                              right: 0,
                              height: itemHeight,
                              child: _buildLetter(
                                index: index,
                                fontSize: fontSize,
                                hovered: hovered,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (hovered != null)
                Positioned(
                  right: _barWidth + _bubbleGap,
                  top: _bubbleTop(
                    hovered: hovered,
                    itemHeight: itemHeight,
                    totalHeight: totalHeight,
                  ),
                  child: _buildBubble(AlphabetBar.letters[hovered]),
                ),
            ],
          ),
        );
      },
    );
  }

  /// A single letter cell: centered text with a line height of 1.0 so it
  /// always fits inside its [itemHeight] slot.
  Widget _buildLetter({
    required int index,
    required double fontSize,
    int? hovered,
  }) {
    final letter = AlphabetBar.letters[index];
    final isActive = widget.activeLetters.contains(letter);
    final isHovered = index == hovered;
    return Center(
      child: Text(
        letter,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.0,
          fontWeight: isActive || isHovered ? FontWeight.w800 : FontWeight.w600,
          color: isActive || isHovered
              ? const Color(0xFFFFB74D)
              : const Color(0xFFFFFFFF),
        ),
      ),
    );
  }

  /// Enlarged magnifier bubble shown to the left of the strip while the
  /// pointer is pressed.
  Widget _buildBubble(String letter) {
    return Container(
      width: _bubbleSize,
      height: _bubbleSize,
      decoration: BoxDecoration(
        color: const Color(0xF21C1C1E),
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: const Color(0x66FFFFFF), width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8.0,
            offset: Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: const TextStyle(
          fontSize: 22.0,
          height: 1.0,
          fontWeight: FontWeight.w800,
          color: Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}
