import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

/// One request to jump the open song viewer to a specific slide of a song.
class LiveSlideRequest {
  const LiveSlideRequest({required this.songId, required this.slideIndex});

  final String songId;
  final int slideIndex;
}

/// Applies slide indices pushed by the master to the open song viewer
/// (vocalist slides view). `null` means no pending request.
class LiveSlideTargetNotifier extends Notifier<LiveSlideRequest?> {
  @override
  LiveSlideRequest? build() => null;

  /// Clamps [slideIndex] to the number of slides of [songId] and stores the
  /// request, so out-of-range indices from the master can never crash the
  /// slides view.
  Future<void> apply({
    required String songId,
    required int slideIndex,
  }) async {
    final song = await ref.read(songByIdProvider(songId).future);
    if (song == null) return;
    final slideCount = _countSlides(song.lyrics);
    final clamped = slideCount == 0
        ? 0
        : slideIndex.clamp(0, slideCount - 1);
    state = LiveSlideRequest(songId: songId, slideIndex: clamped);
  }

  void clear() => state = null;
}

final liveSlideTargetProvider =
    NotifierProvider<LiveSlideTargetNotifier, LiveSlideRequest?>(
      LiveSlideTargetNotifier.new,
    );

/// Splits raw lyrics into slides on the `---` separator, dropping empty
/// slides. Shared with the song viewer.
int _countSlides(String lyrics) => lyrics
    .split('---')
    .where((slide) => slide.trim().isNotEmpty)
    .length;