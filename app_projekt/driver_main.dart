import 'package:flutter_driver/driver_extension.dart';

import 'package:app_projekt/main.dart' as app;

/// Dedicated entrypoint for UI automation (Dart MCP / flutter driver).
///
/// Enables the driver extension so tools like `flutter_driver_command` can
/// tap, type and inspect the running app. The production entrypoint
/// (`main.dart`) is unchanged.
void main() {
  enableFlutterDriverExtension();
  app.main();
}
