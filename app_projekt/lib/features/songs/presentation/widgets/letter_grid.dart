import 'package:material_ui/material_ui.dart';

/// Responsive A-Z letter grid built with [Wrap] (fixed-size tiles, no fixed
/// grid height) so it adapts to any screen width and orientation without
/// overflow. Only letters that currently have at least one song are tappable.
class LetterGrid extends StatelessWidget {
  /// Letters that currently have at least one song.
  final Set<String> activeLetters;

  /// Called when an active letter tile is tapped.
  final ValueChanged<String> onLetterTap;

  const LetterGrid({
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Wrap(
      spacing: 6.0,
      runSpacing: 6.0,
      children: [
        for (final letter in letters)
          _LetterTile(
            letter: letter,
            // '#' always jumps to the tags section, even with no songs.
            isActive: letter == '#' || activeLetters.contains(letter),
            containerColor: scheme.primaryContainer,
            activeColor: scheme.onPrimaryContainer,
            inactiveColor: scheme.outline,
            onTap: () => onLetterTap(letter),
          ),
      ],
    );
  }
}

class _LetterTile extends StatelessWidget {
  final String letter;
  final bool isActive;
  final Color containerColor;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _LetterTile({
    required this.letter,
    required this.isActive,
    required this.containerColor,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36.0,
      height: 36.0,
      child: Material(
        color: isActive ? containerColor : Colors.transparent,
        borderRadius: BorderRadius.circular(8.0),
        child: InkWell(
          borderRadius: BorderRadius.circular(8.0),
          onTap: isActive ? onTap : null,
          child: Center(
            child: Text(
              letter,
              style: TextStyle(
                fontSize: 14.0,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w400,
                color: isActive ? activeColor : inactiveColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
