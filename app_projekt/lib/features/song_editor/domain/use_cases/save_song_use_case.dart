import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/songs/data/models/song_model.dart';
import 'package:app_projekt/features/song_editor/data/repositories/song_editor_repository.dart';

/// A chord arrangement being edited in the song editor.
class ChordSetDraft {
  String key;
  int capo;
  String chords;
  bool isDefault;

  /// Musician profile ids for which this chord set opens as the default.
  List<String> defaultProfileIds;

  /// Musician profile ids on whose screens this chord set is visible at all.
  List<String> visibleProfileIds;

  ChordSetDraft({
    this.key = '',
    this.capo = 0,
    this.chords = '',
    this.isDefault = false,
    List<String>? defaultProfileIds,
    List<String>? visibleProfileIds,
  })  : defaultProfileIds = defaultProfileIds ?? [],
        visibleProfileIds = visibleProfileIds ?? [];

  factory ChordSetDraft.fromModel(ChordSetModel model) => ChordSetDraft(
    key: model.key,
    capo: model.capo,
    chords: model.chords,
    isDefault: model.isDefault,
    defaultProfileIds: [...model.defaultProfileIds],
    visibleProfileIds: [...model.visibleProfileIds],
  );

  /// A copy of this draft with the given fields replaced.
  ChordSetDraft copyWith({
    String? key,
    int? capo,
    String? chords,
    bool? isDefault,
    List<String>? defaultProfileIds,
    List<String>? visibleProfileIds,
  }) => ChordSetDraft(
    key: key ?? this.key,
    capo: capo ?? this.capo,
    chords: chords ?? this.chords,
    isDefault: isDefault ?? this.isDefault,
    defaultProfileIds: defaultProfileIds ?? [...this.defaultProfileIds],
    visibleProfileIds: visibleProfileIds ?? [...this.visibleProfileIds],
  );
}

/// A new song created from scratch in the editor.
class NewSongDraft {
  String title = '';
  String lyrics = '';
  String? bpm;
  String timeSignature = '4/4';
  List<String> altTitles = [];
  List<String> tags = [];
  List<ChordSetDraft> chordSets = [];
}

/// Business rules applied before a song is written to the database.
class SaveSongUseCase {
  const SaveSongUseCase(this._repository);

  final SongEditorRepository _repository;

  /// Returns the validation error message for the given form state, or `null`
  /// when the song can be saved.
  String? validate({
    required String title,
    required List<String> altTitles,
    required List<String> tags,
    required List<ChordSetDraft> chordSets,
    String? bpmText,
    String? timeSignature,
  }) {
    if (title.trim().isEmpty) {
      return 'Tytuł główny jest wymagany.';
    }

    for (final altTitle in altTitles) {
      if (altTitle.trim().isEmpty) {
        return 'Usuń puste tytuły alternatywne lub uzupełnij je.';
      }
    }

    final seenAltTitles = <String>{};
    for (final altTitle in altTitles) {
      if (!seenAltTitles.add(altTitle.trim())) {
        return 'Tytuł alternatywny „${altTitle.trim()}” powtarza się.';
      }
    }
    if (seenAltTitles.contains(title.trim())) {
      return 'Tytuł alternatywny nie może być taki sam jak tytuł główny.';
    }

    final seenTags = <String>{};
    for (final tag in tags) {
      if (!seenTags.add(tag.trim())) {
        return 'Tag „${tag.trim()}” powtarza się.';
      }
    }

    for (final chordSet in chordSets) {
      if (chordSet.key.trim().isEmpty) {
        return 'Każdy zestaw akordów musi mieć tonację.';
      }
    }

    // A song with several chord sets needs an explicit entry point: at least
    // one set marked as default or assigned to a musician profile.
    if (chordSets.length > 1 &&
        !chordSets.any((c) => c.isDefault || c.defaultProfileIds.isNotEmpty)) {
      return 'Wskaż domyślny zestaw akordów lub przypisz zestaw do profilu muzyka.';
    }

    if (bpmText != null && bpmText.trim().isNotEmpty) {
      final bpm = int.tryParse(bpmText.trim());
      if (bpm == null || bpm <= 0 || bpm > 400) {
        return 'Tempo musi być liczbą całkowitą od 1 do 400.';
      }
    }

    if (timeSignature != null &&
        timeSignature.trim().isNotEmpty &&
        !RegExp(r'^\d+\s*/\s*\d+$').hasMatch(timeSignature.trim())) {
      return 'Metrum musi mieć postać 4/4, 3/4 lub 6/8.';
    }

    return null;
  }

  /// Persists the song and returns its id. Throws an [ArgumentError] when the
  /// form does not pass validation.
  Future<String> save({
    String? songId,
    required String title,
    required String lyrics,
    int? bpm,
    String? timeSignature,
    required List<String> altTitles,
    required List<String> tags,
    required List<ChordSetDraft> chordSets,
  }) async {
    final error = validate(
      title: title,
      altTitles: altTitles,
      tags: tags,
      chordSets: chordSets,
      timeSignature: timeSignature,
    );
    if (error != null) throw ArgumentError(error);

    final models = _normalizeChordSets(chordSets)
        .map(
          (draft) => ChordSetModel(
            songId: songId ?? '',
            key: draft.key.trim(),
            capo: draft.capo,
            chords: draft.chords,
            isDefault: draft.isDefault,
            defaultProfileIds: draft.defaultProfileIds,
            visibleProfileIds: draft.visibleProfileIds,
          ),
        )
        .toList();

    return _repository.saveSong(
      songId: songId,
      title: title.trim(),
      lyrics: lyrics,
      bpm: bpm,
      timeSignature: timeSignature,
      altTitles: altTitles.map((t) => t.trim()).toList(),
      tags: tags.map((t) => t.trim()).toList(),
      chordSets: models,
    );
  }

  /// Makes sure a song with a single chord set is always marked as the
  /// default, and that with several sets exactly one set is the default (the
  /// first one when none was).
  List<ChordSetDraft> _normalizeChordSets(List<ChordSetDraft> chordSets) {
    if (chordSets.isEmpty) return const [];

    if (chordSets.length == 1) {
      final only = chordSets.first;
      if (!only.isDefault) {
        only.isDefault = true;
      }
      return chordSets;
    }

    if (chordSets.any((c) => c.isDefault)) return chordSets;

    final copy = chordSets.map((c) => c.copyWith(isDefault: false)).toList();
    copy.first.isDefault = true;
    return copy;
  }
}

final saveSongUseCaseProvider = Provider<SaveSongUseCase>(
  (ref) => SaveSongUseCase(ref.watch(songEditorRepositoryProvider)),
);
