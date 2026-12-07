import 'package:material_ui/material_ui.dart';

import 'package:app_projekt/features/song_viewer/presentation/widgets/lyrics_text.dart';

/// Turns raw song lyrics (slides separated by `---`) into one continuous
/// text: every slide separator becomes a blank line, no dashes remain.
String buildContinuousLyrics(String lyrics) {
  return lyrics
      .replaceAll(RegExp(r'\s*---\s*'), '\n\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// Card 2 of the instrumentalist / drummer layout: the whole lyrics as a
/// smooth continuous text (separators replaced with `\n\n`).
class ContinuousLyricsView extends StatelessWidget {
  final String lyrics;

  /// When set, a long press on the lyrics opens the song editor.
  final VoidCallback? onLongPress;

  const ContinuousLyricsView({
    super.key,
    required this.lyrics,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final text = buildContinuousLyrics(lyrics);
    if (text.isEmpty) {
      return const Center(
        child: Text(
          'Brak tekstu dla tego utworu',
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 18),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      child: LyricsText(text: text, padding: const EdgeInsets.all(20)),
    );
  }
}
