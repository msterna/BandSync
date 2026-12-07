import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/musician_profiles/data/providers/musician_profile_provider.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/use_cases/musician_profile_use_cases.dart';

final profileSelectionViewModelProvider =
    NotifierProvider<ProfileSelectionViewModel, ProfileSelectionState>(
      ProfileSelectionViewModel.new,
    );

class ProfileSelectionViewModel extends Notifier<ProfileSelectionState> {
  @override
  ProfileSelectionState build() {
    return ProfileSelectionState(
      profiles: const [],
      activeProfile: null,
      isLoading: true,
      error: null,
    );
  }

  Future<void> initialize({required WidgetRef ref}) async {
    // Initial load of all profiles (and the active one) when the screen opens.
    await loadProfiles(ref: ref);
  }

  Future<void> loadProfiles({required WidgetRef ref}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final useCases = ref.read(musicianProfileUseCasesProvider);

      final profiles = await useCases.getAllProfiles();
      final activeProfile = await useCases.getActiveProfile();
      state = state.copyWith(
        profiles: profiles,
        activeProfile: activeProfile,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> setActiveProfile(
    String profileId, {
    required WidgetRef ref,
  }) async {
    try {
      final useCases = ref.read(musicianProfileUseCasesProvider);
      await useCases.setActiveProfile(profileId);
      ref.invalidate(activeMusicianProfileProvider);
      ref.read(musicianProfilesRevisionProvider.notifier).bump();

      MusicianProfileEntity? profile;
      for (final candidate in state.profiles) {
        if (candidate.profileId == profileId) {
          profile = candidate;
          break;
        }
      }
      state = state.copyWith(
        activeProfile: profile,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Creates a profile, adds it to the list and makes it the active one.
  /// Returns `true` when the profile was created successfully.
  Future<bool> createProfile(
    String role,
    String name, {
    required WidgetRef ref,
  }) async {
    try {
      final useCases = ref.read(musicianProfileUseCasesProvider);
      final newProfile = MusicianProfileEntity.newProfile(
        role: role,
        name: name,
      );
      final createdProfile = await useCases.createProfile(newProfile);

      // Add to list and mark it as active.
      state = state.copyWith(
        profiles: [...state.profiles, createdProfile],
        activeProfile: createdProfile,
        isLoading: false,
        clearError: true,
      );

      await useCases.setActiveProfile(createdProfile.profileId);
      ref.invalidate(activeMusicianProfileProvider);
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Edits a profile (name and/or role) and refreshes the list.
  /// Returns `true` when the profile was saved successfully.
  Future<bool> updateProfile(
    MusicianProfileEntity profile, {
    required WidgetRef ref,
  }) async {
    try {
      final useCases = ref.read(musicianProfileUseCasesProvider);
      final saved = await useCases.updateProfile(profile);

      state = state.copyWith(
        profiles: state.profiles
            .map((p) => p.profileId == saved.profileId ? saved : p)
            .toList(),
        activeProfile: state.activeProfile?.profileId == saved.profileId
            ? saved
            : state.activeProfile,
        isLoading: false,
        clearError: true,
      );
      // The active profile name is shown on the home screen app bar.
      ref.invalidate(activeMusicianProfileProvider);
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Deletes a profile. When the deleted profile was the active one, the
  /// first remaining profile becomes active (or the active pointer is cleared
  /// when no profiles are left). Returns `true` on success.
  Future<bool> deleteProfile(String profileId, {required WidgetRef ref}) async {
    try {
      final useCases = ref.read(musicianProfileUseCasesProvider);
      await useCases.deleteProfile(profileId);

      final wasActive = state.activeProfile?.profileId == profileId;
      final remaining = state.profiles
          .where((p) => p.profileId != profileId)
          .toList();

      state = ProfileSelectionState(
        profiles: remaining,
        activeProfile: wasActive ? null : state.activeProfile,
        isLoading: false,
        error: state.error,
      );

      if (wasActive) {
        if (remaining.isEmpty) {
          // Nothing left: clear the pointer, the screen shows the empty state.
          await useCases.clearActiveProfile();
        } else {
          // Switch to another existing profile.
          await useCases.setActiveProfile(remaining.first.profileId);
          state = state.copyWith(activeProfile: remaining.first);
        }
        ref.invalidate(activeMusicianProfileProvider);
      }
      ref.read(musicianProfilesRevisionProvider.notifier).bump();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }
}

class ProfileSelectionState {
  final List<MusicianProfileEntity> profiles;
  final MusicianProfileEntity? activeProfile;
  final bool isLoading;
  final String? error;

  const ProfileSelectionState({
    required this.profiles,
    this.activeProfile,
    required this.isLoading,
    this.error,
  });

  ProfileSelectionState copyWith({
    List<MusicianProfileEntity>? profiles,
    MusicianProfileEntity? activeProfile,
    bool? isLoading,
    String? error,
    bool clearActiveProfile = false,
    bool clearError = false,
  }) {
    return ProfileSelectionState(
      profiles: profiles ?? this.profiles,
      activeProfile: clearActiveProfile
          ? null
          : (activeProfile ?? this.activeProfile),
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
