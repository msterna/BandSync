/// One band member's note for a song as aggregated by the master and shared
/// with every participant of the session (`team_notes` message).
///
/// `profileId` is null when the authoring device had no active profile at
/// the time of the update; `name` / `role` identify the author in the
/// read-only "Notatki zespołu" card.
class TeamNoteEntry {
  const TeamNoteEntry({
    this.profileId,
    required this.name,
    required this.role,
    required this.note,
  });

  final String? profileId;
  final String name;
  final String role;
  final String note;

  /// Decodes one entry from a `team_notes` payload row. Never throws on a
  /// malformed row (the data comes from other devices over the network): it
  /// returns `null` when the author's name is missing or not a string, and
  /// degrades every other field to its empty default.
  static TeamNoteEntry? tryFromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) return null;
    final profileId = json['profileId'];
    final role = json['role'];
    final note = json['note'];
    return TeamNoteEntry(
      profileId: (profileId is String && profileId.isNotEmpty) ? profileId : null,
      name: name.trim(),
      role: (role is String) ? role.trim() : '',
      note: (note is String) ? note : '',
    );
  }

  Map<String, dynamic> toJson() => {
    'profileId': ?profileId,
    'name': name,
    'role': role,
    'note': note,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is TeamNoteEntry &&
        other.profileId == profileId &&
        other.name == name &&
        other.role == role &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(profileId, name, role, note);

  @override
  String toString() => 'TeamNoteEntry(profileId: $profileId, name: $name, '
      'role: $role, note: $note)';
}
