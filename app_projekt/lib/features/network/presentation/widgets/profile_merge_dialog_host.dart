import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/musician_profiles/domain/entities/musician_role.dart';
import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

/// App-root host that offers the profile-merge decision dialog no matter
/// which screen the client is currently on (network screen, songbook,
/// live song viewer...). It listens to the global
/// [clientConnectionProvider] status, so the prompt is not tied to the
/// lifetime of the network screen and survives navigation.
class ProfileMergeDialogHost extends ConsumerStatefulWidget {
  const ProfileMergeDialogHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ProfileMergeDialogHost> createState() =>
      _ProfileMergeDialogHostState();
}

class _ProfileMergeDialogHostState extends ConsumerState<ProfileMergeDialogHost> {
  /// The match currently offered in the dialog; suppresses duplicate
  /// prompts while the same pending match is still on screen.
  PendingProfileMatch? _shownMatch;

  /// Key of the host's own navigator. The host is placed in
  /// `MaterialApp.builder`, i.e. ABOVE the router's navigator, so no
  /// `Navigator.of(context)` from the host's context can find a navigator:
  /// the dialog is pushed straight onto this navigator, which also is what
  /// puts it above every screen — the router's navigator (and every route
  /// on it) lives in `child`, below this navigator's home route.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    ref.listen(
      clientConnectionProvider.select(
        (asyncValue) => asyncValue.value?.pendingProfileMatch,
      ),
      (previous, next) {
        if (next == null) {
          _shownMatch = null;
          return;
        }
        // The notifier keeps one stable instance per pending match, so
        // identity is a reliable "already asked" marker.
        if (identical(next, _shownMatch)) return;
        _shownMatch = next;
        _askProfileMerge(next);
      },
    );
    return Navigator(
      key: _navigatorKey,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => widget.child,
      ),
    );
  }

  /// Offers the merge decision when the master already knows a profile with
  /// the same name and role as this device's active one: merging keeps the
  /// existing profile's notes and default chord sets, while "new profile"
  /// keeps the local profile as it is (and stops asking for this server).
  Future<void> _askProfileMerge(PendingProfileMatch match) async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    final choice = await navigator.push<bool>(
      DialogRoute<bool>(
        context: navigator.context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Połączenie profili muzyka'),
          content: Text(
            "Na serwerze Master istnieje już profil "
            "'${match.name} (${MusicianRole.displayName(match.role)})'. "
            'Czy połączyć z istniejącym profilem (przejmiesz jego dane, '
            'notatki i domyślne akordy), czy utworzyć nowy osobny profil?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Użyj jako nowy profil'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Połącz z istniejącym'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    if (!mounted) return;
    final notifier = ref.read(clientConnectionProvider.notifier);
    if (choice) {
      await notifier.applyProfileMatch();
    } else {
      await notifier.dismissProfileMatch();
    }
  }
}
