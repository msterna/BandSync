import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/network/domain/entities/sync_song_bundle.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/network/presentation/widgets/sync_diff_helpers.dart';

/// Lists every song that was edited on two devices during a database sync
/// and lets the user keep either the local or the network version.
///
/// Layout: one card per conflicted song with the modification dates, titles,
/// chord-set summaries and an LCS line diff of the lyrics (changed rows
/// highlighted), followed by the two decision buttons. On wide screens the
/// two lyrics versions are shown side by side.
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
              itemBuilder: (context, index) => _ConflictCard(conflict: conflicts[index]),
            ),
    );
  }
}

/// Card for a single conflicted song with both versions and decision buttons.
class _ConflictCard extends ConsumerWidget {
  const _ConflictCard({required this.conflict});

  final SyncConflict conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(syncConflictsProvider.notifier);
    final localLines = splitLyricsLines(conflict.local.lyrics);
    final remoteLines = splitLyricsLines(conflict.remote.lyrics);
    final diff = computeLyricsDiff(localLines, remoteLines);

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
              label: 'Wersja lokalna',
              bundle: conflict.local,
              isSuggested: conflict.suggestedSide == SyncConflictSide.local,
            ),
            const SizedBox(height: 4.0),
            _VersionRow(
              label: 'Wersja z sieci',
              bundle: conflict.remote,
              isSuggested: conflict.suggestedSide == SyncConflictSide.remote,
            ),
            const SizedBox(height: 12.0),
            Text(
              'Różnice w tekście',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8.0),
            LayoutBuilder(
              builder: (context, constraints) {
                final sideBySide = constraints.maxWidth >= 560;
                return sideBySide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _LyricsDiffColumn(diff: diff, side: 0)),
                          const SizedBox(width: 12.0),
                          Expanded(child: _LyricsDiffColumn(diff: diff, side: 1)),
                        ],
                      )
                    : _LyricsDiffColumn(diff: diff, side: null);
              },
            ),
            const SizedBox(height: 16.0),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        notifier.resolve(conflict, SyncConflictSide.local),
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Zachowaj wersję lokalną'),
                  ),
                ),
                const SizedBox(width: 12.0),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        notifier.resolve(conflict, SyncConflictSide.remote),
                    icon: const Icon(Icons.cloud_download),
                    label: const Text('Przyjmij wersję z sieci'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFEDEDED),
                  fontWeight: FontWeight.w600,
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

/// Diff view of the lyrics. [side] `0`/`1` renders one of the two versions
/// (side by side layout), `null` renders both stacked (narrow screens).
class _LyricsDiffColumn extends StatelessWidget {
  const _LyricsDiffColumn({required this.diff, required this.side});

  final List<LyricsDiffLine> diff;
  final int? side;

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
          if (side == null) ...[
            const Text(
              'Lokalna ◄ ► Zdalna (zmienione linie wyróżnione)',
              style: TextStyle(color: Color(0xFFC4C4C4), fontSize: 12.0),
            ),
            const SizedBox(height: 6.0),
          ],
          for (final line in diff) _buildLine(context, line),
        ],
      ),
    );
  }

  Widget _buildLine(BuildContext context, LyricsDiffLine line) {
    final text = switch (side) {
      0 => line.local,
      1 => line.remote,
      _ => '${line.local}  |  ${line.remote}',
    };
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

/// `yyyy-MM-dd HH:mm` rendering used in the version rows.
String _formatDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}