import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/song_editor/data/repositories/song_editor_repository.dart';
import 'package:app_projekt/features/song_editor/domain/use_cases/save_song_use_case.dart';

/// One form state of the song editor. The chords field keeps every whitespace
/// character exactly as typed (never trimmed).
class SongEditorState {
  final String? songId;

  /// Id of the song being edited, when it already existed; `null` for a song
  /// created from scratch.
  final String? existingSongId;
  final String title;
  final String lyrics;
  final String bpmText;
  final String timeSignature;
  final List<String> altTitles;
  final List<String> tags;
  final List<ChordSetDraft> chordSets;

  /// True once the user changed anything; drives the unsaved-changes guard.
  final bool hasUnsavedChanges;

  /// True from the first save until the screen is popped.
  final bool isSaving;

  const SongEditorState({
    this.songId,
    this.existingSongId,
    this.title = '',
    this.lyrics = '',
    this.bpmText = '',
    this.timeSignature = '4/4',
    this.altTitles = const [],
    this.tags = const [],
    this.chordSets = const [],
    this.hasUnsavedChanges = false,
    this.isSaving = false,
  });

  SongEditorState copyWith({
    String? songId,
    String? existingSongId,
    String? title,
    String? lyrics,
    String? bpmText,
    String? timeSignature,
    List<String>? altTitles,
    List<String>? tags,
    List<ChordSetDraft>? chordSets,
    bool? hasUnsavedChanges,
    bool? isSaving,
  }) {
    return SongEditorState(
      songId: songId ?? this.songId,
      existingSongId: existingSongId ?? this.existingSongId,
      title: title ?? this.title,
      lyrics: lyrics ?? this.lyrics,
      bpmText: bpmText ?? this.bpmText,
      timeSignature: timeSignature ?? this.timeSignature,
      altTitles: altTitles ?? this.altTitles,
      tags: tags ?? this.tags,
      chordSets: chordSets ?? this.chordSets,
      hasUnsavedChanges: hasUnsavedChanges ?? this.hasUnsavedChanges,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Loads an existing song (or an empty draft for `/song/new`) and keeps the
/// editor form state.
class SongEditorNotifier extends AsyncNotifier<SongEditorState> {
  SongEditorNotifier(this.songId);

  /// Id of the song being edited, or `null` when creating a new song.
  final String? songId;

  @override
  Future<SongEditorState> build() async {
    final id = songId;
    if (id == null) return const SongEditorState();

    final data = await ref.watch(songEditorRepositoryProvider).getSongEditData(id);
    if (data == null) {
      throw StateError('Nie znaleziono utworu o identyfikatorze $id.');
    }

    return SongEditorState(
      songId: data.song.id,
      existingSongId: data.song.id,
      title: data.song.title,
      lyrics: data.song.lyrics,
      bpmText: data.song.bpm?.toString() ?? '',
      timeSignature: data.song.timeSignature,
      altTitles: data.altTitles,
      tags: data.tags,
      chordSets: data.chordSets.map(ChordSetDraft.fromModel).toList(),
    );
  }

  SongEditorState? get _current =>
      state.hasValue ? state.requireValue : null;

  void setTitle(String value) {
    state = AsyncData(
      _current!.copyWith(title: value, hasUnsavedChanges: true),
    );
  }

  void setLyrics(String value) {
    state = AsyncData(
      _current!.copyWith(lyrics: value, hasUnsavedChanges: true),
    );
  }

  void setBpmText(String value) {
    state = AsyncData(
      _current!.copyWith(bpmText: value, hasUnsavedChanges: true),
    );
  }

  void setTimeSignature(String value) {
    state = AsyncData(
      _current!.copyWith(timeSignature: value, hasUnsavedChanges: true),
    );
  }

  void addAltTitle(String value) {
    final current = _current!;
    state = AsyncData(
      current.copyWith(
        altTitles: [...current.altTitles, value],
        hasUnsavedChanges: true,
      ),
    );
  }

  void removeAltTitleAt(int index) {
    final current = _current!;
    state = AsyncData(
      current.copyWith(
        altTitles: List.of(current.altTitles)..removeAt(index),
        hasUnsavedChanges: true,
      ),
    );
  }

  void addTag(String value) {
    final current = _current!;
    state = AsyncData(
      current.copyWith(tags: [...current.tags, value], hasUnsavedChanges: true),
    );
  }

  void removeTagAt(int index) {
    final current = _current!;
    state = AsyncData(
      current.copyWith(
        tags: List.of(current.tags)..removeAt(index),
        hasUnsavedChanges: true,
      ),
    );
  }

  void addChordSet() {
    final current = _current!;
    // The first chord set of a song is always the default one.
    final draft = ChordSetDraft(isDefault: current.chordSets.isEmpty);
    state = AsyncData(
      current.copyWith(
        chordSets: [...current.chordSets, draft],
        hasUnsavedChanges: true,
      ),
    );
  }

  void removeChordSetAt(int index) {
    final current = _current!;
    final chordSets = List.of(current.chordSets)..removeAt(index);
    if (chordSets.isNotEmpty && chordSets.every((c) => !c.isDefault)) {
      chordSets.first.isDefault = true;
    }
    state = AsyncData(
      current.copyWith(chordSets: chordSets, hasUnsavedChanges: true),
    );
  }

  void updateChordSet(int index, ChordSetDraft draft) {
    final current = _current!;
    final chordSets = current.chordSets.toList();
    chordSets[index] = draft;
    state = AsyncData(
      current.copyWith(chordSets: chordSets, hasUnsavedChanges: true),
    );
  }

  void setChordSetDefault(int index) {
    final current = _current!;
    final chordSets = current.chordSets
        .asMap()
        .entries
        .map(
          (e) => ChordSetDraft(
            key: e.value.key,
            capo: e.value.capo,
            chords: e.value.chords,
            isDefault: e.key == index,
            defaultProfileIds: e.value.defaultProfileIds,
          ),
        )
        .toList();
    state = AsyncData(
      current.copyWith(chordSets: chordSets, hasUnsavedChanges: true),
    );
  }

  /// Toggles a musician profile in the chord set's `defaultProfileIds`.
  void toggleChordSetProfile(int index, String profileId) {
    final current = _current!;
    final chordSets = current.chordSets.toList();
    final draft = chordSets[index];
    final profileIds = List.of(draft.defaultProfileIds);
    if (!profileIds.remove(profileId)) {
      profileIds.add(profileId);
    }
    chordSets[index] = ChordSetDraft(
      key: draft.key,
      capo: draft.capo,
      chords: draft.chords,
      isDefault: draft.isDefault,
      defaultProfileIds: profileIds,
    );
    state = AsyncData(
      current.copyWith(chordSets: chordSets, hasUnsavedChanges: true),
    );
  }

  /// Validates and saves; returns the validation error message, or `null` on
  /// success (or when the save failed with an unexpected error, already
  /// recorded in the state).
  Future<String?> save() async {
    final current = _current;
    if (current == null || current.isSaving) return null;

    final bpmText = current.bpmText.trim();
    final bpm = bpmText.isEmpty ? null : int.tryParse(bpmText);

    final error = ref
        .read(saveSongUseCaseProvider)
        .validate(
          title: current.title,
          altTitles: current.altTitles,
          tags: current.tags,
          chordSets: current.chordSets,
          bpmText: bpmText,
          timeSignature: current.timeSignature,
        );
    if (error != null) return error;

    state = AsyncData(current.copyWith(isSaving: true));
    try {
      final id = await ref
          .read(saveSongUseCaseProvider)
          .save(
            songId: current.songId,
            title: current.title,
            lyrics: current.lyrics,
            bpm: bpm,
            timeSignature: current.timeSignature.trim(),
            altTitles: current.altTitles,
            tags: current.tags,
            chordSets: current.chordSets,
          );
      // The provider is auto-disposed when the editor screen closes; if the
      // user left while the write was in flight there is no state to update.
      if (!ref.mounted) return null;
      state = AsyncData(
        current.copyWith(
          songId: id,
          existingSongId: current.existingSongId ?? id,
          hasUnsavedChanges: false,
          isSaving: false,
        ),
      );
      return null;
    } catch (error, stack) {
      if (!ref.mounted) return null;
      state = AsyncError(error, stack);
      return 'Nie udało się zapisać utworu: $error';
    }
  }
}

/// Auto-disposed on purpose: the editor state must not survive the screen.
/// Without this, `songEditorProvider(null)` kept the last saved song's data
/// (and its id) after leaving `/song/new`, so reopening the "new song" form
/// showed it pre-filled and saving again overwrote that song instead of
/// creating a new one. Disposing on pop guarantees a clean state for every
/// open and re-reads existing songs from the database.
final songEditorProvider = AsyncNotifierProvider.autoDispose.family<
    SongEditorNotifier, SongEditorState, String?>(SongEditorNotifier.new);
