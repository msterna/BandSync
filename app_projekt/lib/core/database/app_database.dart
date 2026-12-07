import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

part 'app_database.g.dart';

// Define tables for the database
@DriftDatabase(
  tables: [
    Songs,
    AltTitles,
    ChordSets,
    SongTags,
    MusicianProfiles,
    MusicianNotes,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Accepts an optional [executor] so tests (and in-memory databases) can
  /// bypass the real on-disk SQLite file.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  static LazyDatabase _openConnection() {
    return LazyDatabase(() async {
      final dbFolder = await getApplicationDocumentsDirectory();
      final file = File('${dbFolder.path}/db.sqlite');
      return NativeDatabase(file);
    });
  }

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
      },
      onUpgrade: (migrator, from, to) async {
        if (from < 2) {
          // v2: tempo and time signature for the drummer view.
          await migrator.addColumn(songs, songs.bpm);
          await migrator.addColumn(songs, songs.timeSignature);
        }
        if (from < 3) {
          // v3: chord sets can be assigned as default for musician profiles.
          await migrator.addColumn(chordSets, chordSets.defaultProfileIds);
        }
      },
    );
  }
}

// Songs table
class Songs extends Table {
  // UUID as primary key
  TextColumn get id => text()();

  // Main title of the song
  TextColumn get title => text()();

  // Lyrics content (slides separated by ---)
  TextColumn get lyrics => text()();

  // Timestamp when created
  DateTimeColumn get createdAt => dateTime()();

  // Timestamp when last updated
  DateTimeColumn get updatedAt => dateTime()();

  // Tempo in beats per minute (optional)
  IntColumn get bpm => integer().nullable()();

  // Time signature, e.g. '4/4' (optional, defaults to 4/4)
  TextColumn get timeSignature =>
      text().nullable().withDefault(const Constant('4/4'))();

  @override
  Set<Column> get primaryKey => {id};
}

// Alternative titles for songs
class AltTitles extends Table {
  // Foreign key to Songs table
  TextColumn get songId => text().references(Songs, #id)();

  // Alternative title
  TextColumn get altTitle => text()();

  @override
  Set<Column> get primaryKey => {songId, altTitle};
}

// Chord sets for songs
class ChordSets extends Table {
  // Foreign key to Songs table
  TextColumn get songId => text().references(Songs, #id)();

  // Key signature (e.g., C, Dm, etc.)
  TextColumn get key => text()();

  // Capo position (0 = no capo)
  IntColumn get capo => integer()();

  // Chord content (preserving all whitespace)
  TextColumn get chords => text()();

  // Whether this is the default chord set
  BoolColumn get isDefault => boolean()();

  // JSON array of musician profile ids for which this chord set opens as
  // the default (e.g. ["uuid-gitara-1", "uuid-gitara-2"]).
  TextColumn get defaultProfileIds =>
      text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {songId, key, capo};
}

// Tags for songs
class SongTags extends Table {
  // Foreign key to Songs table
  TextColumn get songId => text().references(Songs, #id)();

  // Tag name
  TextColumn get tag => text()();

  @override
  Set<Column> get primaryKey => {songId, tag};
}

// Musician profiles
class MusicianProfiles extends Table {
  // UUID as primary key
  TextColumn get profileId => text()();

  // Role type (Wokalista, Instrumentalista)
  TextColumn get role => text()();

  // Profile name (e.g., "Gitara 1", "Pianino")
  TextColumn get name => text()();

  // Timestamp when created
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {profileId};
}

// Notes for musician profiles
class MusicianNotes extends Table {
  // Foreign key to Songs table
  TextColumn get songId => text().references(Songs, #id)();

  // Foreign key to MusicianProfiles table
  TextColumn get profileId => text().references(MusicianProfiles, #profileId)();

  // Note content
  TextColumn get note => text()();

  // Timestamp when last updated
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {songId, profileId};
}