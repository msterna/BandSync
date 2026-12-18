import 'package:shared_preferences/shared_preferences.dart';

/// Persists session tokens issued by BandSync master servers in
/// SharedPreferences. Tokens are keyed by `host:port` of the server, so a
/// client that already authenticated once reconnects without re-entering the
/// session password. The session password itself is remembered alongside the
/// token (same key scheme), so a master that restarted and lost its issued
/// tokens can still be reached without any user action.
abstract final class NetworkTokenStore {
  static String _tokenKey(String host, int port) =>
      'bandsync_token_${host}_$port';

  static String _passwordKey(String host, int port) =>
      'bandsync_password_${host}_$port';

  static Future<String?> getServerToken({
    required String host,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey(host, port));
  }

  static Future<void> saveServerToken({
    required String host,
    required int port,
    required String token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey(host, port), token);
  }

  static Future<void> clearServerToken({
    required String host,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey(host, port));
  }

  /// The session password last used successfully for this master, or `null`
  /// when none was remembered yet.
  static Future<String?> getServerPassword({
    required String host,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_passwordKey(host, port));
  }

  static Future<void> saveServerPassword({
    required String host,
    required int port,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_passwordKey(host, port), password);
  }

  static Future<void> clearServerPassword({
    required String host,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_passwordKey(host, port));
  }
}