import 'dart:math';
import 'package:flutter/material.dart';

import '../models/enums.dart';
import '../models/room.dart';
import '../models/sun_sim_settings.dart';
import '../models/wall.dart';
import '../utils/geometry_utils.dart';
import '../utils/solar_calculator.dart';

/// Renders the floor illumination overlay when sunlight simulation is active.
///
/// Draws warm-yellow trapezoids on the floor for each window and sliding door
/// whose wall faces the sun, clipped to the owning room's bounds. Rooms that
/// receive no direct light get a slight shadow darkening.
class SunlightPainter extends CustomPainter {
  final List<Room> rooms;
  final List<Wall> walls;
  final SunSimSettings settings;
  final DateTime dateTime;
  final double zoom;
  final Offset panOffset;

  static const _lightFill = Color(0x44FFD54F);
  static const _shadowFill = Color(0x18000000);

  const SunlightPainter({
    required this.rooms,
    required this.walls,
    required this.settings,
    required this.dateTime,
    required this.zoom,
    required this.panOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final solar = SolarCalculator.calculate(settings.latitude, dateTime);
    if (!solar.isAboveHorizon) return;

    // Geometry is cached in mm-space keyed by rounded solar angles + config.
    // During animation the azimuth/altitude change ~0.25°/frame, so rounding
    // to 1° gives ~4 identical frames per entry — avoids redundant wall-loop
    // work and reduces GC pressure from repeated Offset/Path allocations.
    final geom = _geomCache.get(
      azimuthDeg: solar.azimuthDeg,
      altitudeDeg: solar.altitudeDeg,
      settings: settings,
      walls: walls,
      rooms: rooms,
    );

    final lightPaint = Paint()..color = _lightFill;

    for (final trap in geom.trapezoids) {
      final roomScreenRect = Rect.fromLTWH(
        trap.roomX * zoom + panOffset.dx,
        trap.roomY * zoom + panOffset.dy,
        trap.roomW * zoom,
        trap.roomH * zoom,
      );

      canvas.save();
      canvas.clipRect(roomScreenRect);

      for (final seg in trap.segments) {
        final v0 = _toScreen(seg.x0, seg.y0);
        final v1 = _toScreen(seg.x1, seg.y1);
        final v2 = _toScreen(seg.x2, seg.y2);
        final v3 = _toScreen(seg.x3, seg.y3);

        canvas.drawPath(
          Path()
            ..moveTo(v0.dx, v0.dy)
            ..lineTo(v1.dx, v1.dy)
            ..lineTo(v2.dx, v2.dy)
            ..lineTo(v3.dx, v3.dy)
            ..close(),
          lightPaint,
        );
      }

      canvas.restore();
    }

    // Slight shadow for rooms receiving no direct sunlight.
    final shadowPaint = Paint()..color = _shadowFill;
    for (final room in rooms) {
      if (geom.illuminatedRoomIds.contains(room.id)) continue;
      final b = room.bounds;
      canvas.drawRect(
        Rect.fromLTWH(
          b.x * zoom + panOffset.dx,
          b.y * zoom + panOffset.dy,
          b.width * zoom,
          b.height * zoom,
        ),
        shadowPaint,
      );
    }
  }

  Offset _toScreen(double mmX, double mmY) =>
      Offset(mmX * zoom + panOffset.dx, mmY * zoom + panOffset.dy);

  @override
  bool shouldRepaint(SunlightPainter old) =>
      old.settings.latitude != settings.latitude ||
      old.settings.northAngleDeg != settings.northAngleDeg ||
      old.settings.ceilingHeightMm != settings.ceilingHeightMm ||
      old.dateTime != dateTime ||
      old.zoom != zoom ||
      old.panOffset != panOffset ||
      !identical(old.rooms, rooms) ||
      !identical(old.walls, walls);
}

// ── Geometry cache ────────────────────────────────────────────────────────────

final _geomCache = _GeomCache();

class _GeomCache {
  static const _maxSize = 8;
  final _entries = <_GeomKey, _PaintGeom>{};

