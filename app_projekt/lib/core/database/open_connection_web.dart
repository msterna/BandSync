import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

/// Opens the database on the web using the SQLite compiled to WebAssembly.
///
/// Used through a conditional import from `openConnection` declared in
/// `app_database.dart`. Requires `sqlite3.wasm` and `drift_worker.js` to be
/// served from the app root (both live in `web/`). Drift automatically picks
/// the best storage available in the browser (OPFS, IndexedDB or in-memory).
LazyDatabase openConnection() {
  return LazyDatabase(() async {
    final result = await WasmDatabase.open(
      databaseName: 'bandsync',
      sqlite3Uri: Uri.parse('sqlite3.wasm'),
      driftWorkerUri: Uri.parse('drift_worker.js'),
    );
    return result.resolvedExecutor;
  });
}