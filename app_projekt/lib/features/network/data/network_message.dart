import 'dart:convert';

/// JSON message types exchanged over the BandSync WebSocket protocol.
abstract final class NetworkMessageType {
  /// Client -> server: authenticate with a password or a stored token and
  /// announce the device name / role.
  static const String authRequest = 'auth_request';

  /// Server -> client: authentication result, optionally carrying a session
  /// token to store for password-less reconnects.
  static const String authResponse = 'auth_response';

  /// The song currently displayed live changed (`songId`).
  static const String liveSongChanged = 'live_song_changed';

  /// The slide index within the live song changed (`songId`, `slideIndex`).
  static const String liveSlideChanged = 'live_slide_changed';

  /// Client -> server: request a full-database sync payload.
  static const String syncRequest = 'sync_request';

  /// Server -> client: sync payload (placeholder until full SQL sync lands).
  static const String syncPayload = 'sync_payload';

  /// Server -> client: the master knows a musician profile with the same
  /// name and role (case-insensitive) as the client's active profile, but
  /// under a different `profileId`. Payload carries `matchedProfileId`,
  /// `name` and `role` so the client can offer to merge into it.
  static const String profileMatch = 'profile_match';

  /// Server -> client: the profile-matching verdict when no master profile
  /// matched the client's active profile (different `profileId`). Sent
  /// exactly once per authenticated connection that announced a
  /// `profileId`, so the client can release its first sync without a
  /// timeout — the client must not upload its local (potentially duplicate)
  /// profile before this verdict or a `profile_match` arrives.
  static const String profileMatchClear = 'profile_match_clear';
}

/// mDNS service type advertised by masters and scanned by clients.
const String bandsyncServiceType = '_bandsync._tcp';

/// A single JSON message of the BandSync wire protocol: a [type] discriminator
/// plus a free-form [payload] map.
class NetworkMessage {
  const NetworkMessage({required this.type, this.payload = const {}});

  final String type;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => {'type': type, 'payload': payload};

  /// Decodes a raw WebSocket event into a [NetworkMessage], or returns
  /// `null` when the payload is not a well-formed BandSync message.
  static NetworkMessage? tryDecode(Object? raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final type = decoded['type'];
      if (type is! String) return null;
      final payload = decoded['payload'];
      return NetworkMessage(
        type: type,
        payload: payload is Map
            ? Map<String, dynamic>.from(payload)
            : const <String, dynamic>{},
      );
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'NetworkMessage($type, $payload)';
}