import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/songs/domain/polish_collation.dart';
import 'package:app_projekt/features/songs/presentation/providers/song_selection_provider.dart';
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
///
/// While the home app bar is collapsed ([showRestoreButton] is true), the
/// right column grows a discreet semi-transparent eye button at its very
/// top — above letter A, on the bar's vertical axis — which re-opens the
/// app bar via [onRestoreButtonPressed]. The left column is never offset:
/// the search bar always sits at the very top of the safe area.
class SongbookScreen extends ConsumerStatefulWidget {
  /// Whether the restore (eye) button is shown at the top of the
  /// alphabet-bar column; true only while the home app bar is hidden.
  final bool showRestoreButton;

  /// Called when the restore button is tapped; re-shows the collapsed app
  /// bar in the home screen.
  final VoidCallback? onRestoreButtonPressed;

  const SongbookScreen({
    super.key,
    this.showRestoreButton = false,
    this.onRestoreButtonPressed,
  });

  @override
  ConsumerState<SongbookScreen> createState() => _SongbookScreenState();
}

class _SongbookScreenState extends ConsumerState<SongbookScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  final GlobalKey _tagsSectionKey = GlobalKey(debugLabel: 'section-tags');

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

  /// Groups [songs] by the first letter of the title ('#' for empty titles).
  Map<String, List<SongModel>> _groupByLetter(List<SongModel> songs) {
    final grouped = <String, List<SongModel>>{};
    for (final song in songs) {
      final trimmed = song.title.trim();
      final letter = trimmed.isEmpty ? '#' : trimmed[0].toUpperCase();
      grouped.putIfAbsent(letter, () => []).add(song);
    }
    for (final songsInLetter in grouped.values) {
      // Polish alphabetical order: diacritic titles (Ą, Ł, Ś, Ź, Ż...)
      // sort at their alphabet positions, not after `Z`.
      songsInLetter.sort((a, b) => comparePolishText(a.title, b.title));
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
    // Mirror the currently visible (search-filtered) song ids into the
    // selection state so the app bar's select-all checkbox acts on
    // exactly the songs the user can see. The sync runs in a post-frame
    // callback: HomeScreen's app bar watches the same provider, and
    // modifying it during build would mark that widget dirty mid-frame.
    final visibleSongIds = <String>[
      ...?results?.titleMatches.map((song) => song.id),
      ...?results?.lyricsMatches.map((song) => song.id),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(songbookSelectionProvider.notifier)
          .syncVisibleSongIds(visibleSongIds);
    });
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
              // Search bar and letter grid are always visible at the top of
              // the list; only the HomeScreen app bar collapses now.
              const SongSearchBar(),
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: LetterGrid(
                  activeLetters: activeLetters,
                  onLetterTap: _scrollToLetter,
                ),
              ),
              Expanded(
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
            ],
          ),
        ),
        // Right column: fixed-width alphabet bar stretched to the full
        // screen height (top next to the search banner, 32 px above the
        // bottom edge so the `#` letter survives the rounded screen
        // corners). While the home app bar is collapsed, a discreet
        // restore eye sits at the very top of this column — above letter A,
        // centered on the bar's vertical axis (28 px wide, like the bar).
        SizedBox(
          width: 40.0,
          child: Column(
            children: [
              if (widget.showRestoreButton)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10.0),
                  child: SizedBox(
                    width: 28.0,
                    height: 36.0,
                    child: IconButton(
                      tooltip: 'Pokaż górny pasek',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 28.0,
                        height: 36.0,
                      ),
                      onPressed: widget.onRestoreButtonPressed,
                      icon: const Icon(
                        Icons.visibility,
                        size: 18,
                        color: Color(0x99EDEDED),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Builder(
                  // The host keeps the songbook full-bleed at the bottom
                  // (HomeScreen: SafeArea(bottom: false)), so the fixed
                  // alphabet bar must lift itself above the system bottom
                  // inset — otherwise Android's 3-button navigation bar
                  // covers the `#` and the last letters.
                  builder: (context) => Padding(
                    padding: EdgeInsets.fromLTRB(
                      4.0,
                      8.0,
                      6.0,
                      32.0 + MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    child: AlphabetBar(
                      activeLetters: activeLetters,
                      onLetterTap: _scrollToLetter,
                    ),
                  ),
                ),
              ),
            ],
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
    // Section headers follow the Polish alphabet too (`L, Ł, M`,
    // `S, Ś, T`, `Z, Ź, Ż`), not raw code-unit order.
    final letters = groups.keys.toList()..sort(comparePolishText);
    final selection = ref.watch(songbookSelectionProvider);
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
            selectionMode: selection.active,
            selected: selection.selectedIds.contains(song.id),
            // In the selection mode a tap toggles the song instead of
            // opening the viewer.
            onTap: selection.active
                ? () => ref
                      .read(songbookSelectionProvider.notifier)
                      .toggle(song.id)
                : null,
            onLongPress: () => _handleSongLongPress(song),
          ),
      ],
    ];
  }

  /// Long press on a song tile: while the stage edit lock is on, only an
  /// informational dialog is shown; otherwise the delete/select menu opens.
  void _handleSongLongPress(SongModel song) {
    if (ref.read(stageEditLockProvider).value ?? false) {
      _showStageEditLockedDialog();
      return;
    }
    _showSongActionsSheet(song);
  }

  /// Informational dialog shown when the stage edit lock blocks the
  /// long-press menu. A compact card floats CENTERED over the dimmed
  /// songbook (no full-screen takeover): the card itself, the hint text and
  /// the barrier all close it, so tapping anywhere dismisses it at once.
  void _showStageEditLockedDialog() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      builder: (dialogContext) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360.0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(dialogContext).pop(),
              child: Container(
                padding: const EdgeInsets.all(24.0),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(24.0),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Text(
                      'Edycja zablokowana',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20.0,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 12.0),
                    Text(
                      'Blokada edycji scenicznej jest włączona w Ustawieniach. '
                      'Wyłącz ją, aby zarządzać utworami w Śpiewniku.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16.0, color: Colors.white),
                    ),
                    SizedBox(height: 16.0),
                    Text(
                      'Dotknij, aby zamknąć',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.0,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Long-press context menu: delete a single song or start the
  /// multi-select mode with this song pre-selected.
  Future<void> _showSongActionsSheet(SongModel song) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Usuń'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _confirmDeleteSong(song);
              },
            ),
            ListTile(
              leading: const Icon(Icons.checklist),
              title: const Text('Zaznacz'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                ref
                    .read(songbookSelectionProvider.notifier)
                    .startWith(song.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Confirmation dialog for deleting a single song; on confirm the song is
  /// removed from the database (cascading to its related rows and the
  /// recently-opened list) and every songbook view refreshes.
  Future<void> _confirmDeleteSong(SongModel song) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Usuń utwór'),
        content: Text('Czy na pewno chcesz usunąć utwór „${song.title}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(songRepositoryProvider).deleteSongsByIds([song.id]);
    invalidateSongbookProviders(ref);
    // The song is gone locally: tell the band as a live deletion (no full
    // sync round) when a session is active — a no-op offline or before the
    // initial sync completed.
    unawaitedGuarded(
      ref
          .read(liveSongPublisherProvider.notifier)
          .broadcastLiveSongDelete([song.id]),
    );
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
