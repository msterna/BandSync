import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/features/musician_profiles/domain/entities/musician_profile_entity.dart';
import 'package:app_projekt/features/musician_profiles/domain/use_cases/musician_profile_use_cases.dart';

/// Exposes the currently active musician profile, loaded from shared
/// preferences and the database. Watches the profile revision so it refetches
/// after every mutation (select/create/edit/delete and network profile
/// merges), keeping the app bar title and profile-scoped views in sync.
final activeMusicianProfileProvider = FutureProvider<MusicianProfileEntity?>((
  ref,
) {
  ref.watch(musicianProfilesRevisionProvider);
  final useCases = ref.watch(musicianProfileUseCasesProvider);
  return useCases.getActiveProfile();
});

/// Revision bumped after every profile mutation (select/create/edit/delete)
/// so [allMusicianProfilesProvider] refetches the list.
class MusicianProfilesRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final musicianProfilesRevisionProvider =
    NotifierProvider<MusicianProfilesRevisionNotifier, int>(
      MusicianProfilesRevisionNotifier.new,
    );

/// All musician profiles; refetched after every profile mutation.
final allMusicianProfilesProvider = FutureProvider<
  List<MusicianProfileEntity>
>((ref) {
  ref.watch(musicianProfilesRevisionProvider);
  final useCases = ref.watch(musicianProfileUseCasesProvider);
  return useCases.getAllProfiles();
});
