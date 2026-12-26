import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/songs/data/providers/song_providers.dart';
import 'package:app_projekt/features/song_editor/domain/use_cases/save_song_use_case.dart';
import 'package:app_projekt/features/song_editor/presentation/providers/song_editor_provider.dart';

/// Full song editor: basic data (title, alternative titles, tags, tempo and
/// time signature), a dynamic list of chord sets and the lyrics. Saved in a
/// single Drift transaction; leaving with unsaved changes asks for
/// confirmation.
///
/// Pass [songId] to edit an existing song, or `null` to create a new one.
class SongEditorScreen extends ConsumerWidget {
  final String? songId;

  const SongEditorScreen({super.key, this.songId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(songEditorProvider(songId).notifier);
    final songAsync = ref.watch(songEditorProvider(songId));

    return PopScope<Object?>(
      // Free to leave when nothing is unsaved; otherwise intercept the back
      // action and ask for confirmation before discarding.
      canPop: !(songAsync.value?.hasUnsavedChanges ?? false),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard(context);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0D0D),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0D0D0D),
          foregroundColor: const Color(0xFFEDEDED),
          title: Text(songId == null ? 'Nowy utwór' : 'Edytor utworu'),
          actions: [
            TextButton.icon(
              onPressed:
                  (songAsync.value?.isSaving ?? false) ||
                      songAsync.value == null
                  ? null
                  : () => _saveSong(context, ref, notifier),
              icon: const Icon(Icons.save_outlined, size: 20),
              label: const Text('Zapisz'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFB74D),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: songAsync.when(
          data: (state) => _SongEditorForm(songId: songId, state: state),
          loading: () => const Center(
            child: CircularProgressIndicator(color: Color(0xFFFFB74D)),
          ),
          error: (error, stack) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Błąd: $error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFEDEDED), fontSize: 16),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDiscard(BuildContext context) async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Niezapisane zmiany'),
        content: const Text(
          'Masz niezapisane zmiany. Czy na pewno chcesz wyjść bez zapisywania?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Wyjdź bez zapisu'),
          ),
        ],
      ),
    );
    if (discard == true && context.mounted) context.pop();
  }

}

/// Validates and saves; on success invalidates the songbook providers and
/// pops the screen. Shows a snackbar when validation fails.
Future<void> _saveSong(
  BuildContext context,
  WidgetRef ref,
  SongEditorNotifier notifier,
) async {
  final error = await notifier.save();
  if (!context.mounted) return;
  if (error != null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error)));
    return;
  }
  invalidateSongbookProviders(ref);
  final navigator = Navigator.of(context);
  if (navigator.canPop()) navigator.pop();
}

/// The scrollable editor form bound to [SongEditorState].
class _SongEditorForm extends ConsumerStatefulWidget {
  final String? songId;
  final SongEditorState state;

  const _SongEditorForm({required this.songId, required this.state});

  @override
  ConsumerState<_SongEditorForm> createState() => _SongEditorFormState();
}

