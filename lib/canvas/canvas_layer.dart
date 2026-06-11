import 'dart:math' show pi;

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/room.dart';
import '../models/sun_sim_settings.dart';
import '../models/wall.dart';
import '../theme/floorplan_colors.dart';
import '../utils/solar_calculator.dart';
import 'canvas_painter_utils.dart';
import 'grid_painter.dart';
import 'ruler_painter.dart';
import 'sun_hours_painter.dart';
import 'sunlight_painter.dart';

// ── Shared render context ─────────────────────────────────────────────────────

/// Sun-simulation state needed by sun-related canvas layers.
///
/// Encapsulated separately so [CanvasRenderContext.sun] can be null when the
/// simulation is inactive, letting layers short-circuit cleanly.
class SunRenderContext {
  /// Current simulation time (used by [SunlightCanvasLayer]).
  final DateTime dateTime;

  /// Settings with [SunSimSettings.northAngleDeg] already resolved to the
  /// live compass override when the compass is unlocked.
  final SunSimSettings settings;

  /// Current solar position. Null when the sun is below the horizon.
  final SolarPosition? position;

  /// Room ID → hours of direct sunlight on the current date.
  final Map<String, double> hours;

  const SunRenderContext({
    required this.dateTime,
    required this.settings,
    required this.position,
    required this.hours,
  });
}

/// All state shared across [CanvasLayer] implementations.
///
/// Built once per frame in [FloorPlanCanvas.build] and passed to every layer,
/// so individual layers never need to read from providers or parse widget
/// parameters themselves.
class CanvasRenderContext {
  final double zoom;
  final Offset panOffset;
  final List<Room> rooms;
  final List<Wall> walls;
  final FloorplanColors colors;
  final AppConfig config;
  final bool isDark;

  /// Non-null only when sunlight simulation is active.
  final SunRenderContext? sun;

  const CanvasRenderContext({
    required this.zoom,
    required this.panOffset,
    required this.rooms,
    required this.walls,
    required this.colors,
    required this.config,
    required this.isDark,
    this.sun,
  });
}

// ── Layer interface ───────────────────────────────────────────────────────────

/// A self-contained visual layer rendered on top of the floor-plan canvas.
///
/// **Adding a new layer** requires two steps:
/// 1. Implement this class.
/// 2. Add an instance to the `_layers` list in [FloorPlanCanvas].
///
/// Returning null from [build] signals that the layer is inactive for the
/// current frame and should be omitted from the [Stack] entirely.
abstract class CanvasLayer {
  const CanvasLayer();

  /// Builds the widget for this layer, or null if the layer should not
  /// be rendered this frame (e.g. sun layers when simulation is inactive).
  Widget? build(BuildContext context, CanvasRenderContext ctx);
}

// ── Built-in layer implementations ───────────────────────────────────────────

/// Background grid.
class GridCanvasLayer extends CanvasLayer {
  const GridCanvasLayer();

  @override
  Widget build(BuildContext context, CanvasRenderContext ctx) =>
      RepaintBoundary(
        child: CustomPaint(
          painter: GridPainter(
            zoom: ctx.zoom,
            panOffset: ctx.panOffset,
            gridSizeMm: ctx.config.gridSizeMm,
            colors: ctx.colors,
          ),
          child: const SizedBox.expand(),
        ),
      );
}

/// Warm-yellow floor illumination trapezoids for windows/sliding doors facing
/// the sun. Active only when sunlight simulation is running.
class SunlightCanvasLayer extends CanvasLayer {
  const SunlightCanvasLayer();

