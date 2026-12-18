import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/drummer_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/guitarist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/instrumentalist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/sound_engineer_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/violinist_view.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/vocalist_slides_view.dart';

/// Song viewer routed by the active musician profile role (legacy names
/// such as "Wokalista" are accepted by the same predicates):
/// - Wokal: single-slide presentation with six touch zones;
/// - Perkusja (drummer): Metronome / Lyrics / Notes cards;
/// - Skrzypce (violinist): Lyrics / Title / Notes cards — the title card
///   shows one word per line, scaled to the longest word, plus the key;
/// - Realizator (sound engineer): two swipeable cards — continuous lyrics
///   and the editable engineer notes for the song + profile (the landing
///   page), with a bottom tab bar;
/// - Gitara: the GuitaristView — Chords / Lyrics / Notes cards with the
///   key and capo from the profile's default chord set, plus the optional
///   semitone transposition control (-12..+12);
/// - Any other role or instrument (Instrument — legacy "Instrumentalista";
///   free-form names like Pianino, Klawisz, …): always the
///   InstrumentalistView with Chords / Lyrics / Notes cards — no capo, the
///   original key and the informational transposition control (-12..+12) —
///   never a raw-text fallback.
///
/// The Vocalist role gets a fully minimal screen: no app bar at all — only a
/// discreet semi-transparent font-size icon centered at the top of the
/// slide view (navigation happens through the bottom touch zone).
///
/// The app bars of the other roles expose a font-size button (icon only)
/// that opens a menu with the five modes and applies them instantly to
/// every layout; the choice is persisted and shared with the settings
/// screen.
class SongViewerScreen extends ConsumerStatefulWidget {
  final String songId;

  const SongViewerScreen({super.key, required this.songId});

  @override
  ConsumerState<SongViewerScreen> createState() => _SongViewerScreenState();
}

class _SongViewerScreenState extends ConsumerState<SongViewerScreen> {
  String? _lastPublishedLiveSongId;