class _SongEditorFormState extends ConsumerState<_SongEditorForm> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _lyricsController = TextEditingController();
  final TextEditingController _bpmController = TextEditingController();
  final TextEditingController _timeSignatureController =
      TextEditingController();
  final TextEditingController _altTitleController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllers(widget.state);
  }

  @override
  void didUpdateWidget(covariant _SongEditorForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _syncControllers(widget.state);
  }

  /// Pushes stored values into the text controllers, skipping fields whose
  /// text already matches so the cursor stays stable while typing.
  void _syncControllers(SongEditorState state) {
    _setText(_titleController, state.title);
    _setText(_lyricsController, state.lyrics);
    _setText(_bpmController, state.bpmText);
    _setText(_timeSignatureController, state.timeSignature);
  }

  void _setText(TextEditingController controller, String value) {
    if (controller.text != value) controller.text = value;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _lyricsController.dispose();
    _bpmController.dispose();
    _timeSignatureController.dispose();
    _altTitleController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  SongEditorNotifier get _notifier =>
      ref.read(songEditorProvider(widget.songId).notifier);

  void _insertSlideSeparator() {
    final text = _lyricsController.text;
    final selection = _lyricsController.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    final separator = start == 0 ? '---\n' : '\n---\n';
    final newText = text.replaceRange(start, end, separator);
    final cursor = start + separator.length;

    _notifier.setLyrics(newText);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _lyricsController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursor),
      );
    });
  }

  Future<void> _addAltTitle() async {
    final added = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nowy tytuł alternatywny'),
        content: TextField(
          controller: _altTitleController..clear(),
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'Tytuł…'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_altTitleController.text),
            child: const Text('Dodaj'),
          ),
        ],
      ),
    );
    if (added != null && added.trim().isNotEmpty) {
      _notifier.addAltTitle(added.trim());
    }
  }

  void _addTag(String value) {
    final tag = value.trim();
    if (tag.isEmpty || widget.state.tags.contains(tag)) return;
    _notifier.addTag(tag);
    _tagController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final allTagsAsync = ref.watch(allTagsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionCard(
            title: 'Dane podstawowe',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  onChanged: _notifier.setTitle,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Tytuł główny *',
                    hintText: 'Tytuł piosenki',
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Tytuły alternatywne',
                  style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < state.altTitles.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF242424),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              state.altTitles[i],
                              style: const TextStyle(
                                color: Color(0xFFEDEDED),
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Usuń tytuł alternatywny',
                          onPressed: () => _notifier.removeAltTitleAt(i),
                          icon: const Icon(
                            Icons.close,
                            size: 20,
                            color: Color(0xFFEF5350),
                          ),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _addAltTitle,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('+ Dodaj tytuł alternatywny'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEDEDED),
                      side: const BorderSide(color: Color(0xFF4E4E4E)),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildTagsSection(state, allTagsAsync),
                const SizedBox(height: 16),
                const Divider(height: 24),
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Parametry rytmiczne (dla Perkusisty)',
                    style: TextStyle(
                      color: Color(0xFFB0B0B0),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _bpmController,
                        onChanged: _notifier.setBpmText,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Tempo (BPM)',
                          hintText: '120',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _timeSignatureController,
                        onChanged: _notifier.setTimeSignature,
                        keyboardType: TextInputType.text,
                        decoration: const InputDecoration(
                          labelText: 'Metrum',
                          hintText: '4/4',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _ChordSetsSection(songId: widget.songId, state: state),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Tekst piosenki',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Slajdy dla Wokalisty rozdzielane są separatorem --- w osobnej linii.',
                  style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _lyricsController,
                  onChanged: _notifier.setLyrics,
                  minLines: 10,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    hintText: 'Słowa piosenki…',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _insertSlideSeparator,
                    icon: const Icon(Icons.view_agenda_outlined, size: 18),
                    label: const Text('Wstaw separator slajdu (---)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEDEDED),
                      side: const BorderSide(color: Color(0xFF4E4E4E)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: state.isSaving
                ? null
                : () => _saveSong(context, ref, _notifier),
            icon: state.isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(state.isSaving ? 'Zapisywanie…' : 'Zapisz utwór'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection(
    SongEditorState state,
    AsyncValue<List<String>> allTagsAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Tagi tematyczne',
          style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var i = 0; i < state.tags.length; i++)
              InputChip(
                label: Text(state.tags[i]),
                onDeleted: () => _notifier.removeTagAt(i),
                backgroundColor: const Color(0xFF242424),
                labelStyle: const TextStyle(color: Color(0xFFEDEDED)),
                deleteIconColor: const Color(0xFFB0B0B0),
              ),
            if (state.tags.isEmpty)
              const Text(
                'Brak tagów.',
                style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _tagController,
          onSubmitted: _addTag,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Dodaj tag',
            hintText: 'Do Ducha, O krzyżu, Psalm…',
            isDense: true,
            suffixIcon: Icon(Icons.sell_outlined, size: 20),
          ),
        ),
        allTagsAsync.when(
          data: (allTags) {
            final suggestions = allTags
                .where((t) => !state.tags.contains(t))
                .toList();
            if (suggestions.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final tag in suggestions.take(12))
                    ActionChip(
                      avatar: const Icon(
                        Icons.add,
                        size: 16,
                        color: Color(0xFFB0B0B0),
                      ),
                      label: Text(tag),
                      onPressed: () => _addTag(tag),
                      backgroundColor: const Color(0xFF1F1F1F),
                      labelStyle: const TextStyle(
                        color: Color(0xFFEDEDED),
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Dark-themed card grouping one editor section.
class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2C2C2C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: Color(0xFFFFB74D),
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Dynamic list of chord sets: key, capo (0–12), default flag, musician
/// profile assignments and a monospace chords field whose whitespace is
/// preserved verbatim.
///
/// While the active profile is a vocalist or a drummer the chords stay
/// read-only; the "Odblokuj" button lifts the block for this session.
class _ChordSetsSection extends ConsumerStatefulWidget {
  final String? songId;
  final SongEditorState state;

  const _ChordSetsSection({required this.songId, required this.state});

  @override
  ConsumerState<_ChordSetsSection> createState() => _ChordSetsSectionState();
}

class _ChordSetsSectionState extends ConsumerState<_ChordSetsSection> {
  /// True after the user pressed "Odblokuj" for a blocked role.
  bool _unlocked = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final songId = widget.songId;
    final role = ref.watch(activeMusicianProfileProvider).value?.role;
    // Vocal and drum profiles have no chords to play; the section stays
    // locked unless the user unlocks it explicitly.
    final blockedByRole =
        role != null &&
        (MusicianRole.isVocalist(role) || MusicianRole.isDrummer(role)) &&
        !_unlocked;

    return _SectionCard(
      title: 'Zestawy akordów',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (blockedByRole)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edycja akordów jest zablokowana dla profilu '
                    '${MusicianRole.displayName(role)}.',
                    style: const TextStyle(
                      color: Color(0xFFEDEDED),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _unlocked = true),
                      icon: const Icon(Icons.lock_open_outlined, size: 18),
                      label: const Text('Odblokuj'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFB74D),
                        side: const BorderSide(color: Color(0xFFFFB74D)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (var i = 0; i < state.chordSets.length; i++)
            Padding(
              key: ValueKey('chord-set-$i'),
              padding: const EdgeInsets.only(bottom: 12),
              child: _ChordSetCard(
                songId: songId,
                index: i,
                draft: state.chordSets[i],
                locked: blockedByRole,
              ),
            ),
          if (state.chordSets.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Brak zestawów akordów. Dodaj zestaw, aby zapisać tonację i akordy.',
                style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: blockedByRole
                  ? null
                  : () => ref
                        .read(songEditorProvider(songId).notifier)
                        .addChordSet(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('+ Dodaj zestaw akordów'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFEDEDED),
                side: const BorderSide(color: Color(0xFF4E4E4E)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One chord-set card. The key/chords text fields keep their own controllers
/// so typing never loses the cursor; every change is pushed to the notifier.
class _ChordSetCard extends ConsumerStatefulWidget {
  final String? songId;
  final int index;
  final ChordSetDraft draft;

  /// True while chord editing is blocked for the active profile.
  final bool locked;

  const _ChordSetCard({
    required this.songId,
    required this.index,
    required this.draft,
    this.locked = false,
  });

  @override
  ConsumerState<_ChordSetCard> createState() => _ChordSetCardState();
}

class _ChordSetCardState extends ConsumerState<_ChordSetCard> {
  late final TextEditingController _keyController = TextEditingController(
    text: widget.draft.key,
  );

  // Chords are never trimmed: every space, indentation and empty line is
  // stored exactly as typed.
  late final TextEditingController _chordsController = TextEditingController(
    text: widget.draft.chords,
  );

  @override
  void dispose() {
    _keyController.dispose();
    _chordsController.dispose();
    super.dispose();
  }

  /// Pushes the current field values to the notifier. Uses [ChordSetDraft
  /// .copyWith] so every field not edited here — including the selected
  /// profile lists — is preserved; rebuilding a fresh draft used to wipe
  /// the "Domyślny dla" / "Wyświetlaj dla" selections on every keystroke.
  void _pushUpdate({int? capo}) {
    ref
        .read(songEditorProvider(widget.songId).notifier)
        .updateChordSet(
          widget.index,
          widget.draft.copyWith(
            key: _keyController.text,
            capo: capo ?? widget.draft.capo,
            chords: _chordsController.text,
          ),
        );
  }

  /// The two profile-assignment sections of a chord set card, offered only
  /// for roles that display chords (Gitara, Instrument): "Wyświetlaj dla"
  /// (visibility — a profile may be picked in several sets) and "Domyślny
  /// dla" (per-profile default — mutually exclusive across the song's sets).
  Widget _buildProfileSections(ChordSetDraft draft, bool locked) {
    return ref.watch(allMusicianProfilesProvider).when(
      data: (profiles) {
        // Only roles that display chords can be assigned a chord set;
        // legacy and free-form instrument names are covered by the
        // predicate. Stale ids of other roles (older songs) simply stay
        // hidden — the editor must not break on them.
        final chordProfiles = profiles
            .where((profile) => MusicianRole.displaysChords(profile.role))
            .toList();
        if (chordProfiles.isEmpty) {
          return const Text(
            'Brak profili z obsługą akordów (Gitara, Instrument).',
            style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildProfileChipSection(
              key: const ValueKey('chord-set-profile-visibility'),
              title: 'Wyświetlaj dla:',
              chordProfiles: chordProfiles,
              selectedIds: draft.visibleProfileIds,
              locked: locked,
              onToggle: (profileId) => ref
                  .read(songEditorProvider(widget.songId).notifier)
                  .toggleChordSetVisibleProfile(widget.index, profileId),
            ),
            const SizedBox(height: 12),
            _buildProfileChipSection(
              key: const ValueKey('chord-set-profile-default'),
              title: 'Domyślny dla:',
              chordProfiles: chordProfiles,
              selectedIds: draft.defaultProfileIds,
              locked: locked,
              onToggle: (profileId) => ref
                  .read(songEditorProvider(widget.songId).notifier)
                  .toggleChordSetProfile(widget.index, profileId),
            ),
          ],
        );
      },
      loading: () => const Text(
        'Ładowanie profili…',
        style: TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
      ),
      error: (error, stack) => Text(
        'Błąd: $error',
        style: const TextStyle(color: Color(0xFFEF5350), fontSize: 13),
      ),
    );
  }

  /// One labelled row of multi-select profile chips. [key] is a stable
  /// identifier for the section (used by widget tests to target a specific
  /// section within a chord set card).
  Widget _buildProfileChipSection({
    required Key key,
    required String title,
    required List<MusicianProfileEntity> chordProfiles,
    required List<String> selectedIds,
    required bool locked,
    required ValueChanged<String> onToggle,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(color: Color(0xFFB0B0B0), fontSize: 13),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final profile in chordProfiles)
              FilterChip(
                label: Text(
                  '${profile.name} '
                  '(${MusicianRole.displayName(profile.role)})',
                ),
                selected: selectedIds.contains(profile.profileId),
                onSelected: locked ? null : (_) => onToggle(profile.profileId),
                backgroundColor: const Color(0xFF1A1A1A),
                selectedColor: const Color(0xFFFFB74D),
                labelStyle: TextStyle(
                  color: selectedIds.contains(profile.profileId)
                      ? Colors.black
                      : const Color(0xFFEDEDED),
                  fontSize: 13,
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final locked = widget.locked;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF202020),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2C2C2C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _keyController,
                  onChanged: locked ? null : (_) => _pushUpdate(),
                  readOnly: locked,
                  decoration: InputDecoration(
                    labelText: 'Tonacja',
                    hintText: 'C-dur, a-moll, Em',
                    isDense: true,
                    suffixIcon: locked
                        ? const Icon(Icons.lock_outline, size: 18)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: draft.capo,
                  decoration: const InputDecoration(
                    labelText: 'Capo',
                    isDense: true,
                  ),
                  dropdownColor: const Color(0xFF242424),
                  items: [
                    for (var fret = 0; fret <= 12; fret++)
                      DropdownMenuItem<int>(
                        value: fret,
                        child: Text(fret == 0 ? '0 (brak)' : '$fret'),
                      ),
                  ],
                  onChanged: locked
                      ? null
                      : (fret) {
                          if (fret != null) _pushUpdate(capo: fret);
                        },
                ),
              ),
              IconButton(
                tooltip: 'Usuń zestaw akordów',
                onPressed: locked
                    ? null
                    : () => ref
                          .read(songEditorProvider(widget.songId).notifier)
                          .removeChordSetAt(widget.index),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Color(0xFFEF5350),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _buildProfileSections(draft, locked),
          const SizedBox(height: 8),
          TextField(
            controller: _chordsController,
            onChanged: locked ? null : (_) => _pushUpdate(),
            readOnly: locked,
            minLines: 4,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              height: 1.4,
              color: Color(0xFFF5F5F5),
            ),
            decoration: const InputDecoration(
              labelText: 'Akordy (spacje i wcięcia zachowane)',
              alignLabelWithHint: true,
            ),
          ),
          // Hint for the chord-script markers: only the chord sheet renders
          // them as superscript / subscript runs; lyrics and notes keep the
          // characters literal.
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Wskazówka: użyj ^ dla indeksu górnego (np. G^sus4) oraz _ '
              'dla dolnego (np. C^7+_d) — w karcie akordów znikną i '
              'zostaną wypisane jako małe indeksy.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF9E9E9E),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
