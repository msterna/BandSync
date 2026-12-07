import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

class SongTile extends StatelessWidget {
  final SongModel song;

  /// Matching lyrics line shown while searching the song content; `null`
  /// renders the tile without a subtitle.
  final String? lyricsSnippet;

  /// Tag name when the song was found via a tag match; renders a
  /// `Tag: <name>` subtitle under the title.
  final String? tagLabel;

  /// True when the song was found via an alternative title only; renders a
  /// `→ Tytuł główny` subtitle under the title.
  final bool altTitleMatch;

  const SongTile({
    super.key,
    required this.song,
    this.lyricsSnippet,
    this.tagLabel,
    this.altTitleMatch = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      child: ListTile(
        title: Text(song.title),
        subtitle: lyricsSnippet != null
            ? Text(lyricsSnippet!, maxLines: 2, overflow: TextOverflow.ellipsis)
            : tagLabel != null
            ? Text('Tag: $tagLabel')
            : (altTitleMatch ? const Text('→ Tytuł główny') : null),
        onTap: () {
          // Navigate to song viewer
          context.push('/song-viewer/${song.id}');
        },
      ),
    );
  }
}