import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_projekt/core/database/database_provider.dart';
import 'package:app_projekt/features/backup/data/backup_service.dart';

/// Service exposing JSON export/import of the whole Drift database.
final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(appDatabaseProvider));
});

/// Runs the export / import actions and exposes a busy flag so the settings
/// screen can disable its buttons while a file dialog runs.
class BackupNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Exports the database to a user-selected `.json` file. Returns the result
  /// summary, or `null` when the user cancelled the save dialog.
  Future<BackupExportResult?> exportBackup() async {
    if (state) return null;
    state = true;
    try {
      return await ref.read(backupServiceProvider).exportBackup();
    } finally {
      state = false;
    }
  }

  /// Lets the user pick a `.json` backup file and restores it into the
  /// database. Returns `null` when the user cancelled the file picker.
  Future<BackupImportSummary?> importBackup() async {
    if (state) return null;
    state = true;
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Wybierz kopię zapasową BandSync (.json)',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (files.isEmpty) return null;
      final Uint8List bytes = await files.first.readAsBytes();
      return await ref.read(backupServiceProvider).importBackup(bytes);
    } finally {
      state = false;
    }
  }
}

final backupNotifierProvider =
    NotifierProvider<BackupNotifier, bool>(BackupNotifier.new);