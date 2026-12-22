import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// State of the songbook multi-select mode.
///
/// [active] turns the selection UI on (checkboxes on the song tiles and the
/// selection app bar in `HomeScreen`). [visibleSongIds] mirrors the song ids
/// currently rendered in the songbook list (search-filtered), so the
/// "Zaznacz/odznacz wszystko" action in the app bar only ever touches the
/// songs the user can actually see.
@immutable
class SongbookSelectionState {
  final bool active;
  final Set<String> selectedIds;
  final List<String> visibleSongIds;

  const SongbookSelectionState({
    required this.active,
    this.selectedIds = const <String>{},
    this.visibleSongIds = const <String>[],
  });

  /// True when every visible song is selected (and at least one is visible).
  bool get allVisibleSelected =>
      visibleSongIds.isNotEmpty &&
      visibleSongIds.every(selectedIds.contains);

  SongbookSelectionState copyWith({
    bool? active,
    Set<String>? selectedIds,
    List<String>? visibleSongIds,
  }) {
    return SongbookSelectionState(
      active: active ?? this.active,
      selectedIds: selectedIds ?? this.selectedIds,
      visibleSongIds: visibleSongIds ?? this.visibleSongIds,
    );
  }
}

/// Owns the songbook multi-select mode: entering it (with the first selected
/// song), toggling individual songs, "select/deselect all visible" and
/// leaving the mode without deleting anything.
class SongbookSelectionNotifier extends Notifier<SongbookSelectionState> {
  @override
  SongbookSelectionState build() =>
      const SongbookSelectionState(active: false);

  /// Enters the selection mode and immediately selects [songId].
  void startWith(String songId) {
    state = SongbookSelectionState(
      active: true,
      selectedIds: <String>{songId},
      visibleSongIds: state.visibleSongIds,
    );
  }

  /// Toggles the selection of [songId]; ignored outside the selection mode.
  void toggle(String songId) {
    if (!state.active) return;
    final selected = <String>{...state.selectedIds};
    if (!selected.remove(songId)) selected.add(songId);
    state = state.copyWith(selectedIds: selected);
  }

  /// Mirrors the ids currently rendered in the songbook list. Called by
  /// `SongbookScreen` on every rebuild; a no-op when nothing changed, so it
  /// never triggers a spurious rebuild of the app bar.
  void syncVisibleSongIds(List<String> ids) {
    if (listEquals(state.visibleSongIds, ids)) return;
    state = state.copyWith(visibleSongIds: ids);
  }

  /// Selects/deselects every visible song: when all of them are already
  /// selected the action clears the selection, otherwise it selects all.
  void toggleAllVisible() {
    if (!state.active) return;
    final selected = <String>{...state.selectedIds};
    if (state.allVisibleSelected) {
      selected.removeAll(state.visibleSongIds);
    } else {
      selected.addAll(state.visibleSongIds);
    }
    state = state.copyWith(selectedIds: selected);
  }

  /// Leaves the selection mode and clears the selection (back gesture /
  /// "Anuluj"); the visible-id mirror is kept for the next session.
  void exit() {
    state = SongbookSelectionState(
      active: false,
      visibleSongIds: state.visibleSongIds,
    );
  }
}

final songbookSelectionProvider =
    NotifierProvider<SongbookSelectionNotifier, SongbookSelectionState>(
      SongbookSelectionNotifier.new,
    );