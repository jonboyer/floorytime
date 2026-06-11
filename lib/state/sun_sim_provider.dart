import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SunSimState {
  final bool isActive;
  final bool isPlaying;
  final DateTime dateTime;

  /// Non-null only while the compass rose is being dragged. Used so the canvas
  /// sun-direction overlay updates live without committing an undo entry per frame.
  final double? northAngleLive;

  SunSimState({
    this.isActive = false,
    this.isPlaying = false,
    DateTime? dateTime,
    this.northAngleLive,
  }) : dateTime = dateTime ?? _defaultDateTime();

  static DateTime _defaultDateTime() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 12, 0);
  }

  SunSimState copyWith({
    bool? isActive,
    bool? isPlaying,
    DateTime? dateTime,
    double? northAngleLive,
    bool clearNorthAngleLive = false,
  }) =>
      SunSimState(
        isActive: isActive ?? this.isActive,
        isPlaying: isPlaying ?? this.isPlaying,
        dateTime: dateTime ?? this.dateTime,
        northAngleLive:
            clearNorthAngleLive ? null : (northAngleLive ?? this.northAngleLive),
      );
}

final sunSimProvider =
    StateNotifierProvider<SunSimNotifier, SunSimState>((ref) => SunSimNotifier());

class SunSimNotifier extends StateNotifier<SunSimState> {
  SunSimNotifier() : super(SunSimState());

  Timer? _playTimer;

  static const _playStart = 5;   // 05:00
  static const _playEnd   = 21;  // 21:00

  void toggle() {
    if (state.isPlaying) _stopPlay();
    state = state.copyWith(isActive: !state.isActive, isPlaying: false);
  }

  void setDateTime(DateTime dt) => state = state.copyWith(dateTime: dt);

  void setDate(DateTime date) => state = state.copyWith(
        dateTime: DateTime(
          date.year, date.month, date.day,
          state.dateTime.hour, state.dateTime.minute,
        ),
      );

  void setHour(double hour) {
    final h = hour.floor().clamp(0, 23);
    final m = ((hour - hour.floor()) * 60).round().clamp(0, 59);
    final dt = state.dateTime;
    state = state.copyWith(dateTime: DateTime(dt.year, dt.month, dt.day, h, m));
  }

  void togglePlay() {
    if (state.isPlaying) {
      _stopPlay();
    } else {
      _startPlay();
    }
  }

  void _startPlay() {
    final dt = state.dateTime;
    // Rewind to 5:00 if the slider is at or past the play end time.
    final startDt = dt.hour >= _playEnd
        ? DateTime(dt.year, dt.month, dt.day, _playStart, 0)
        : dt;
    state = state.copyWith(isPlaying: true, dateTime: startDt);
    // ~60 fps; each tick advances 1 simulated minute → ×60 playback speed.
    _playTimer = Timer.periodic(const Duration(milliseconds: 17), (_) => _tick());
  }

  void _stopPlay() {
    _playTimer?.cancel();
    _playTimer = null;
    state = state.copyWith(isPlaying: false);
  }

  void _tick() {
    final dt = state.dateTime;
    final endDt = DateTime(dt.year, dt.month, dt.day, _playEnd, 0);
    final next = dt.add(const Duration(minutes: 1));
    if (!next.isBefore(endDt)) {
      _playTimer?.cancel();
      _playTimer = null;
      state = state.copyWith(isPlaying: false, dateTime: endDt);
    } else {
      state = state.copyWith(dateTime: next);
    }
  }

  void setNorthAngleLive(double angle) =>
      state = state.copyWith(northAngleLive: angle);

  void clearNorthAngleLive() =>
      state = state.copyWith(clearNorthAngleLive: true);

  @override
  void dispose() {
    _playTimer?.cancel();
    super.dispose();
  }
}
