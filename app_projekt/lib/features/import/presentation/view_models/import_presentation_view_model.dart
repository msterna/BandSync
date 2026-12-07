import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/import/data/presentation_import_service.dart';
import 'package:app_projekt/features/import/data/presentation_import_repository.dart';
import 'package:app_projekt/features/import/data/song_duplicate_detector.dart';
import 'package:app_projekt/features/import/domain/entities/imported_song_candidate.dart';
import 'package:app_projekt/core/database/database_provider.dart';

// Data-layer providers.

final presentationImportServiceProvider = Provider<PresentationImportService>(
  (ref) => const PresentationImportService(),
);

final presentationImportRepositoryProvider =
    Provider<PresentationImportRepository>((ref) {
  return PresentationImportRepository(ref.watch(appDatabaseProvider));
});

// Duplicate state: candidate index -> duplicate match found against the
// stored songs during the last analysis. Cleared on reset.
final importDuplicatesProvider = NotifierProvider<ImportDuplicatesNotifier,
    Map<int, DuplicateMatch>>(ImportDuplicatesNotifier.new);

class ImportDuplicatesNotifier extends Notifier<Map<int, DuplicateMatch>> {
  @override
  Map<int, DuplicateMatch> build() => const {};

  void replace(Map<int, DuplicateMatch> duplicates) => state = duplicates;

  void clear() => state = const {};
}

// Analysis state: the result of the last "Analizuj prezentację" run.

final importAnalysisProvider =
    AsyncNotifierProvider<ImportAnalysisNotifier, PresentationAnalysis>(
  ImportAnalysisNotifier.new,
);

class ImportAnalysisNotifier extends AsyncNotifier<PresentationAnalysis> {
  @override
  Future<PresentationAnalysis> build() async {
    return const PresentationAnalysis(slideCount: 0, candidates: []);
  }

  /// Parses the presentation and refreshes the selection afterwards.
  Future<void> analyze({
    required Uint8List bytes,
    required int tocStart,
    required int tocEnd,
  }) async {
    final service = ref.read(presentationImportServiceProvider);
    final analysis = await AsyncValue.guard(() {
      return service.analyze(
        bytes: bytes,
        tocStart: tocStart,
        tocEnd: tocEnd,
      );
    });
    state = analysis;

    final result = analysis.value;
    if (result != null) {
      final duplicates = await _detectDuplicates(result.candidates);
      ref.read(importDuplicatesProvider.notifier).replace(duplicates);
      ref.read(importSelectionProvider.notifier).initialize(
            result.candidates,
            duplicates: duplicates,
          );
    }
  }

  /// Compares every candidate against the songs already stored in the
  /// database; returns candidate index -> duplicate match (absent for new
  /// songs). Detected duplicates default to unchecked in the selection.
  Future<Map<int, DuplicateMatch>> _detectDuplicates(
    List<ImportedSongCandidate> candidates,
  ) async {
    final snapshots =
        await loadStoredSongSnapshots(ref.read(appDatabaseProvider));
    if (snapshots.isEmpty) return const {};

    final detector = SongDuplicateDetector(snapshots);
    final matches = <int, DuplicateMatch>{};
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      final match = detector.findDuplicate(
        titles: candidate.titles,
        lyrics: candidate.lyrics,
      );
      if (match != null) {
        matches[i] = match;
      }
    }
    return matches;
  }

  /// Resets the analysis result back to the initial (empty) state.
  Future<void> reset() async {
    state = const AsyncData(PresentationAnalysis(slideCount: 0, candidates: []));
    ref.read(importSelectionProvider.notifier).reset();
    ref.read(importDuplicatesProvider.notifier).clear();
  }
}

// Selection state: which candidates are enabled and which title of each
// multi-title group is the main one.

final importSelectionProvider =
    NotifierProvider<ImportSelectionNotifier, ImportSelectionState>(
  ImportSelectionNotifier.new,
);

class ImportSelectionNotifier extends Notifier<ImportSelectionState> {
  @override
  ImportSelectionState build() => const ImportSelectionState();

  /// Clears the selection, returning the state to its initial value.
  void reset() {
    state = const ImportSelectionState();
  }

  /// Resets the selection after a new analysis. Candidates that are not
  /// duplicates of stored songs start enabled; detected duplicates start
  /// unchecked so they are never imported by accident. The first title of
  /// each group is marked as the main one.
  void initialize(
    List<ImportedSongCandidate> candidates, {
    Map<int, DuplicateMatch> duplicates = const {},
  }) {
    state = ImportSelectionState(
      enabled: {
        for (var i = 0; i < candidates.length; i++)
          i: !duplicates.containsKey(i),
      },
      primaryTitleIndex: const {},
    );
  }

  void toggleEnabled(int index, bool value) {
    state = state.copyWith(enabled: {...state.enabled, index: value});
  }

  void setPrimaryTitle(int candidateIndex, int titleIndex) {
    state = state.copyWith(
      primaryTitleIndex: {...state.primaryTitleIndex, candidateIndex: titleIndex},
    );
  }
}

class ImportSelectionState {
  /// Candidate index -> whether the entry will be imported.
  final Map<int, bool> enabled;

  /// Candidate index -> index of the chosen main title. When missing, the
  /// first title of the group is used.
  final Map<int, int> primaryTitleIndex;

  const ImportSelectionState({
    this.enabled = const {},
    this.primaryTitleIndex = const {},
  });

  bool isEnabled(int index) => enabled[index] ?? false;

  /// Resolves the main title of a candidate group; falls back to the first
  /// title when the user did not pick one explicitly.
  String primaryTitleFor(int candidateIndex, ImportedSongCandidate candidate) {
    final index = primaryTitleIndex[candidateIndex] ?? 0;
    return candidate.titles[index.clamp(0, candidate.titles.length - 1)];
  }

  ImportSelectionState copyWith({
    Map<int, bool>? enabled,
    Map<int, int>? primaryTitleIndex,
  }) {
    return ImportSelectionState(
      enabled: enabled ?? this.enabled,
      primaryTitleIndex: primaryTitleIndex ?? this.primaryTitleIndex,
    );
  }
}