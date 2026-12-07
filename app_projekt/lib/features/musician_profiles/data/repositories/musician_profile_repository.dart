import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/core/database/app_database.dart';
import 'package:app_projekt/core/database/database_provider.dart';

final musicianProfileRepositoryProvider = Provider<MusicianProfileRepository>(
  (ref) =>
      MusicianProfileRepositoryImpl(database: ref.read(appDatabaseProvider)),
);

abstract class MusicianProfileRepository {
  Future<List<MusicianProfileEntity>> getAllProfiles();
  Future<MusicianProfileEntity> createProfile(MusicianProfileEntity profile);
  Future<MusicianProfileEntity> updateProfile(MusicianProfileEntity profile);
  Future<void> deleteProfile(String profileId);
  Future<MusicianProfileEntity?> getActiveProfile();
  Future<void> setActiveProfile(String profileId);
  Future<void> clearActiveProfile();
}

class MusicianProfileRepositoryImpl implements MusicianProfileRepository {
  static const String _activeProfileKey = 'active_profile_id';

  final AppDatabase database;

  MusicianProfileRepositoryImpl({required this.database});

  @override
  Future<List<MusicianProfileEntity>> getAllProfiles() async {
    final profiles = await database.select(database.musicianProfiles).get();
    return profiles.map((profile) {
      return MusicianProfileEntity(
        profileId: profile.profileId,
        role: profile.role,
        name: profile.name,
        createdAt: profile.createdAt,
      );
    }).toList();
  }

  @override
  Future<MusicianProfileEntity> createProfile(
    MusicianProfileEntity profile,
  ) async {
    final newProfile = profile.copyWith(createdAt: DateTime.now());
    await database
        .into(database.musicianProfiles)
        .insert(
          MusicianProfilesCompanion(
            profileId: Value(newProfile.profileId),
            role: Value(newProfile.role),
            name: Value(newProfile.name),
            createdAt: Value(newProfile.createdAt),
          ),
        );
    return newProfile;
  }

  @override
  Future<MusicianProfileEntity> updateProfile(
    MusicianProfileEntity profile,
  ) async {
    await database
        .update(database.musicianProfiles)
        .replace(
          MusicianProfilesCompanion(
            profileId: Value(profile.profileId),
            role: Value(profile.role),
            name: Value(profile.name),
            createdAt: Value(profile.createdAt),
          ),
        );
    return profile;
  }

  @override
  Future<void> deleteProfile(String profileId) async {
    await database.transaction(() async {
      // Notes written for this profile must be removed together with it.
      await (database.delete(
        database.musicianNotes,
      )..where((n) => n.profileId.equals(profileId))).go();
      await (database.delete(
        database.musicianProfiles,
      )..where((p) => p.profileId.equals(profileId))).go();
    });

    // Drop the stored pointer when the deleted profile was the active one.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_activeProfileKey) == profileId) {
      await prefs.remove(_activeProfileKey);
    }
  }

  @override
  Future<MusicianProfileEntity?> getActiveProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final activeProfileId = prefs.getString(_activeProfileKey);

    if (activeProfileId == null) {
      return null;
    }

    final profile = await (database.select(
      database.musicianProfiles,
    )..where((p) => p.profileId.equals(activeProfileId))).getSingleOrNull();

    if (profile == null) {
      return null;
    }

    return MusicianProfileEntity(
      profileId: profile.profileId,
      role: profile.role,
      name: profile.name,
      createdAt: profile.createdAt,
    );
  }

  @override
  Future<void> setActiveProfile(String profileId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeProfileKey, profileId);
  }

  @override
  Future<void> clearActiveProfile() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeProfileKey);
  }
}
