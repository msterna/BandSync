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

  /// A song was edited while the session was already active and synced.
  /// Payload carries `song` (the `SyncSongBundle` of the song), `notes`
  /// (the musician notes for that song), `originClientId` (the device that
  /// edited it) and `originProfileId` (its active profile at edit time).
  /// Sent by the editing device and relayed by the master to every other
  /// client, which applies the package in one transaction without conflict
  /// checking — keeping its own active-profile note when `originProfileId`
  /// differs.
  static const String liveSongUpsert = 'live_song_upsert';

  /// Songs were deleted while the session was already active and synced.
  /// Payload carries `songIds` (the deleted ids) and `originClientId` (the
  /// device that deleted them). Sent by the deleting device and relayed by
  /// the master to every other client, which deletes the songs cascade-style
  /// and prunes the ids from its recently-opened list.
  static const String liveSongDelete = 'live_song_delete';

  /// Client -> server: request a full-database sync payload.
  static const String syncRequest = 'sync_request';

  /// Server -> client: sync payload (placeholder until full SQL sync lands).
  static const String syncPayload = 'sync_payload';

  /// Server -> client: the client's `sync_request` is waiting behind the
  /// client that currently holds the master's sync lock. Payload carries
  /// `queuePosition` (1-based) and `activeDeviceName` so the client UI can
  /// render "Oczekiwanie na zakończenie synchronizacji urządzenia: …" with
  /// the active device's name.
  static const String syncQueued = 'sync_queued';

  /// Client -> server: the sync round is approved on the client side — the
  /// client merged the master's snapshot (after resolving any conflicts on
  /// its decision screen, or straight away when nothing conflicted). The
  /// master persists the agreed state, broadcasts the updated snapshot to
  /// the remaining clients, releases the sync lock and starts the next
  /// client in the FIFO queue. Payload carries the echoed `requestId` and
  /// optional `resolutions` (per-conflict 3-layer decisions).
  static const String syncAck = 'sync_ack';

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

  /// Client -> server: keep-alive probe sent periodically while the session
  /// is active; lets both sides notice a socket the OS closed during sleep.
  static const String ping = 'ping';

  /// Server -> client: answer to [ping]; also refreshes the master's
  /// `lastSeen` timestamp of the client.
  static const String pong = 'pong';

  /// Client -> server: this participant's note for a song changed (or the
  /// participant joined / the live song switched). Payload carries `songId`,
  /// `profileId` (when the device has an active profile), `name`, `role`
  /// and the note text (empty string = the note was removed). The master
  /// aggregates one entry per author and re-broadcasts [teamNotes].
  static const String noteUpdate = 'note_update';

  /// Server -> client: the master's aggregated notes of every connected
  /// participant for one song (`songId`, `notes` — a list of `{profileId,
  /// name, role, note}` entries). Sent whenever the aggregation changes: a
  /// `note_update` arrives, a participant joins or leaves, or the live song
  /// switches. Read-only for the recipients — a device edits only its own
  /// note on the `NOTATKI` card.
  static const String teamNotes = 'team_notes';
}

/// mDNS service type advertised by masters and scanned by clients.
const String bandsyncServiceType = '_bandsync._tcp';

/// How long a BandSync session survives without any contact before it is
/// considered lost: the master drops client sessions silent for longer than
/// this, and a client whose connection broke keeps auto-reconnecting for at
/// most this long (counted from the last contact with the master) before it
/// gives up and reports the loss. A single threshold on both sides, so a
/// client that wakes up inside the window can always re-authenticate with its
/// stored token while the master still remembers the session.
const Duration connectionGraceTimeout = Duration(minutes: 15);

/// Client-side keep-alive cycle: while connected, the client sends a `ping`
/// this often; the master answers with `pong`.
const Duration heartbeatInterval = Duration(seconds: 15);

/// Auto-reconnect retry cycle used by the client between connection attempts
/// after an unexpected break (fixed interval, within the 2-5 s range).
const Duration reconnectRetryInterval = Duration(seconds: 3);

/// How often the master sweeps its client list for sessions silent longer
/// than [connectionGraceTimeout].
const Duration staleClientSweepInterval = Duration(minutes: 1);

/// How long the client waits for a `pong` when verifying on wake-up that the
/// socket survived the sleep; silence longer than this means the OS closed
/// it, so auto-reconnect takes over.
const Duration resumePongTimeout = Duration(seconds: 5);

/// Safety fuse of the master's sync lock: while one client holds the lock
/// (verifying / resolving conflicts on its decision screen), the master waits
/// at most this long for its approval (`sync_ack`). After the fuse the lock
/// is released and the next client of the FIFO queue starts, so a client
/// that never answers (closed the app, left the conflict screen) can never
/// stall the whole queue.
const Duration syncLockIdleTimeout = Duration(minutes: 3);

/// How long the client waits for its `sync_request` to be answered while it
/// may be queued behind other clients (each of them may hold the lock for up
/// to [syncLockIdleTimeout]): comfortably longer than the fuse so the queue
/// always gets a chance to move.
const Duration syncRequestTimeout = Duration(minutes: 10);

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