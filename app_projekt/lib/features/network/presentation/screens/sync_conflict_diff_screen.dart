import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/widgets/sync_diff_helpers.dart';

/// Lists every song that was edited on two devices during a database sync
/// and lets the user resolve the conflict independently per layer:
///
/// - Warstwa A (tekst + metadane): `Wersja A (lokalna)`,
///   `Wersja B (zdalna / Master)` or `Utwórz nowy` (the local version becomes
///   a separate song, then layers B and C are skipped for this pair);
/// - Warstwa B (zestawy akordów): per differing remote set —
///   `Dodaj jako nowy zestaw`, `Zamień z istniejącym` (with a target-set
///   picker; the replaced set's profile assignments are merged) or `Pomiń`;
/// - Warstwa C (własna notatka): `Zachowaj z urządzenia A (lokalne)`,
///   `Użyj z urządzenia B (Master)` or `Połącz`.
///
/// Only the layers that actually require a decision are shown. The batch
/// button at the bottom sends every decision to the master with `sync_ack`
/// (`SyncConflictsNotifier.confirmAll`).
class SyncConflictDiffScreen extends ConsumerWidget {
  const SyncConflictDiffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(syncConflictsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Konflikty synchronizacji'),
        centerTitle: true,
      ),
      body: conflicts.isEmpty
          ? const Center(
              child: Text(
                'Brak konfliktów — wszystkie wersje utworów są zgodne.',
                style: TextStyle(color: Color(0xFFC4C4C4)),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16.0),
              itemCount: conflicts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16.0),
              itemBuilder: (context, index) =>
                  _ConflictCard(conflict: conflicts[index]),
            ),
      bottomNavigationBar:
          conflicts.isEmpty ? null : _ConfirmAllBar(conflicts: conflicts),
    );
  }
}

/// Bottom bar with the batch confirm button: enabled once every conflict
/// carries a decision on all of its disputed layers, then it stores the
/// decisions locally and sends the whole batch to the master.
class _ConfirmAllBar extends ConsumerWidget {
  const _ConfirmAllBar({required this.conflicts});

  final List<SyncConflict> conflicts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allResolved = conflicts.every((conflict) => conflict.isResolved);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 8.0),
        child: FilledButton.icon(
          onPressed: allResolved ? () => _confirm(context, ref) : null,
          icon: const Icon(Icons.cloud_upload),
          label: Text(
            allResolved
                ? 'Zatwierdź wybory i wyślij do Mastera'
                : 'Uzupełnij wszystkie decyzje, aby zatwierdzić',
          ),
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(syncConflictsProvider.notifier)
        .confirmAll();
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Nie wszystkie konflikty mają jeszcze wybór.'),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Wysłano decyzje konfliktów do Mastera.'),
      ),
    );
    if (context.mounted) context.pop();
  }
}

/// Card for a single conflicted song: both versions, the lyrics diff and the
/// decision sections of the layers that actually need one.
class _ConflictCard extends ConsumerWidget {
  const _ConflictCard({required this.conflict});

