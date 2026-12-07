import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/import/data/presentation_import_repository.dart';
import 'package:app_projekt/features/import/data/song_duplicate_detector.dart';
import 'package:app_projekt/features/import/domain/entities/imported_song_candidate.dart';
import 'package:app_projekt/features/import/presentation/view_models/import_presentation_view_model.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';

/// Import wizard for PowerPoint presentations (`.pptx` / `.ppsx` / `.ppm` /
/// `.ppsm`): pick a file, define the table-of-contents slide range, review
/// the detected songs (choosing the main title of multi-title groups and
/// unchecking unwanted entries) and save them to the database.
class ImportPresentationScreen extends ConsumerStatefulWidget {
  const ImportPresentationScreen({super.key});

  @override
  ConsumerState<ImportPresentationScreen> createState() =>
      _ImportPresentationScreenState();
}

class _ImportPresentationScreenState
    extends ConsumerState<ImportPresentationScreen> {
  static const List<String> _allowedExtensions = [
    'pptx',
    'ppsx',
    'ppm',
    'ppsm',
  ];

  final TextEditingController _tocStartController =
      TextEditingController(text: '3');
  final TextEditingController _tocEndController =
      TextEditingController(text: '45');

  Uint8List? _presentationBytes;
  String? _presentationFileName;
  String? _rangeError;
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    // Always start the wizard from a clean state so a previously analyzed
    // (or imported) list is never shown when the screen is reopened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(importAnalysisProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _tocStartController.dispose();
    _tocEndController.dispose();
    super.dispose();
  }

  Future<void> _pickPresentation() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _allowedExtensions,
    );
    final file = files.isEmpty ? null : files.first;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _presentationBytes = bytes;
      _presentationFileName = file.name;
      _rangeError = null;
    });
  }

  Future<void> _analyze() async {
    final bytes = _presentationBytes;
    if (bytes == null) return;
    final tocStart = int.tryParse(_tocStartController.text.trim()) ?? 0;
    final tocEnd = int.tryParse(_tocEndController.text.trim()) ?? 0;
    if (tocStart < 1 || tocEnd < tocStart) {
      setState(() => _rangeError = 'Podaj poprawny zakres slajdów (od ≤ do, od ≥ 1).');
      return;
    }
    setState(() => _rangeError = null);
    await ref.read(importAnalysisProvider.notifier).analyze(
          bytes: bytes,
          tocStart: tocStart,
          tocEnd: tocEnd,
        );
  }

  Future<void> _importSelected(PresentationAnalysis analysis) async {
    final selection = ref.read(importSelectionProvider);
    final entries = <ImportSongEntry>[];
    for (var i = 0; i < analysis.candidates.length; i++) {
      if (!selection.isEnabled(i)) continue;
      final candidate = analysis.candidates[i];
      final mainTitle = selection.primaryTitleFor(i, candidate);
      entries.add(ImportSongEntry(
        title: mainTitle,
        altTitles: candidate.titles.where((t) => t != mainTitle).toList(),
        lyrics: candidate.lyrics,
      ));
    }
    if (entries.isEmpty) return;

    setState(() => _isImporting = true);
    try {
      final count =
          await ref.read(presentationImportRepositoryProvider).importSongs(entries);
      // Clear the wizard state so the imported list is gone when the
      // screen is opened again, and refresh the songbook providers.
      await ref.read(importAnalysisProvider.notifier).reset();
      invalidateSongbookProviders(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Zaimportowano $count utworów.')),
      );
      context.pop();
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final analysisAsync = ref.watch(importAnalysisProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import prezentacji'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            _buildFilePicker(),
            const SizedBox(height: 16.0),
            _buildRangeFields(),
            if (_rangeError != null) ...[
              const SizedBox(height: 8.0),
              Text(
                _rangeError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16.0),
            FilledButton.icon(
              onPressed: _presentationBytes == null ? null : _analyze,
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('Analizuj prezentację'),
            ),
            const SizedBox(height: 24.0),
            analysisAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, stack) => Text(
                'Błąd analizy: $error',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              data: (analysis) => _buildReview(analysis),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilePicker() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.slideshow_outlined),
        title: Text(
          _presentationFileName ?? 'Wybierz plik prezentacji PowerPoint',
        ),
        subtitle: Text(
          _presentationFileName != null
              ? 'Dozwolone formaty: ${_allowedExtensions.join(', ')}'
              : 'Dozwolone formaty: ${_allowedExtensions.join(', ')}',
        ),
        trailing: const Icon(Icons.attach_file),
        onTap: _pickPresentation,
      ),
    );
  }

  Widget _buildRangeFields() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _tocStartController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Slajdy spisu treści: od',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 12.0),
        Expanded(
          child: TextField(
            controller: _tocEndController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'do',
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }

  /// Builds the review section: summary, per-candidate checkboxes and the
  /// main-title radio list for groups with more than one title.
  Widget _buildReview(PresentationAnalysis analysis) {
    final candidates = analysis.candidates;
    if (candidates.isEmpty) {
      return const Text(
        'Nie wykryto utworów w podanym zakresie spisu treści.',
      );
    }

    final selection = ref.watch(importSelectionProvider);
    final duplicates = ref.watch(importDuplicatesProvider);
    final multiTitleGroups =
        candidates.where((c) => c.titles.length > 1).length;
    final selectedCount =
        List.generate(candidates.length, selection.isEnabled).where((e) => e).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Liczba slajdów w prezentacji: ${analysis.slideCount}\n'
          'Wykryto ${candidates.length} utworów '
          '(w tym $multiTitleGroups grup z wieloma tytułami'
          '${duplicates.isNotEmpty ? ', ${duplicates.length} duplikatów w bazie' : ''}).',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 12.0),
        for (var i = 0; i < candidates.length; i++)
          _buildCandidateCard(i, candidates[i], selection, duplicates[i]),
        const SizedBox(height: 8.0),
        FilledButton.icon(
          onPressed: _isImporting || selectedCount == 0
              ? null
              : () => _importSelected(analysis),
          icon: _isImporting
              ? const SizedBox(
                  width: 18.0,
                  height: 18.0,
                  child: CircularProgressIndicator(strokeWidth: 2.0),
                )
              : const Icon(Icons.file_download_outlined),
          label: Text('Importuj wybrane ($selectedCount)'),
        ),
      ],
    );
  }

  Widget _buildCandidateCard(
    int index,
    ImportedSongCandidate candidate,
    ImportSelectionState selection,
    DuplicateMatch? duplicate,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              value: selection.isEnabled(index),
              onChanged: (value) => ref
                  .read(importSelectionProvider.notifier)
                  .toggleEnabled(index, value ?? false),
              title: Text(
                'Slajd ${candidate.targetSlideIndex}: ${candidate.titles.join(' / ')}',
              ),
              subtitle: Text(
                '${candidate.lyrics.split('\n---\n').length} slajdów tekstu',
              ),
            ),
            if (duplicate != null)
              Padding(
                padding: const EdgeInsets.only(
                  left: 16.0,
                  right: 16.0,
                  bottom: 8.0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .errorContainer
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10.0,
                      vertical: 6.0,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.content_copy,
                          size: 16.0,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 6.0),
                        Expanded(
                          child: Text(
                            duplicate.badge,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (candidate.titles.length > 1) ...[
              const Padding(
                padding: EdgeInsets.only(left: 16.0),
                child: Text(
                  'Tytuł główny:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              RadioGroup<int>(
                groupValue: selection.primaryTitleIndex[index] ?? 0,
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(importSelectionProvider.notifier)
                        .setPrimaryTitle(index, value);
                  }
                },
                child: Column(
                  children: [
                    for (final entry in candidate.titles.asMap().entries)
                      RadioListTile<int>(
                        value: entry.key,
                        title: Text(entry.value),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}