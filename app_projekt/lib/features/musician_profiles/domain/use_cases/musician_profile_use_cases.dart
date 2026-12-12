import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/data/repositories/musician_profile_repository.dart';

final musicianProfileUseCasesProvider = Provider<MusicianProfileUseCases>(
  (ref) => MusicianProfileUseCases(
    repository: ref.read(musicianProfileRepositoryProvider),
  ),
);

class MusicianProfileUseCases {
  final MusicianProfileRepository repository;

  MusicianProfileUseCases({required this.repository});

  Future<List<MusicianProfileEntity>> getAllProfiles() {
    return repository.getAllProfiles();
  }

  Future<MusicianProfileEntity> createProfile(MusicianProfileEntity profile) {
    return repository.createProfile(profile);
  }

  Future<MusicianProfileEntity> updateProfile(MusicianProfileEntity profile) {
    return repository.updateProfile(profile);
  }

  Future<void> deleteProfile(String profileId) {
    return repository.deleteProfile(profileId);
  }

  Future<MusicianProfileEntity?> getActiveProfile() {
    return repository.getActiveProfile();
  }

  Future<void> setActiveProfile(String profileId) {
    return repository.setActiveProfile(profileId);
  }

  Future<void> clearActiveProfile() {
    return repository.clearActiveProfile();
  }

  /// Re-links the per-profile local settings (view flags, transpositions)
  /// of [sourceProfileId] to [targetProfileId] after a profile merge.
  Future<void> relinkProfilePrefs(
    String sourceProfileId,
    String targetProfileId,
  ) {
    return repository.relinkProfilePrefs(sourceProfileId, targetProfileId);
  }
}