  final SyncConflict conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(syncConflictsProvider.notifier);
    final textDecision = conflict.textDecision;
    // "Utwórz nowy" splits the pair into two songs: layers B and C no longer
    // need (and never run) a decision.
    final split = textDecision == SyncTextDecision.createNew;
    final chordSetsDisputed =
        !split && conflict.chordSetConflicts.isNotEmpty;
    final noteDisputed = !split && conflict.noteConflict != null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              conflict.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8.0),
            _VersionRow(
              label: 'Wersja A (lokalna)',
              bundle: conflict.local,
              isSuggested: conflict.suggestedSide == SyncConflictSide.local,
            ),
            const SizedBox(height: 4.0),
            _VersionRow(
              label: 'Wersja B (zdalna / Master)',
              bundle: conflict.remote,
              isSuggested: conflict.suggestedSide == SyncConflictSide.remote,
            ),
            const SizedBox(height: 16.0),
            const _SectionHeader(
              icon: Icons.text_snippet,
              label: 'Warstwa A — Tekst i metadane',
            ),
            const SizedBox(height: 8.0),
            _LyricsDiffPreview(local: conflict.local.lyrics, remote: conflict.remote.lyrics),
            const SizedBox(height: 8.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: [
                _DecisionButton(
                  label: 'Wersja A (lokalna)',
                  icon: Icons.phone_android,
                  selected: textDecision == SyncTextDecision.local,
                  onTap: () => notifier.setTextDecision(
                    conflict.songId,
                    SyncTextDecision.local,
                  ),
                ),
                _DecisionButton(
                  label: 'Wersja B (zdalna / Master)',
                  icon: Icons.cloud,
                  selected: textDecision == SyncTextDecision.remote,
                  onTap: () => notifier.setTextDecision(
                    conflict.songId,
                    SyncTextDecision.remote,
                  ),
                ),
                _DecisionButton(
                  label: 'Utwórz nowy',
                  icon: Icons.library_add,
                  selected: textDecision == SyncTextDecision.createNew,
                  onTap: () => notifier.setTextDecision(
                    conflict.songId,
                    SyncTextDecision.createNew,
                  ),
                ),
              ],
            ),
            if (split) ...[
              const SizedBox(height: 8.0),
              const Text(
                'Lokalny utwór zostanie zapisany pod nowym identyfikatorem — '
                'Warstwy B i C są pomijane dla tej pary.',
                style: TextStyle(color: Color(0xFFC4C4C4), fontSize: 12.0),
              ),
            ],
            if (chordSetsDisputed) ...[
              const SizedBox(height: 16.0),
              const _SectionHeader(
                icon: Icons.music_note,
                label: 'Warstwa B — Zestawy akordów',
              ),
              for (final item in conflict.chordSetConflicts)
                _ChordSetDecisionRow(conflict: conflict, item: item),
            ],
            if (noteDisputed) ...[
              const SizedBox(height: 16.0),
              const _SectionHeader(
                icon: Icons.sticky_note_2,
                label: 'Warstwa C — Twoje notatki',
              ),
              _NoteConflictSection(conflict: conflict),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section title with a leading icon.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18.0, color: const Color(0xFF90CAF9)),
        const SizedBox(width: 6.0),
        // Expanded so long labels wrap on narrow screens instead of
        // overflowing the row.
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    );
  }
}

/// One Warstwa B decision row: the incoming remote set plus the three
/// choices; "Zamień z istniejącym" reveals the target-set picker.
class _ChordSetDecisionRow extends ConsumerWidget {
  const _ChordSetDecisionRow({required this.conflict, required this.item});

  final SyncConflict conflict;
  final SyncChordSetConflict item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(syncConflictsProvider.notifier);
    final decision = item.decision;
    final chordsPreview = item.remoteSet.chords.replaceAll('\n', ' · ');

    return Container(
      margin: const EdgeInsets.only(top: 8.0),
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Z zestawu Mastera: ${item.remoteSet.key}, capo ${item.remoteSet.capo}',
            style: const TextStyle(
              color: Color(0xFFEDEDED),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4.0),
          Text(
            chordsPreview.isEmpty ? '(pusty zapis akordów)' : chordsPreview,
            style: const TextStyle(
              color: Color(0xFFC4C4C4),
              fontSize: 12.0,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 8.0),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: [
              _DecisionButton(
                label: 'Dodaj jako nowy zestaw',
                icon: Icons.add_circle_outline,
                selected: decision == SyncChordSetDecision.addNew,
                onTap: () => notifier.setChordSetDecision(
                  conflict.songId,
                  item.remoteSet.key,
                  item.remoteSet.capo,
                  SyncChordSetDecision.addNew,
                ),
              ),
              if (item.localOptions.isNotEmpty)
                _DecisionButton(
                  label: 'Zamień z istniejącym',
                  icon: Icons.swap_horiz,
                  selected: decision == SyncChordSetDecision.replace,
                  onTap: () => notifier.setChordSetDecision(
                    conflict.songId,
                    item.remoteSet.key,
                    item.remoteSet.capo,
                    SyncChordSetDecision.replace,
                    targetKey: item.target == null
                        ? null
                        : item.localOptions[item.target!].key,
                    targetCapo: item.target == null
                        ? null
                        : item.localOptions[item.target!].capo,
                  ),
                ),
              _DecisionButton(
                label: 'Pomiń',
                icon: Icons.close,
                selected: decision == SyncChordSetDecision.skip,
                onTap: () => notifier.setChordSetDecision(
                  conflict.songId,
                  item.remoteSet.key,
                  item.remoteSet.capo,
                  SyncChordSetDecision.skip,
                ),
              ),
            ],
          ),
          if (decision == SyncChordSetDecision.replace &&
              item.localOptions.isNotEmpty) ...[
            const SizedBox(height: 8.0),
            DropdownButtonFormField<int>(
              initialValue: item.target,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Lokalny zestaw do podmiany',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                for (var index = 0; index < item.localOptions.length; index++)
                  DropdownMenuItem<int>(
                    value: index,
                    child: Text(
                      _chordSetLabel(item.localOptions[index]),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (index) {
                if (index == null) return;
                final option = item.localOptions[index];
                notifier.setChordSetDecision(
                  conflict.songId,
                  item.remoteSet.key,
                  item.remoteSet.capo,
                  SyncChordSetDecision.replace,
                  targetKey: option.key,
                  targetCapo: option.capo,
                );
              },
            ),
          ],
          if (decision == SyncChordSetDecision.replace &&
              item.target == null)
            const Padding(
              padding: EdgeInsets.only(top: 6.0),
              child: Text(
                'Wybierz lokalny zestaw, który ma zostać podmieniony.',
                style: TextStyle(color: Color(0xFFFFB74D), fontSize: 12.0),
              ),
            ),
        ],
      ),
    );
  }
}

