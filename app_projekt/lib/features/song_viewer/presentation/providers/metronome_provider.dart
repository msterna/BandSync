import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Visual metronome state: whether the metronome is running, the current
/// tempo in BPM and the current beat within the measure.
class MetronomeState {
  final bool isRunning;
  final int bpm;

  /// Current beat within the measure (0 is the first downbeat).
  final int beatIndex;

  const MetronomeState({
    this.isRunning = false,
    this.bpm = 120,
    this.beatIndex = 0,
  });

  MetronomeState copyWith({bool? isRunning, int? bpm, int? beatIndex}) {
    return MetronomeState(
      isRunning: isRunning ?? this.isRunning,
      bpm: bpm ?? this.bpm,
      beatIndex: beatIndex ?? this.beatIndex,
    );
  }
}

/// Drives the visual metronome for a single song: keeps the running flag,
/// the tempo and the beat counter, and owns the per-song auto-start
/// preference stored in SharedPreferences (`drummer_auto_start_$songId`).
///
/// One instance is created per opened song (family provider), so the timer
/// is tied to the song being viewed.
class MetronomeNotifier extends Notifier<MetronomeState> {
  final String songId;
  Timer? _timer;

  MetronomeNotifier(this.songId);

  @override
  MetronomeState build() {
    ref.onDispose(_cancelTimer);
    return const MetronomeState();
  }

  /// Number of beats in a measure; derived from the first `n/m` group of
  /// the time signature (e.g. `4/4` -> 4), defaulting to 4.
  int beatsPerMeasure(String timeSignature) {
    final match = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(timeSignature);
    if (match == null) return 4;
    final beats = int.tryParse(match.group(1) ?? '');
    return (beats == null || beats < 1) ? 4 : beats;
  }

  /// Starts ticking; always starts on the downbeat.
  void start(String timeSignature) {
    _cancelTimer();
    state = state.copyWith(isRunning: true, beatIndex: 0);
    final period = Duration(milliseconds: (60000 / state.bpm).round());
    final beats = beatsPerMeasure(timeSignature);

    _timer = Timer.periodic(period, (_) {
      state = state.copyWith(beatIndex: (state.beatIndex + 1) % beats);
    });
  }

  void stop() {
    _cancelTimer();
    state = state.copyWith(isRunning: false, beatIndex: 0);
  }

  void toggle(String timeSignature) {
    if (state.isRunning) {
      stop();
    } else {
      start(timeSignature);
    }
  }

  /// Adjusts the tempo by [delta] BPM (clamped to 20–300); a running
  /// metronome immediately switches to the new interval.
  void adjustBpm(String timeSignature, int delta) {
    final bpm = (state.bpm + delta).clamp(20, 300);
    state = state.copyWith(bpm: bpm);
    if (state.isRunning) {
      start(timeSignature);
    }
  }

  /// Sets the tempo explicitly (clamped to 20–300).
  void setBpm(String timeSignature, int bpm) {
    state = state.copyWith(bpm: bpm.clamp(20, 300));
    if (state.isRunning) {
      start(timeSignature);
    }
  }

  /// Seeds the tempo from the song and starts the metronome automatically,
  /// but only when the per-song auto-start preference is enabled.
  Future<void> startIfAutoEnabled(String timeSignature, int? songBpm) async {
    if (songBpm != null && state.bpm == 120) {
      state = state.copyWith(bpm: songBpm.clamp(20, 300));
    }
    if (await loadAutoStart()) {
      start(timeSignature);
    }
  }

  /// Reads the `drummer_auto_start_$songId` preference (default `false`).
  Future<bool> loadAutoStart() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('drummer_auto_start_$songId') ?? false;
  }

  Future<void> setAutoStart(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('drummer_auto_start_$songId', value);
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }
}

/// One auto-disposed [MetronomeNotifier] per song id.
final metronomeProvider = NotifierProvider.autoDispose
    .family<MetronomeNotifier, MetronomeState, String>(MetronomeNotifier.new);