  @override
  Widget? build(BuildContext context, CanvasRenderContext ctx) {
    final sun = ctx.sun;
    if (sun == null) return null;
    return RepaintBoundary(
      child: CustomPaint(
        painter: SunlightPainter(
          rooms: ctx.rooms,
          walls: ctx.walls,
          settings: sun.settings,
          dateTime: sun.dateTime,
          zoom: ctx.zoom,
          panOffset: ctx.panOffset,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Sun-hours badges overlaid on each room. Active only when sunlight
/// simulation is running and hours have been computed.
class SunHoursCanvasLayer extends CanvasLayer {
  const SunHoursCanvasLayer();

  @override
  Widget? build(BuildContext context, CanvasRenderContext ctx) {
    final sun = ctx.sun;
    if (sun == null || sun.hours.isEmpty) return null;
    return IgnorePointer(
      child: CustomPaint(
        painter: SunHoursPainter(
          rooms: ctx.rooms,
          sunHours: sun.hours,
          zoom: ctx.zoom,
          panOffset: ctx.panOffset,
          isDark: ctx.isDark,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Arrow indicating the current sun direction. Active only when the sun is
/// above the horizon.
class SunDirectionCanvasLayer extends CanvasLayer {
  const SunDirectionCanvasLayer();

  @override
  Widget? build(BuildContext context, CanvasRenderContext ctx) {
    final sun = ctx.sun;
    final pos = sun?.position;
    if (pos == null || !pos.isAboveHorizon) return null;
    return IgnorePointer(
      child: CustomPaint(
        painter: _SunDirectionPainter(
          northAngleDeg: sun!.settings.northAngleDeg,
          sunAzimuthDeg: pos.azimuthDeg,
          sunAltitudeDeg: pos.altitudeDeg,
          rooms: ctx.rooms,
          zoom: ctx.zoom,
          panOffset: ctx.panOffset,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Horizontal and vertical rulers along the canvas edges.
class RulerCanvasLayer extends CanvasLayer {
  const RulerCanvasLayer();

  @override
  Widget build(BuildContext context, CanvasRenderContext ctx) {
    final cs = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: CustomPaint(
        painter: RulerPainter(
          zoom: ctx.zoom,
          panOffset: ctx.panOffset,
          backgroundColor: cs.surfaceContainerLow,
          foregroundColor: cs.onSurfaceVariant,
          borderColor: cs.outlineVariant,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

// ── Sun-direction painter (internal to this layer) ────────────────────────────

class _SunDirectionPainter extends CustomPainter {
  final double northAngleDeg;
  final double sunAzimuthDeg;
  final double sunAltitudeDeg;
  final List<Room> rooms;
  final double zoom;
  final Offset panOffset;

  const _SunDirectionPainter({
    required this.northAngleDeg,
    required this.sunAzimuthDeg,
    required this.sunAltitudeDeg,
    required this.rooms,
    required this.zoom,
    required this.panOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rooms.isEmpty) return;

    double sumX = 0, sumY = 0;
    for (final r in rooms) {
      sumX += r.bounds.x + r.bounds.width / 2;
      sumY += r.bounds.y + r.bounds.height / 2;
    }
    final cx = sumX / rooms.length;
    final cy = sumY / rooms.length;
    final screenCenter = Offset(
      cx * zoom + panOffset.dx,
      cy * zoom + panOffset.dy,
    );

    final (:dx, :dy) =
        SolarCalculator.sunDirection(sunAzimuthDeg, northAngleDeg);
    final sunDir = Offset(dx, dy);

    const arrowLen = 90.0;
    const innerGap = 18.0;
    final arrowEnd = screenCenter + sunDir * arrowLen;
    final arrowStart = screenCenter + sunDir * innerGap;

    const sunColor = Color(0xFFFFB300);

    final paint = Paint()
      ..color = sunColor.withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(arrowStart, arrowEnd, paint);

    const headLen = 10.0;
    const headWidth = 5.0;
    final perp = Offset(-sunDir.dy, sunDir.dx);
    final headBase = arrowEnd - sunDir * headLen;
    final headPath = Path()
      ..moveTo(arrowEnd.dx, arrowEnd.dy)
      ..lineTo(
          (headBase + perp * headWidth).dx, (headBase + perp * headWidth).dy)
      ..lineTo(
          (headBase - perp * headWidth).dx, (headBase - perp * headWidth).dy)
      ..close();
    canvas.drawPath(
        headPath, Paint()..color = sunColor.withValues(alpha: 0.85));

    canvas.drawCircle(
      arrowEnd + sunDir * 9,
      7,
      Paint()..color = sunColor.withValues(alpha: 0.9),
    );

    // Altitude label next to the circle.
    CanvasPainterUtils.paintCentredText(
      canvas,
      '${sunAltitudeDeg.toStringAsFixed(0)}°',
      Offset(
        (arrowEnd + sunDir * 9).dx + 22,
        (arrowEnd + sunDir * 9).dy - 10,
      ),
      fontSize: 11,
      color: sunColor,
      bold: true,
    );
  }

  @override
  bool shouldRepaint(_SunDirectionPainter old) =>
      old.northAngleDeg != northAngleDeg ||
      old.sunAzimuthDeg != sunAzimuthDeg ||
      old.sunAltitudeDeg != sunAltitudeDeg ||
      !identical(old.rooms, rooms) ||
      old.zoom != zoom ||
      old.panOffset != panOffset;
}