  @override
  void initState() {
    super.initState();
    // Publishing modifies the master provider, which Riverpod rejects
    // ("Tried to modify a provider while the widget tree was building") when
    // triggered synchronously from initState; defer it to a post-frame
    // callback so the first build completes first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _publishLiveSongIfNeeded();
    });
  }

  /// Master side of live control: opening a song on the device hosting the
  /// master server announces it to every connected client (and publishes
  /// this device's own note for the song). Client side: opening a song
  /// locally while connected publishes this device's own note for it into
  /// the team-notes aggregation, so members on the same song see it.
  void _publishLiveSongIfNeeded() {
    if (ref.read(masterServerProvider).value?.isRunning ?? false) {
      if (_lastPublishedLiveSongId == widget.songId) return;
      _lastPublishedLiveSongId = widget.songId;
      ref.read(masterServerProvider.notifier).publishLiveSong(widget.songId);
      return;
    }
    if (ref.read(clientConnectionProvider).value?.isConnected ?? false) {
      unawaitedGuarded(
        ref.read(noteUpdatePublisherProvider.notifier).publishOwnNote(
          widget.songId,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final songAsync = ref.watch(songByIdProvider(widget.songId));
    final chordSetsAsync = ref.watch(chordSetsBySongIdProvider(widget.songId));
    final profileAsync = ref.watch(activeMusicianProfileProvider);

    // Client-side live following (master opens a song while this client is
    // in the viewer) is handled by the global listener in main.dart, which
    // routes to '/song-viewer/<id>' regardless of the open screen.

    return profileAsync.when(
      data: (profile) {
        final isVocalist = MusicianRole.isVocalist(profile?.role);
        final stageBody = songAsync.when(
          data: (song) {
            if (song == null) {
              return const Center(
                child: Text(
                  'Piosenka nie znaleziona',
                  style: TextStyle(color: Color(0xFFEDEDED)),
                ),
              );
            }

            if (isVocalist) {
              return VocalistSlidesView(
                slides: _splitSlides(song.lyrics),
                songId: song.id,
              );
            }
            if (MusicianRole.isDrummer(profile?.role)) {
              return DrummerView(song: song, activeProfile: profile);
            }
            if (MusicianRole.isViolinist(profile?.role)) {
              return chordSetsAsync.when(
                data: (chordSets) => ViolinistView(
                  song: song,
                  chordSets: chordSets,
                  activeProfile: profile,
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Text(
                    'Błąd: $error',
                    style: const TextStyle(color: Color(0xFFEDEDED)),
                  ),
                ),
              );
            }
            if (MusicianRole.isSoundEngineer(profile?.role)) {
              return SoundEngineerView(song: song, activeProfile: profile);
            }
            if (MusicianRole.isGuitarist(profile?.role)) {
              return chordSetsAsync.when(
                data: (chordSets) => GuitaristView(
                  song: song,
                  chordSets: chordSets,
                  activeProfile: profile,
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Text(
                    'Błąd: $error',
                    style: const TextStyle(color: Color(0xFFEDEDED)),
                  ),
                ),
              );
            }
            // Every other role/instrument (Instrument — legacy
            // "Instrumentalista"; free-form names like Pianino, Klawisz, …)
            // lands in the full instrumentalist layout — no raw-text
            // fallback view.
            return chordSetsAsync.when(
              data: (chordSets) => InstrumentalistView(
                song: song,
                chordSets: chordSets,
                activeProfile: profile,
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Text(
                  'Błąd: $error',
                  style: const TextStyle(color: Color(0xFFEDEDED)),
                ),
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Text(
              'Błąd: $error',
              style: const TextStyle(color: Color(0xFFEDEDED)),
            ),
          ),
        );

        return Scaffold(
          backgroundColor: const Color(0xFF0D0D0D),
          // Vocalist: no app bar at all — maximum slide area, back to the
          // songbook only through the bottom touch zone.
          appBar: isVocalist
              ? null
              : AppBar(
                  backgroundColor: const Color(0xFF0D0D0D),
                  foregroundColor: const Color(0xFFEDEDED),
                  // Always-visible back arrow: even when the master forced
                  // this song open (no route to pop), it returns to /home
                  // instead of disappearing.
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Wróć do Śpiewnika',
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                  title: songAsync.when(
                    data: (song) => Text(song?.title ?? 'Widok piosenki'),
                    loading: () => const Text('Widok piosenki'),
                    error: (_, _) => const Text('Widok piosenki'),
                  ),
                  elevation: 0,
                  actions: [_buildFontSizeAction()],
                ),
          // Non-vocalist roles: the whole card layout (chords, the
          // Tonacja/Capo/Transpozycja headers, and the bottom PageTabBar)
          // stays inside the safe area. In landscape the left/right insets
          // are the Dynamic Island / notch, so nothing may slide under
          // them. The top inset is already consumed by the AppBar. The
          // vocalist stays full-bleed: its touch zones cover the whole
          // screen and the slide content carries its own SafeArea.
          body: isVocalist
              ? stageBody
              : SafeArea(child: stageBody),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: Color(0xFF0D0D0D),
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        backgroundColor: const Color(0xFF0D0D0D),
        body: Center(
          child: Text(
            'Błąd: $error',
            style: const TextStyle(color: Color(0xFFEDEDED)),
          ),
        ),
      ),
    );
  }

  /// App-bar font-size action: a bare `Icons.format_size` icon (no mode
  /// label) opening a menu with the five modes. Selecting one persists it
  /// (SharedPreferences) and every layout — VocalistSlidesView,
  /// InstrumentalistView (Chords and Continuous lyrics), DrummerView,
  /// ViolinistView and SoundEngineerView (both cards) — re-renders
  /// instantly through the shared Riverpod provider.
  Widget _buildFontSizeAction() {
    final modeAsync = ref.watch(songFontSizeModeProvider);

    return PopupMenuButton<SongFontSizeMode>(
      tooltip: 'Rozmiar czcionki',
      onSelected: (mode) =>
          ref.read(songFontSizeModeProvider.notifier).setMode(mode),
      itemBuilder: (context) => [
        for (final mode in SongFontSizeMode.values)
          PopupMenuItem<SongFontSizeMode>(
            value: mode,
            child: Row(
              children: [
                Icon(
                  mode == modeAsync.value
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: mode == modeAsync.value
                      ? const Color(0xFFFFB74D)
                      : const Color(0xFFB0B0B0),
                ),
                const SizedBox(width: 8),
                Text(
                  mode.name == SongFontSizeMode.auto.name ? 'AUTO' : mode.label,
                ),
              ],
            ),
          ),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Icon(Icons.format_size),
      ),
    );
  }
}

/// Splits raw lyrics into slides on the `---` separator, dropping empty
/// slides. Returns an empty list when there is no usable lyrics content.
List<String> _splitSlides(String lyrics) {
  return lyrics
      .split('---')
      .map((slide) => slide.trim())
      .where((slide) => slide.isNotEmpty)
      .toList();
}
