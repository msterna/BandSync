import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';

import 'package:app_projekt/core/database/app_database.dart';

/// Result of a successful JSON backup export.
class BackupExportResult {
  const BackupExportResult({
    required this.fileName,
    required this.songCount,
    required this.noteCount,
  });

  final String fileName;
  final int songCount;
  final int noteCount;
}

/// Summary of a successful JSON backup import.
class BackupImportSummary {
  const BackupImportSummary({
    required this.songCount,
    required this.noteCount,
    required this.exportedAt,
  });

  final int songCount;
  final int noteCount;
  final DateTime exportedAt;
}

/// Thrown when the selected file is not a valid BandSync backup.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Exports and imports the complete Drift database (songs, alt titles, chord
/// sets, tags, musician profiles and musician notes) as a readable `.json`
/// file with schema metadata.
class BackupService {
  BackupService(this._database);

  final AppDatabase _database;

  static const String formatId = 'bandsync_backup';
  static const int formatVersion = 1;

  /// Builds the JSON backup payload for the current database contents.
  Future<Map<String, Object?>> buildBackupJson() async {
    final songs = await _database.select(_database.songs).get();
    final altTitles = await _database.select(_database.altTitles).get();
    final chordSets = await _database.select(_database.chordSets).get();
    final songTags = await _database.select(_database.songTags).get();
    final profiles = await _database.select(_database.musicianProfiles).get();
    final notes = await _database.select(_database.musicianNotes).get();

    return <String, Object?>{
      'format': formatId,
      'formatVersion': formatVersion,
      'schemaVersion': _database.schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'BandSync',
      'data': {
        'songs': songs.map(_songToJson).toList(),
        'altTitles': altTitles
            .map((row) => {'songId': row.songId, 'altTitle': row.altTitle})
            .toList(),
        'chordSets': chordSets.map(_chordSetToJson).toList(),
        'songTags': songTags
            .map((row) => {'songId': row.songId, 'tag': row.tag})
            .toList(),
        'musicianProfiles': profiles.map(_profileToJson).toList(),
        'musicianNotes': notes.map(_noteToJson).toList(),
      },
      'counts': {
        'songs': songs.length,
        'altTitles': altTitles.length,
        'chordSets': chordSets.length,
        'songTags': songTags.length,
        'musicianProfiles': profiles.length,
        'musicianNotes': notes.length,
      },
    };
  }