/// Warstwa C section: both versions of the active profile's own note side by
/// side (stacked on narrow screens) plus the three merge decisions.
class _NoteConflictSection extends ConsumerWidget {
  const _NoteConflictSection({required this.conflict});

  final SyncConflict conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(syncConflictsProvider.notifier);
    final noteConflict = conflict.noteConflict;
    if (noteConflict == null) return const SizedBox.shrink();
    final decision = noteConflict.decision;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 560;
            final columns = [
              _NoteBox(label: 'Wersja A (lokalna)', text: noteConflict.localNote),
              _NoteBox(
                label: 'Wersja B (zdalna / Master)',
                text: noteConflict.remoteNote,
              ),
            ];
            return sideBySide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: columns[0]),
                      const SizedBox(width: 12.0),
                      Expanded(child: columns[1]),
                    ],
                  )
                : Column(
                    children: [
                      columns[0],
                      const SizedBox(height: 8.0),
                      columns[1],
                    ],
                  );
          },
        ),
        const SizedBox(height: 8.0),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: [
            _DecisionButton(
              label: 'Zachowaj z urządzenia A (lokalne)',
              icon: Icons.phone_android,
              selected: decision == SyncNoteDecision.keepLocal,
              onTap: () => notifier.setNoteDecision(
                conflict.songId,
                SyncNoteDecision.keepLocal,
              ),
            ),
            _DecisionButton(
              label: 'Użyj z urządzenia B (Master)',
              icon: Icons.cloud,
              selected: decision == SyncNoteDecision.useRemote,
              onTap: () => notifier.setNoteDecision(
                conflict.songId,
                SyncNoteDecision.useRemote,
              ),
            ),
            _DecisionButton(
              label: 'Połącz',
              icon: Icons.merge,
              selected: decision == SyncNoteDecision.mergeBoth,
              onTap: () => notifier.setNoteDecision(
                conflict.songId,
                SyncNoteDecision.mergeBoth,
              ),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6.0),
          child: Text(
            '"Połącz" scala oba teksty rozdzielone linią myślników.',
            style: TextStyle(color: Color(0xFFC4C4C4), fontSize: 12.0),
          ),
        ),
      ],
    );
  }
}

/// One side of the note comparison: label plus the (possibly empty) note.
class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFEDEDED),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4.0),
          Text(
            text.trim().isEmpty ? '(brak notatki)' : text.trim(),
            style: const TextStyle(fontSize: 13.0),
          ),
        ],
      ),
    );
  }
}

/// Single decision button: filled and toned while selected, outlined
/// otherwise.
class _DecisionButton extends StatelessWidget {
  const _DecisionButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return selected
        ? FilledButton.tonalIcon(
            onPressed: onTap,
            icon: Icon(icon, size: 18.0),
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 18.0),
            label: Text(label),
          );
  }
}

