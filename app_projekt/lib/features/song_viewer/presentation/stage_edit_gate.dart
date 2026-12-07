import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';

/// Opens the song editor for [songId] on a long press, unless the
/// "Blokada edycji utworów" toggle is on in the settings.
void openSongEditorOrShowLocked(
  BuildContext context,
  WidgetRef ref,
  String songId,
) {
  if (ref.read(stageEditLockProvider).value ?? false) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Edycja zablokowana w Ustawieniach')),
    );
    return;
  }
  context.push('/song/$songId/edit');
}