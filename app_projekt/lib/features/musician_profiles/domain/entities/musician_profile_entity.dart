import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:uuid/uuid.dart';

part 'musician_profile_entity.freezed.dart';

@freezed
abstract class MusicianProfileEntity with _$MusicianProfileEntity {
  const MusicianProfileEntity._();

  const factory MusicianProfileEntity({
    required String profileId,
    required String role,
    required String name,
    required DateTime createdAt,
  }) = _MusicianProfileEntity;

  factory MusicianProfileEntity.newProfile({
    required String role,
    required String name,
  }) {
    return MusicianProfileEntity(
      profileId: const Uuid().v4(),
      role: role,
      name: name,
      createdAt: DateTime.now(),
    );
  }
}