  /// Asks the user for a destination file, writes the JSON backup there and
  /// returns a summary; `null` when the user cancelled the save dialog.
  Future<BackupExportResult?> exportBackup() async {
    final payload = await buildBackupJson();
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)),
    );
    final now = DateTime.now();
    final dateStamp =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final fileName = 'bandsync_backup_$dateStamp.json';

    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
      dialogTitle: 'Zapisz kopię zapasową bazy',
    );
    if (uri == null) return null;

    final counts = payload['counts']! as Map;
    return BackupExportResult(
      fileName: fileName,
      songCount: counts['songs']! as int,
      noteCount: counts['musicianNotes']! as int,
    );
  }

  /// Validates the JSON structure of [bytes] and restores every record in a
  /// single Drift transaction (`insertOnConflictUpdate`, so existing rows with
  /// the same primary keys are updated in place).
  Future<BackupImportSummary> importBackup(Uint8List bytes) async {
    final Map<String, dynamic> root;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const BackupFormatException(
          'Nieprawidłowy format kopii: oczekiwano obiektu JSON.',
        );
      }
      root = decoded;
    } on FormatException {
      throw const BackupFormatException('Plik nie jest poprawnym plikiem JSON.');
    }

    if (root['format'] != formatId) {
      throw const BackupFormatException(
        'To nie jest kopia zapasowa BandSync (brak klucza "format").',
      );
    }
    final data = root['data'];
    if (data is! Map<String, dynamic>) {
      throw const BackupFormatException(
        'Kopia zapasowa nie zawiera sekcji "data".',
      );
    }

    final songs = _readList(data, 'songs');
    final altTitles = _readList(data, 'altTitles');
    final chordSets = _readList(data, 'chordSets');
    final songTags = _readList(data, 'songTags');
    final profiles = _readList(data, 'musicianProfiles');
    final notes = _readList(data, 'musicianNotes');

    final exportedAt = DateTime.tryParse('${root['exportedAt']}');

    await _database.transaction(() async {
      // Profiles first: musician notes reference them.
      for (final profile in profiles) {
        await _database.musicianProfiles.insertOnConflictUpdate(
          MusicianProfilesCompanion.insert(
            profileId: _readString(profile, 'profileId'),
            role: _readString(profile, 'role'),
            name: _readString(profile, 'name'),
            createdAt: _readDate(profile, 'createdAt'),
          ),
        );
      }
      for (final song in songs) {
        await _database.songs.insertOnConflictUpdate(
          SongsCompanion.insert(
            id: _readString(song, 'id'),
            title: _readString(song, 'title'),
            lyrics: _readString(song, 'lyrics'),
            createdAt: _readDate(song, 'createdAt'),
            updatedAt: _readDate(song, 'updatedAt'),
            bpm: Value(_readNullableInt(song, 'bpm')),
            timeSignature: Value(
              _readNullableString(song, 'timeSignature') ?? '4/4',
            ),
          ),
        );
      }
      for (final row in altTitles) {
        await _database.altTitles.insertOnConflictUpdate(
          AltTitlesCompanion.insert(
            songId: _readString(row, 'songId'),
            altTitle: _readString(row, 'altTitle'),
          ),
        );
      }
      for (final row in chordSets) {
        await _database.chordSets.insertOnConflictUpdate(
          ChordSetsCompanion.insert(
            songId: _readString(row, 'songId'),
            key: _readString(row, 'key'),
            capo: _readInt(row, 'capo'),
            chords: _readString(row, 'chords'),
            isDefault: _readBool(row, 'isDefault'),
            defaultProfileIds: Value(
              _readNullableString(row, 'defaultProfileIds') ?? '[]',
            ),
            // Absent in older backups: stored as NULL, which the repositories
            // resolve to the set's defaultProfileIds (legacy fallback).
            visibleProfileIds: Value(
              _readNullableString(row, 'visibleProfileIds'),
            ),
          ),
        );
      }
      for (final row in songTags) {
        await _database.songTags.insertOnConflictUpdate(
          SongTagsCompanion.insert(
            songId: _readString(row, 'songId'),
            tag: _readString(row, 'tag'),
          ),
        );
      }
      for (final note in notes) {
        await _database.musicianNotes.insertOnConflictUpdate(
          MusicianNotesCompanion.insert(
            songId: _readString(note, 'songId'),
            profileId: _readString(note, 'profileId'),
            note: _readString(note, 'note'),
            updatedAt: _readDate(note, 'updatedAt'),
          ),
        );
      }
    });

    return BackupImportSummary(
      songCount: songs.length,
      noteCount: notes.length,
      exportedAt: exportedAt ?? DateTime.now(),
    );
  }

  static List<Map<String, dynamic>> _readList(
    Map<String, dynamic> data,
    String key,
  ) {
    final value = data[key];
    if (value is! List) {
      throw BackupFormatException('Brak lub nieprawidłowa lista "$key".');
    }
    return value.whereType<Map<dynamic, dynamic>>().map(
      (row) => Map<String, dynamic>.from(row),
    ).toList();
  }

  static String _readString(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is! String) {
      throw BackupFormatException('Brak lub nieprawidłowe pole "$key".');
    }
    return value;
  }

  static String? _readNullableString(Map<String, dynamic> row, String key) {
    final value = row[key];
    return value is String ? value : null;
  }

  static bool _readBool(Map<String, dynamic> row, String key) =>
      row[key] == true;

  static int _readInt(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is int) return value;
    final parsed = int.tryParse('$value');
    if (parsed == null) {
      throw BackupFormatException('Nieprawidłowa liczba w polu "$key".');
    }
    return parsed;
  }

  static int? _readNullableInt(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  static DateTime _readDate(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw BackupFormatException('Nieprawidłowa data w polu "$key".');
  }

  static Map<String, Object?> _songToJson(Song row) => {
    'id': row.id,
    'title': row.title,
    'lyrics': row.lyrics,
    'bpm': row.bpm,
    'timeSignature': row.timeSignature,
    'createdAt': row.createdAt.toIso8601String(),
    'updatedAt': row.updatedAt.toIso8601String(),
  };

  static Map<String, Object?> _chordSetToJson(ChordSet row) => {
    'songId': row.songId,
    'key': row.key,
    'capo': row.capo,
    'chords': row.chords,
    'isDefault': row.isDefault,
    'defaultProfileIds': row.defaultProfileIds,
    // Null for legacy rows; the import side keeps it NULL (legacy fallback).
    'visibleProfileIds': row.visibleProfileIds,
  };

  static Map<String, Object?> _profileToJson(MusicianProfile row) => {
    'profileId': row.profileId,
    'role': row.role,
    'name': row.name,
    'createdAt': row.createdAt.toIso8601String(),
  };

  static Map<String, Object?> _noteToJson(MusicianNote row) => {
    'songId': row.songId,
    'profileId': row.profileId,
    'note': row.note,
    'updatedAt': row.updatedAt.toIso8601String(),
  };
}