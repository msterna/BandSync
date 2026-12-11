import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/transposition_provider.dart';

/// On-stage semitone transposition control (-12..+12) for one song and one
/// musician profile: `[−1]` / value / `[+1]`. Tapping the value resets the
/// offset to 0. The value is persisted per song + profile
/// (see [songTranspositionProvider]).
///
/// The value is **informational only**: it tells the player which
/// Transpose setting to dial into the instrument (analogous to the capo
/// value for a guitarist). The displayed key and chords always stay
/// exactly as stored in the chord set.
///
/// While the stage edit lock is on the control is disabled — a tap shows
/// the standard „Edycja zablokowana w Ustawieniach" snackbar, like the
/// everywhere-else long-press edit gate.
class TranspositionControl extends ConsumerWidget {
  final String songId;
  final String profileId;

  const TranspositionControl({
    super.key,
    required this.songId,
    required this.profileId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(stageEditLockProvider).value ?? false;
    final provider =
        songTranspositionProvider(SongTranspositionKey(songId, profileId));
    final offset = ref.watch(provider).value ?? 0;

    void apply(int next) {
      if (locked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Edycja zablokowana w Ustawieniach'),
          ),
        );
        return;
      }
      HapticFeedback.lightImpact();
      ref.read(provider.notifier).setSemitones(next);
    }

    void reset() {
      if (locked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Edycja zablokowana w Ustawieniach'),
          ),
        );
        return;
      }
      HapticFeedback.lightImpact();
      ref.read(provider.notifier).reset();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2E2E2E)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, right: 4),
            child: Text(
              'Transpozycja',
              style: TextStyle(
                color: const Color(0xFFB0B0B0),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _StepButton(
            semanticsLabel: 'Zmniejsz transpozycję o półton',
            icon: Icons.remove,
            enabled: !locked,
            onPressed: () => apply(offset - 1),
          ),
          Tooltip(
            message: 'Kliknij, aby zresetować do 0',
            child: Semantics(
              button: true,
              label: 'Transpozycja: ${_formatOffset(offset)}. '
                  'Kliknij, aby zresetować do 0',
              child: InkWell(
                onTap: locked ? null : reset,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    _formatOffset(offset),
                    style: TextStyle(
                      color: offset == 0
                          ? const Color(0xFFEDEDED)
                          : const Color(0xFFFFB74D),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),
          _StepButton(
            semanticsLabel: 'Zwiększ transpozycję o półton',
            icon: Icons.add,
            enabled: !locked,
            onPressed: () => apply(offset + 1),
          ),
        ],
      ),
    );
  }
}

/// Formats an offset for on-stage display: `0`, `+3`, `-2`. Out-of-range
/// values are clamped to -12..+12.
String _formatOffset(int semitones) {
  final clamped = semitones.clamp(
    SongTranspositionNotifier.minSemitones,
    SongTranspositionNotifier.maxSemitones,
  );
  if (clamped == 0) return '0';
  return clamped > 0 ? '+$clamped' : '$clamped';
}

/// One step button of the transposition control (−1 / +1).
class _StepButton extends StatelessWidget {
  final String semanticsLabel;
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  const _StepButton({
    required this.semanticsLabel,
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      enabled: enabled,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled ? onPressed : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              icon,
              size: 22,
              color: enabled
                  ? const Color(0xFFEDEDED)
                  : const Color(0xFF555555),
            ),
          ),
        ),
      ),
    );
  }
}
