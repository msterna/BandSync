import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Application version read from the platform (mirrors the `version:`
/// entry in `pubspec.yaml`) and exposed as a ready-to-display Polish
/// label, e.g. `Wersja 0.1.1 (2)`.
///
/// When the platform reports no build number the label falls back to
/// `Wersja <version>` without the build suffix.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? 'Wersja ${info.version}'
      : 'Wersja ${info.version} (${info.buildNumber})';
});