  _PaintGeom get({
    required double azimuthDeg,
    required double altitudeDeg,
    required SunSimSettings settings,
    required List<Wall> walls,
    required List<Room> rooms,
  }) {
    final key = _GeomKey(
      azimuthDeg1: azimuthDeg.round(),
      altitudeDeg1: altitudeDeg.round(),
      northAngleDeg: settings.northAngleDeg,
      ceilingHeightMm: settings.ceilingHeightMm,
      wallsHash: Object.hashAll(walls.map((w) => w.id)),
    );

    final cached = _entries[key];
    if (cached != null) {
      _entries.remove(key);
      _entries[key] = cached;
      return cached;
    }

    if (_entries.length >= _maxSize) _entries.remove(_entries.keys.first);

    final geom = _compute(
      azimuthDeg: azimuthDeg,
      altitudeDeg: altitudeDeg,
      settings: settings,
      walls: walls,
      rooms: rooms,
    );
    _entries[key] = geom;
    return geom;
  }
}

class _GeomKey {
  final int azimuthDeg1;
  final int altitudeDeg1;
  final double northAngleDeg;
  final double ceilingHeightMm;
  final int wallsHash;

  const _GeomKey({
    required this.azimuthDeg1,
    required this.altitudeDeg1,
    required this.northAngleDeg,
    required this.ceilingHeightMm,
    required this.wallsHash,
  });

  @override
  bool operator ==(Object other) =>
      other is _GeomKey &&
      azimuthDeg1 == other.azimuthDeg1 &&
      altitudeDeg1 == other.altitudeDeg1 &&
      northAngleDeg == other.northAngleDeg &&
      ceilingHeightMm == other.ceilingHeightMm &&
      wallsHash == other.wallsHash;

  @override
  int get hashCode => Object.hash(
      azimuthDeg1, altitudeDeg1, northAngleDeg, ceilingHeightMm, wallsHash);
}

// mm-space segment: four corner coordinates of one trapezoid.
class _Segment {
  final double x0, y0, x1, y1, x2, y2, x3, y3;
  const _Segment(this.x0, this.y0, this.x1, this.y1,
      this.x2, this.y2, this.x3, this.y3);
}

// All trapezoids for one room's illuminated wall.
class _RoomTrap {
  final double roomX, roomY, roomW, roomH;
  final List<_Segment> segments;
  const _RoomTrap(this.roomX, this.roomY, this.roomW, this.roomH, this.segments);
}

class _PaintGeom {
  final List<_RoomTrap> trapezoids;
  final Set<String> illuminatedRoomIds;
  const _PaintGeom(this.trapezoids, this.illuminatedRoomIds);
}

_PaintGeom _compute({
  required double azimuthDeg,
  required double altitudeDeg,
  required SunSimSettings settings,
  required List<Wall> walls,
  required List<Room> rooms,
}) {
  final (:dx, :dy) =
      SolarCalculator.sunDirection(azimuthDeg, settings.northAngleDeg);
  final lightDx = -dx;
  final lightDy = -dy;
  final tanAlpha = tan(altitudeDeg * pi / 180);

  final trapezoids = <_RoomTrap>[];
  final illuminatedRoomIds = <String>{};

  for (final wall in walls) {
    if (!wall.isExternal) continue;

    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) continue;

    final sign = GeometryUtils.wallOutwardSign(wall, basis);
    final normalDotSun = (sign * basis.pdx) * dx + (sign * basis.pdy) * dy;
    if (normalDotSun <= 0) continue;

    final openings = <({double pos, double width})>[
      for (final w in wall.windows) (pos: w.positionAlongWall, width: w.widthMm),
      for (final d in wall.doors)
        if (d.type == DoorType.sliding) (pos: d.positionAlongWall, width: d.widthMm),
    ];
    if (openings.isEmpty) continue;

    final room = rooms.where((r) => r.id == wall.roomIds.firstOrNull).firstOrNull;
    if (room == null) continue;

    final b = room.bounds;
    final diag = sqrt(b.width * b.width + b.height * b.height);
    final maxD = 3 * diag;
    final D = tanAlpha < 0.0875 ? maxD : min(settings.ceilingHeightMm / tanAlpha, maxD);

    final segments = <_Segment>[];
    for (final (:pos, :width) in openings) {
      final cx = wall.segment.start.x + pos * basis.length * basis.wdx;
      final cy = wall.segment.start.y + pos * basis.length * basis.wdy;
      final hw = width / 2;

      segments.add(_Segment(
        cx - hw * basis.wdx,           cy - hw * basis.wdy,           // v0
        cx + hw * basis.wdx,           cy + hw * basis.wdy,           // v1
        cx + hw * basis.wdx + D * lightDx, cy + hw * basis.wdy + D * lightDy, // v2
        cx - hw * basis.wdx + D * lightDx, cy - hw * basis.wdy + D * lightDy, // v3
      ));
    }

    trapezoids.add(_RoomTrap(b.x, b.y, b.width, b.height, segments));
    illuminatedRoomIds.add(room.id);
  }

  return _PaintGeom(trapezoids, illuminatedRoomIds);
}

