import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';

/// Bridges the app lifecycle to the Wi-Fi session layer.
///
/// On `AppLifecycleState.resumed` (the device woke up after the screen went
/// off or the app was backgrounded) it asks:
///
///  * the master notifier to verify that its server socket and mDNS
///    broadcast survived the sleep, re-binding them automatically when the
///    OS closed them (same port, same password and session),
///  * the client notifier to verify its live connection with a ping/pong
///    round trip or to wake an in-flight auto-reconnect immediately.
///
/// Placed at the app root (inside the [ProviderScope]) so it is never torn
/// down by navigation.
class NetworkLifecycleObserver extends ConsumerStatefulWidget {
  const NetworkLifecycleObserver({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NetworkLifecycleObserver> createState() =>
      _NetworkLifecycleObserverState();
}

class _NetworkLifecycleObserverState extends ConsumerState<NetworkLifecycleObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Both sides are independent: a device is either hosting the master or
    // connecting to one (or both, in tests), so each notifier decides for
    // itself whether there is anything to resume. Failures are swallowed —
    // a broken resume must never crash the app on wake-up; the notifiers
    // surface their own error states.
    ref.read(masterServerProvider.notifier).onAppResumed().catchError((_) {});
    ref.read(clientConnectionProvider.notifier).onAppResumed().catchError((_) {});
  }
}
