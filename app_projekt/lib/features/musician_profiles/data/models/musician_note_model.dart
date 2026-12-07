/// A note written by a musician profile for a given song.
///
/// `profileName` / `profileRole` are populated when the note is joined with
/// the profile (used for the "other band members" preview).
class MusicianNoteModel {
  final String songId;
  final String profileId;
  final String note;
  final DateTime updatedAt;
  final String? profileName;
  final String? profileRole;

  MusicianNoteModel({
    required this.songId,
    required this.profileId,
    required this.note,
    required this.updatedAt,
    this.profileName,
    this.profileRole,
  });

  MusicianNoteModel copyWith({
    String? songId,
    String? profileId,
    String? note,
    DateTime? updatedAt,
    String? profileName,
    String? profileRole,
  }) {
    return MusicianNoteModel(
      songId: songId ?? this.songId,
      profileId: profileId ?? this.profileId,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
      profileName: profileName ?? this.profileName,
      profileRole: profileRole ?? this.profileRole,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is MusicianNoteModel &&
        other.songId == songId &&
        other.profileId == profileId &&
        other.note == note &&
        other.updatedAt == updatedAt &&
        other.profileName == profileName &&
        other.profileRole == profileRole;
  }

  @override
  int get hashCode {
    return Object.hash(
      songId,
      profileId,
      note,
      updatedAt,
      profileName,
      profileRole,
    );
  }

  @override
  String toString() {
    return 'MusicianNoteModel(songId: $songId, profileId: $profileId, '
        'note: $note, updatedAt: $updatedAt, profileName: $profileName)';
  }
}