/// One side of the comparison: date, titles and chord-set summary.
class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.label,
    required this.bundle,
    required this.isSuggested,
  });

  final String label;
  final SyncSongBundle bundle;
  final bool isSuggested;

  @override
  Widget build(BuildContext context) {
    final altTitles = bundle.altTitles.isEmpty
        ? 'brak'
        : bundle.altTitles.join(', ');
    return Container(
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(8.0),
        border: isSuggested
            ? Border.all(color: const Color(0xFFFFB74D))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Expanded so the label wraps on narrow screens instead of
              // overflowing the row.
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFEDEDED),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (isSuggested) ...[
                const SizedBox(width: 8.0),
                const Text(
                  '(nowsza)',
                  style: TextStyle(color: Color(0xFFFFB74D), fontSize: 12.0),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4.0),
          Text('Zmodyfikowano: ${_formatDate(bundle.updatedAt)}'),
          Text('Tytuły alternatywne: $altTitles'),
          Text('Tonacja / Capo: ${describeChordSets(bundle)}'),
        ],
      ),
    );
  }
}

/// LCS line diff of the two lyrics versions; changed rows highlighted.
///
/// The preview is trimmed by default to the changed rows plus at most ±2
/// unchanged context rows around each change block ([truncateLyricsDiff]);
/// distant blocks are joined with a `…` separator. When something was
/// actually cut, a discreet `Pokaż cały tekst` / `Pokaż tylko różnice`
/// toggle expands the full lyrics of both versions.
///
/// Responsive layout: from 600 px up the two versions sit side by side in
/// two columns; narrower screens stack them vertically (Wersja A above
/// Wersja B).
class _LyricsDiffPreview extends StatefulWidget {
  const _LyricsDiffPreview({required this.local, required this.remote});

  final String local;
  final String remote;

  @override
  State<_LyricsDiffPreview> createState() => _LyricsDiffPreviewState();
}

class _LyricsDiffPreviewState extends State<_LyricsDiffPreview> {
  bool _showFullText = false;

  @override
  Widget build(BuildContext context) {
    final diff = computeLyricsDiff(
      splitLyricsLines(widget.local),
      splitLyricsLines(widget.remote),
    );
    final trimmed = truncateLyricsDiff(diff);
    final wasTrimmed = trimmed.length < diff.length;
    final rows = _showFullText
        ? [
            for (final line in diff) LyricsDiffRow.line(line),
          ]
        : trimmed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wasTrimmed) ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () =>
                  setState(() => _showFullText = !_showFullText),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _showFullText ? 'Pokaż tylko różnice' : 'Pokaż cały tekst',
                style: const TextStyle(
                  color: Color(0xFF90CAF9),
                  fontSize: 12.0,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4.0),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 600;
            final columns = [
              _DiffColumn(
                rows: rows,
                side: 0,
                label: 'Wersja A (lokalna)',
              ),
              _DiffColumn(
                rows: rows,
                side: 1,
                label: 'Wersja B (zdalna / Master)',
              ),
            ];
            return sideBySide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: columns[0]),
                      const SizedBox(width: 12.0),
                      Expanded(child: columns[1]),
                    ],
                  )
                : Column(
                    children: [
                      columns[0],
                      const SizedBox(height: 8.0),
                      columns[1],
                    ],
                  );
          },
        ),
      ],
    );
  }
}

/// Diff view of one lyrics version: [side] picks the rendered text (`0` —
/// local, `1` — remote), [label] is the header above the rows.
class _DiffColumn extends StatelessWidget {
  const _DiffColumn({required this.rows, required this.side, this.label});

  final List<LyricsDiffRow> rows;
  final int side;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(8.0),
      ),
      padding: const EdgeInsets.all(10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: const TextStyle(
                color: Color(0xFFEDEDED),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6.0),
          ],
          for (final row in rows) _buildRow(context, row),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, LyricsDiffRow row) {
    if (row.isSeparator) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 2.0),
        child: Text(
          '…',
          style: TextStyle(color: Color(0xFFC4C4C4), fontSize: 13.0),
        ),
      );
    }
    final line = row.line!;
    final text = side == 0 ? line.local : line.remote;
    final changed = !line.same && text.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      color: changed ? const Color(0x33EF5350) : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 1.0),
      child: Text(
        text.isEmpty ? ' ' : text,
        style: const TextStyle(fontSize: 13.0, fontFamily: 'monospace'),
      ),
    );
  }
}

/// Short dropdown label of a local chord set: identity plus the first line
/// of its chords.
String _chordSetLabel(SyncChordSet set) {
  final firstLine = set.chords.split('\n').first.trim();
  final chords = firstLine.isEmpty ? '' : ' — $firstLine';
  return '${set.key}, capo ${set.capo}$chords';
}

/// `yyyy-MM-dd HH:mm` rendering used in the version rows.
String _formatDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}