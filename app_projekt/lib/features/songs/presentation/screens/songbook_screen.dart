import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/presentation/widgets/alphabet_bar.dart';
import 'package:app_projekt/features/songs/presentation/widgets/letter_grid.dart';
import 'package:app_projekt/features/songs/presentation/widgets/search_bar.dart';
import 'package:app_projekt/features/songs/presentation/widgets/song_tile.dart';

/// Main songbook screen.
///
/// Two-column layout spanning the full screen height: the left [Expanded]
/// column holds all the songbook content (search banner, A-Z letter grid and
/// the scrollable recently-opened/song sections with the tags section at the
/// very bottom), while the right column
/// keeps the alphabet index bar at a fixed width and full screen height.
/// Nothing is layered on top of the list, so content never slips under the
/// bar and the layout cannot overflow in any orientation. Tapping a letter
/// (in the grid or in the side index bar) scrolls the list to that letter's
/// section.
class SongbookScreen extends ConsumerStatefulWidget {
  const SongbookScreen({super.key});

  @override
  ConsumerState<SongbookScreen> createState() => _SongbookScreenState();
}

class _SongbookScreenState extends ConsumerState<SongbookScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  final GlobalKey _tagsSectionKey = GlobalKey(debugLabel: 'section-tags');

  /// Whether the top banner (search field + letter grid) is expanded.
  bool _headerVisible = true;

  /// Local Y of the pointer when a pull-down gesture started, used to
  /// re-show the collapsed banner by dragging down from the top edge.
  double? _pullStartDy;

  /// Height of the top zone whose downward drag re-opens the banner.
  static const double _topPullZone = 36.0;

  /// Travel distance (px) of the downward drag that re-opens the banner.
  static const double _pullThreshold = 48.0;

  @override
  void dispose() {
    _scrollController.dispose();
    _sectionKeys.clear();
    super.dispose();
  }

  /// Returns (and caches) the [GlobalKey] of a letter section header so we
  /// can scroll to it later with [Scrollable.ensureVisible].
  GlobalKey _sectionKey(String bucket, String letter) {
    return _sectionKeys.putIfAbsent(
      '$bucket-$letter',
      () => GlobalKey(debugLabel: 'section-$bucket-$letter'),
    );
  }

  /// Scrolls the song list to the first section starting with [letter].
  /// The special letter `#` jumps to the tags section at the very bottom.
  void _scrollToLetter(String letter) {
    if (letter == '#') {
      _scrollToTags();
      return;
    }
    final context =
        _sectionKeys['main-$letter']?.currentContext ??
        _sectionKeys['lyrics-$letter']?.currentContext;
    if (context == null) return;

    Scrollable.ensureVisible(
      context,
      alignment: 0.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  /// Scrolls to the tags section at the bottom of the list; falls back to
  /// the end of the list when the section is not rendered (no tags).
  void _scrollToTags() {
    final context = _tagsSectionKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  /// Local Y coordinate of [position] inside the render box of [context],
  /// or `null` when the layout has no box yet.
  double? _localDy(BuildContext context, Offset position) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox) return null;
    return renderObject.globalToLocal(position).dy;
  }

  /// Re-opens the collapsed top banner when a drag that started near the
  /// top edge travels far enough downwards.
  void _handlePullMove(BuildContext context, Offset position) {
    final start = _pullStartDy;
    if (start == null || start >= _topPullZone) return;
    final current = _localDy(context, position);
    if (current == null || current - start < _pullThreshold) return;
    _pullStartDy = null;
    setState(() => _headerVisible = true);
  }

  /// Groups [songs] by the first letter of the title ('#' for empty titles).
  Map<String, List<SongModel>> _groupByLetter(List<SongModel> songs) {
    final grouped = <String, List<SongModel>>{};
    for (final song in songs) {
      final trimmed = song.title.trim();
      final letter = trimmed.isEmpty ? '#' : trimmed[0].toUpperCase();
      grouped.putIfAbsent(letter, () => []).add(song);
    }
    for (final songsInLetter in grouped.values) {
      songsInLetter.sort((a, b) => a.title.compareTo(b.title));
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final resultsAsync = ref.watch(searchedSongsProvider(query));
    final recentlyAsync = ref.watch(recentlyOpenedSongsProvider);
    final tagsAsync = ref.watch(allTagsProvider);

    final results = resultsAsync.value;
    final titleGroups = _groupByLetter(results?.titleMatches ?? const []);
    final lyricsGroups = _groupByLetter(results?.lyricsMatches ?? const []);
    final activeLetters = <String>{...titleGroups.keys, ...lyricsGroups.keys};

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left column: search banner, letter grid and the scrollable content
        // (recently opened, song sections, tags at the bottom). Its width shrinks to leave
        // room for the alphabet bar, so nothing slips under the bar.
        Expanded(
          child: Column(
            children: [
              if (_headerVisible) ...[
                SongSearchBar(
                  onHideRequested: () => setState(() => _headerVisible = false),
                ),
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: LetterGrid(
                    activeLetters: activeLetters,
                    onLetterTap: _scrollToLetter,
                  ),
                ),
              ],
              Expanded(
                // While the banner is collapsed, a downward drag started at
                // the very top edge of the list re-opens it (Listener is
                // pass-through, so normal scrolling is unaffected).
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Builder(
                        builder: (listContext) => Listener(
                          onPointerDown: (event) =>
                              _pullStartDy = _headerVisible
                              ? null
                              : _localDy(listContext, event.position),
                          onPointerMove: (event) =>
                              _handlePullMove(listContext, event.position),
                          onPointerUp: (_) => _pullStartDy = null,
                          onPointerCancel: (_) => _pullStartDy = null,
                          child: CustomScrollView(
                            controller: _scrollController,
                            slivers: [
                              SliverToBoxAdapter(
                                child: _buildRecentlyOpened(recentlyAsync),
                              ),
                              SliverToBoxAdapter(
                                child: resultsAsync.when(
                                  loading: () => const Padding(
                                    padding: EdgeInsets.all(48.0),
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                                  error: (error, stack) => Padding(
                                    padding: const EdgeInsets.all(24.0),
                                    child: Center(child: Text('Błąd: $error')),
                                  ),
                                  data: (results) => Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: 16.0,
                                    ),
                                    child: _buildResults(
                                      query,
                                      results,
                                      titleGroups,
                                      lyricsGroups,
                                    ),
                                  ),
                                ),
                              ),
                              // Tags live at the very bottom of the list, below
                              // all songs, so song titles start right under the
                              // letter grid.
                              SliverToBoxAdapter(
                                child: _buildTagsSection(tagsAsync),
                              ),
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 32.0),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Discreet restore button while the banner is collapsed:
                    // tapping it brings the search bar and letter grid back.
                    if (!_headerVisible)
                      Positioned(
                        top: 0.0,
                        left: 0.0,
                        child: IconButton(
                          tooltip: 'Pokaż wyszukiwarkę i litery',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.visibility, size: 18),
                          onPressed: () =>
                              setState(() => _headerVisible = true),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Right column: fixed-width alphabet bar stretched to the full
        // screen height (top next to the search banner, 12 px above the
        // bottom edge).
        SizedBox(
          width: 40.0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4.0, 8.0, 6.0, 12.0),
            child: AlphabetBar(
              activeLetters: activeLetters,
              onLetterTap: _scrollToLetter,
            ),
          ),
        ),
      ],
    );
  }

  /// Builds the song list: title matches first, then lyrics matches,
  /// grouped by first letter.
  Widget _buildResults(
    String query,
    SearchResults results,
    Map<String, List<SongModel>> titleGroups,
    Map<String, List<SongModel>> lyricsGroups,
  ) {
    final isSearching = query.trim().isNotEmpty;

    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32.0),
        child: Center(
          child: Text(
            isSearching
                ? 'Brak wyników wyszukiwania'
                : 'Spis treści jest pusty',
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isSearching && titleGroups.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
            child: Text(
              'Tytuły, tytuły alternatywne i tagi',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ..._buildSections(titleGroups, 'main', query, results),
        if (lyricsGroups.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 0.0),
            child: Text(
              'Dopasowania w treści',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ..._buildSections(lyricsGroups, 'lyrics', query, results),
        ],
      ],
    );
  }

  /// Builds a letter section: a header (with a [GlobalKey] used for scroll
  /// navigation) followed by the song tiles. While searching the song
  /// content, tiles in the `lyrics` bucket show the matching line.
  List<Widget> _buildSections(
    Map<String, List<SongModel>> groups,
    String bucket,
    String query,
    SearchResults results,
  ) {
    final letters = groups.keys.toList()..sort();
    final isSearching = query.trim().isNotEmpty;
    final showSnippets = bucket == 'lyrics' && isSearching;
    // Tag subtitles only make sense in the first-tier (title) section.
    final isSearchingTagMatch = bucket == 'main' && isSearching;
    return [
      for (final letter in letters) ...[
        Padding(
          key: _sectionKey(bucket, letter),
          padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
          child: Text(
            letter,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        for (final song in groups[letter]!)
          SongTile(
            song: song,
            lyricsSnippet: showSnippets
                ? _findLyricsSnippet(song.lyrics, query)
                : null,
            tagLabel: isSearchingTagMatch
                ? results.tagMatchesBySongId[song.id]
                : null,
            altTitleMatch:
                isSearchingTagMatch &&
                results.altTitleMatchIds.contains(song.id),
          ),
      ],
    ];
  }

  /// Returns the first lyrics line containing [query] (case-insensitive),
  /// or the first non-empty line when nothing matches literally.
  String? _findLyricsSnippet(String lyrics, String query) {
    final needle = query.trim().toLowerCase();
    final lines = lyrics.split(RegExp(r'[\n-]{1,}')).map((l) => l.trim());
    final nonEmpty = lines.where((l) => l.isNotEmpty);
    for (final line in nonEmpty) {
      if (line.toLowerCase().contains(needle)) return line;
    }
    return nonEmpty.isEmpty ? null : nonEmpty.first;
  }

  Widget _buildRecentlyOpened(AsyncValue<List<SongModel>> snapshot) {
    return snapshot.when(
      data: (songs) {
        if (songs.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
              child: Text(
                'Ostatnio otwierane',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8.0),
            SizedBox(
              height: 80.0,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: songs.length,
                itemBuilder: (context, index) {
                  final song = songs[index];
                  return Container(
                    margin: const EdgeInsets.only(right: 8.0),
                    child: ElevatedButton(
                      onPressed: () {
                        // Open the song in the viewer.
                        context.push('/song-viewer/${song.id}');
                      },
                      child: Text(song.title),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (error, stack) => Center(child: Text('Błąd: $error')),
    );
  }

  /// Tag chips at the bottom of the list. Tapping a tag puts its name in
  /// the search field, so the song list filters by that tag.
  Widget _buildTagsSection(AsyncValue<List<String>> snapshot) {
    final query = ref.watch(searchQueryProvider);
    return snapshot.when(
      data: (tags) {
        if (tags.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              key: _tagsSectionKey,
              padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
              child: const Text(
                'Tagi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8.0),
            SizedBox(
              height: 40.0,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: tags.length,
                itemBuilder: (context, index) {
                  return Container(
                    margin: const EdgeInsets.only(right: 8.0),
                    // Tapping a tag searches the song list for it.
                    child: FilterChip(
                      label: Text(tags[index]),
                      selected:
                          query.trim().toLowerCase() ==
                          tags[index].toLowerCase(),
                      onSelected: (selected) => ref
                          .read(searchQueryProvider.notifier)
                          .setQuery(selected ? tags[index] : ''),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (error, stack) => Center(child: Text('Błąd: $error')),
    );
  }
}
