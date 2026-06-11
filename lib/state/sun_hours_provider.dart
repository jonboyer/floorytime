import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import '../models/sun_sim_settings.dart';
import '../models/wall.dart';
import '../utils/geometry_utils.dart';
import '../utils/solar_calculator.dart';
import 'derived_floor_provider.dart';
import 'floor_plan_provider.dart';
import 'sun_sim_provider.dart';

/// Maps room ID → hours of direct sunlight on the currently selected date.
///
/// Recomputes only when the floor layout, sun settings, or date (day) change.
/// Time-of-day changes during animation do NOT trigger a recomputation.
final sunHoursProvider = Provider<Map<String, double>>((ref) {
  final isActive = ref.watch(sunSimProvider.select((s) => s.isActive));
  if (!isActive) return const {};

  final derived = ref.watch(derivedFloorProvider);
  final settings = ref.watch(floorPlanProvider.select((p) => p.sunSimSettings));

  // Watch only the calendar date portion — not the time.
  final date = ref.watch(sunSimProvider.select((s) {
    final dt = s.dateTime;
    return DateTime(dt.year, dt.month, dt.day);
  }));

  final roomIds = derived.floor.rooms.map((r) => r.id).toList();
  return _cache.get(roomIds, derived.walls, settings, date);
});

// ── Cache ─────────────────────────────────────────────────────────────────────

final _cache = _SunHoursCache();

class _SunHoursCache {
  static const _maxSize = 8;

  // Insertion-ordered map acts as a simple LRU eviction queue.
  final _entries = <_CacheKey, Map<String, double>>{};

  Map<String, double> get(
    List<String> roomIds,
    List<Wall> walls,
    SunSimSettings settings,
    DateTime date,
  ) {
    final key = _CacheKey(
      latitude: settings.latitude,
      northAngleDeg: settings.northAngleDeg,
      date: date,
      wallsHash: _wallsHash(walls),
    );

    final cached = _entries[key];
    if (cached != null) {
      // Move to end (most recently used).
      _entries.remove(key);
      _entries[key] = cached;
      return cached;
    }

    // Evict oldest entry when full.
    if (_entries.length >= _maxSize) {
      _entries.remove(_entries.keys.first);
    }

    final result = _computeSunHours(roomIds, walls, settings, date);
    _entries[key] = result;
    return result;
  }

  /// A cheap structural hash of the walls list. Changes whenever rooms are
  /// added, removed, or resized (wall IDs encode room geometry).
  static int _wallsHash(List<Wall> walls) => Object.hashAll(walls.map((w) => w.id));
}

class _CacheKey {
  final double latitude;
  final double northAngleDeg;
  final DateTime date;
  final int wallsHash;

  const _CacheKey({
    required this.latitude,
    required this.northAngleDeg,
    required this.date,
    required this.wallsHash,
  });

  @override
  bool operator ==(Object other) =>
      other is _CacheKey &&
      latitude == other.latitude &&
      northAngleDeg == other.northAngleDeg &&
      date == other.date &&
      wallsHash == other.wallsHash;

  @override
  int get hashCode => Object.hash(latitude, northAngleDeg, date, wallsHash);
}

// ── Computation ───────────────────────────────────────────────────────────────

Map<String, double> _computeSunHours(
  List<String> roomIds,
  List<Wall> walls,
  SunSimSettings settings,
  DateTime date,
) {
  final hours = {for (final id in roomIds) id: 0.0};

  // Sample every 10 minutes from 05:00 to 21:00.
  for (var minuteOfDay = 5 * 60; minuteOfDay <= 21 * 60; minuteOfDay += 10) {
    final sampleDt = DateTime(
        date.year, date.month, date.day, minuteOfDay ~/ 60, minuteOfDay % 60);
    final solar = SolarCalculator.calculate(settings.latitude, sampleDt);
    if (!solar.isAboveHorizon) continue;

    final (:dx, :dy) =
        SolarCalculator.sunDirection(solar.azimuthDeg, settings.northAngleDeg);
    final illuminated = <String>{};

    for (final wall in walls) {
      if (!wall.isExternal) continue;
      final basis = GeometryUtils.wallBasis(wall.segment);
      if (basis == null) continue;

      final sign = GeometryUtils.wallOutwardSign(wall, basis);
      final dot = (sign * basis.pdx) * dx + (sign * basis.pdy) * dy;
      if (dot <= 0) continue;

      final hasOpening = wall.windows.isNotEmpty ||
          wall.doors.any((d) => d.type == DoorType.sliding);
      if (!hasOpening) continue;

      final roomId = wall.roomIds.firstOrNull;
      if (roomId == null) {
        if (kDebugMode) {
          debugPrint(
            'sun_hours_provider: external wall ${wall.id} has openings '
            'but empty roomIds — sun-hours contribution lost.',
          );
        }
        continue;
      }
      if (!hours.containsKey(roomId)) {
        if (kDebugMode) {
          debugPrint(
            'sun_hours_provider: external wall ${wall.id} references '
            'room $roomId which is not on this floor — skipped.',
          );
        }
        continue;
      }
      illuminated.add(roomId);
    }

    for (final id in illuminated) {
      hours[id] = (hours[id] ?? 0) + 10.0 / 60.0;
    }
  }

  return hours;
}
