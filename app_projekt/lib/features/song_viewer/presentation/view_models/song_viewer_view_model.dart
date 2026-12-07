import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/songs/data/models/song_model.dart';

// View model for song viewer
class SongViewerViewModel extends Notifier<SongViewerState> {
  @override
  SongViewerState build() {
    return SongViewerState();
  }

  void updateSong(SongModel song) {
    state = state.copyWith(song: song);
  }
}

// State for song viewer
class SongViewerState {
  final SongModel? song;

  SongViewerState({this.song});

  SongViewerState copyWith({SongModel? song}) {
    return SongViewerState(song: song ?? this.song);
  }
}

// Provider for song viewer view model
final songViewerProvider =
    NotifierProvider<SongViewerViewModel, SongViewerState>(
      () => SongViewerViewModel(),
    );
