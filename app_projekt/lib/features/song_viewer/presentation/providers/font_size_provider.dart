import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The five lyric font-size modes (spec: section 3).
enum SongFontSizeMode { auto, small, medium, large, veryLarge }

extension SongFontSizeModeLabel on SongFontSizeMode {
  /// Polish display label.
  String get label => switch (this) {
    SongFontSizeMode.auto => 'Auto',
    SongFontSizeMode.small => 'Mała',
    SongFontSizeMode.medium => 'Średnia',
    SongFontSizeMode.large => 'Duża',
    SongFontSizeMode.veryLarge => 'Bardzo duża',
  };

  /// Fixed size in logical pixels; `null` for the adaptive AUTO mode.
  double? get fixedSize => switch (this) {
    SongFontSizeMode.auto => null,
    SongFontSizeMode.small => 14,
    SongFontSizeMode.medium => 18,
    SongFontSizeMode.large => 24,
    SongFontSizeMode.veryLarge => 32,
  };
}

SongFontSizeMode songFontSizeModeFromName(String? name) {
  return SongFontSizeMode.values.firstWhere(
    (mode) => mode.name == name,
    orElse: () => SongFontSizeMode.medium,
  );
}

/// Persisted current font-size mode (shared by all viewer layouts).
class SongFontSizeModeNotifier extends AsyncNotifier<SongFontSizeMode> {
  static const String _key = 'song_font_size_mode';

  @override
  Future<SongFontSizeMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    return songFontSizeModeFromName(prefs.getString(_key));
  }

  Future<void> setMode(SongFontSizeMode mode) async {
    state = const AsyncLoading();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
    state = AsyncValue.data(mode);
  }
}

final songFontSizeModeProvider =
    AsyncNotifierProvider<SongFontSizeModeNotifier, SongFontSizeMode>(
      SongFontSizeModeNotifier.new,
    );
