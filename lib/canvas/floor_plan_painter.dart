import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../models/door.dart';
import '../models/enums.dart';
import '../models/floor_window.dart';
import '../models/geometry.dart';
import '../models/reference_layer.dart';
import '../models/room.dart';
import '../models/soft_boundary.dart';
import '../models/wall.dart';
import '../config/app_config.dart';
import '../theme/floorplan_colors.dart';
import '../utils/constants.dart';
import '../utils/geometry_utils.dart';
import 'canvas_painter_utils.dart';
import 'hit_tester.dart';

/// Renders the floor plan: room fills, soft boundaries, walls (with
/// door/window gaps), door symbols, window symbols, labels, and dimensions.
///
/// All drawing is done in mm-space after applying the canvas zoom/pan transform.
class FloorPlanPainter extends CustomPainter {
  final List<Room> rooms;
  final List<Wall> walls;
  final List<SoftBoundary> softBoundaries;
  final AppConfig config;
  final FloorplanColors colors;
  final double zoom;
  final Offset panOffset;
  final String? selectedEntityId;
  final String? hoveredEntityId;
  final String? selectedWallId;
  final String? hoveredWallId;
  final String? selectedDoorId;
  final String? hoveredDoorId;
  final String? selectedWindowId;
  final String? hoveredWindowId;
  final String? selectedSoftBoundaryId;
  final String? hoveredSoftBoundaryId;
  final Set<String> selectedRoomIds;
  final Set<String> ghostRoomIds;
  final String? ghostWindowId;

  /// Optional reference image layer drawn behind room fills.
  final ReferenceLayer? referenceLayer;

  /// Calibration points drawn on top of the reference layer (in mm-space).
  /// Painted as red circles so the user can see what they have clicked.
  final List<Offset> calibrationPoints;

  /// Wall highlighted as a valid placement target for the Door / Window tool.
  final String? highlightedWallId;

  /// Multiplier applied to all text sizes.  Defaults to 1.0 for on-screen
  /// rendering.  Set to [exportFontScale] when exporting to PNG so that
  /// labels appear at the same proportional size as the SVG exporter
  /// (which uses 250 mm for room labels in a mm-coordinate space).
  final double fontScale;

  /// The font-scale value used when rendering for PNG export: chosen so that
  /// the base room-label size (14 pt) maps to 250 mm in the mm-coordinate
  /// space of the export canvas — matching the SVG exporter's font size.
  static const double exportFontScale = 250.0 / 14.0;

  /// When true, draws export-only annotations: opening dimension chains
  /// (door widths, window widths, gap distances) and a scale bar.
  /// False for interactive canvas rendering.
  final bool isExport;

  const FloorPlanPainter({
    required this.rooms,
    required this.walls,
    required this.config,
    required this.colors,
    required this.zoom,
    required this.panOffset,
    this.softBoundaries = const [],
    this.fontScale = 1.0,
    this.isExport = false,
    this.selectedEntityId,
    this.hoveredEntityId,
    this.selectedWallId,
    this.hoveredWallId,
    this.selectedDoorId,
    this.hoveredDoorId,
    this.selectedWindowId,
    this.hoveredWindowId,
    this.selectedSoftBoundaryId,
    this.hoveredSoftBoundaryId,
    this.selectedRoomIds = const {},
    this.ghostRoomIds = const {},
    this.ghostWindowId,
    this.highlightedWallId,
    this.referenceLayer,
    this.calibrationPoints = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(panOffset.dx, panOffset.dy);
    canvas.scale(zoom, zoom);

    // ── Reference layer (behind everything) ──────────────────────────────
    if (referenceLayer != null) {
      _drawReferenceLayer(canvas, referenceLayer!);
    }

    // ── Room fills ────────────────────────────────────────────────────────
    for (final room in rooms) {
      if (ghostRoomIds.contains(room.id)) continue;
      _drawRoomFill(canvas, room);
    }

    // ── Soft boundaries (above fill, below walls) ─────────────────────────
    if (softBoundaries.isNotEmpty) {
      _drawSoftBoundaries(canvas);
    }

    // ── Walls (with door/window gaps), door symbols, window symbols ───────
    for (final wall in walls) {
      _drawWall(canvas, wall);
    }

    // ── Labels & dimensions ───────────────────────────────────────────────
    for (final room in rooms) {
      if (ghostRoomIds.contains(room.id)) continue;
      if (room.isLabelVisible) _drawLabel(canvas, room);
      if (config.dimensionsVisible) _drawDimensions(canvas, room, rooms);
    }

    // ── Export-only annotations ───────────────────────────────────────────
    if (isExport) {
      for (final wall in walls) {
        if (wall.doors.isNotEmpty || wall.windows.isNotEmpty) {
          _drawOpeningDimensions(canvas, wall);
        }
      }
      _drawScaleBar(canvas);
    }

    // ── Calibration points ────────────────────────────────────────────────
    for (final pt in calibrationPoints) {
      _drawCalibrationPoint(canvas, pt);
    }
    // Line between two calibration points.
    if (calibrationPoints.length == 2) {
      canvas.drawLine(
        calibrationPoints[0],
        calibrationPoints[1],
        Paint()
          ..color = Colors.red.withValues(alpha: 0.7)
          ..strokeWidth = 2.0 / zoom,
      );
    }

    canvas.restore();
  }

  // ── Reference layer ───────────────────────────────────────────────────────

  void _drawReferenceLayer(Canvas canvas, ReferenceLayer layer) {
    final src = Rect.fromLTWH(
      0, 0,
      layer.image.width.toDouble(),
      layer.image.height.toDouble(),
    );
    final dst = Rect.fromLTWH(
      layer.offsetX, layer.offsetY,
      layer.widthMm, layer.heightMm,
    );
    canvas.drawImageRect(
      layer.image,
      src,
      dst,
      Paint()
        ..color = Colors.white.withValues(alpha: layer.opacity)
        ..filterQuality = ui.FilterQuality.medium,
    );
    // Dashed border so the user can see the image extents.
    _drawDashedRect(canvas, dst, layer.opacity);
  }

  void _drawDashedRect(Canvas canvas, Rect rect, double opacity) {
    final paint = Paint()
      ..color = Colors.blueGrey.withValues(alpha: opacity * 0.5)
      ..strokeWidth = 1.0 / zoom
      ..style = PaintingStyle.stroke;
    // Draw as four dashed sides.
    final dashOn = 8.0 / zoom;
    final dashOff = 4.0 / zoom;
    _drawDashedLine(canvas, rect.topLeft, rect.topRight, paint, dashOn, dashOff);
    _drawDashedLine(canvas, rect.topRight, rect.bottomRight, paint, dashOn, dashOff);
    _drawDashedLine(canvas, rect.bottomRight, rect.bottomLeft, paint, dashOn, dashOff);
    _drawDashedLine(canvas, rect.bottomLeft, rect.topLeft, paint, dashOn, dashOff);
  }

  static void _drawDashedLine(
    Canvas canvas, Offset a, Offset b, Paint paint, double on, double off) {
    final len = (b - a).distance;
    if (len < 0.001) return;
    final dir = (b - a) / len;
    double walked = 0;
    bool isDash = true;
    double remaining = on;
    while (walked < len) {
      final step = min(remaining, len - walked);
      if (isDash) {
        canvas.drawLine(a + dir * walked, a + dir * (walked + step), paint);
      }
      walked += step;
      remaining -= step;
      if (remaining <= 0.001) {
        isDash = !isDash;
        remaining = isDash ? on : off;
      }
    }
  }

  void _drawCalibrationPoint(Canvas canvas, Offset pt) {
    final r = 6.0 / zoom;
    canvas.drawCircle(pt, r, Paint()..color = Colors.red.withValues(alpha: 0.85));
    canvas.drawCircle(
      pt, r,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom,
    );
  }

  // ── Room fill ─────────────────────────────────────────────────────────────

  Color _roomFill(Room room) {
    final hex = room.colorOverride;
    if (hex != null) {
      final s = hex.startsWith('#') ? hex.substring(1) : hex;
      final value = int.tryParse(s, radix: 16);
      if (value != null) return Color(value | 0xFF000000);
    }
    final tints = colors.roomTints;
    final idx = room.id.hashCode.abs() % tints.length;
    return Color.alphaBlend(tints[idx], colors.roomFill);
  }

  void _drawRoomFill(Canvas canvas, Room room) {
    final b = room.bounds;
    final rect = Rect.fromLTWH(b.x, b.y, b.width, b.height);
    final isSelected = room.id == selectedEntityId || selectedRoomIds.contains(room.id);
    final isHovered = room.id == hoveredEntityId;
    final fill = _roomFill(room);

    canvas.drawRect(
      rect,
      Paint()
        ..color = isHovered && !isSelected
            ? fill.withValues(alpha: 0.85)
            : fill,
    );

    if (isSelected) {
      canvas.drawRect(
        rect.deflate(config.externalWallThicknessMm / 2 + 1.0 / zoom),
        Paint()
          ..color = colors.selectionColor.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / zoom,
      );
    }
  }

  // ── Soft boundaries ───────────────────────────────────────────────────────

  void _drawSoftBoundaries(Canvas canvas) {
    if (softBoundaries.isEmpty) return;

    // Clip zone drawing to the union of all room rectangles so zones cannot
    // visually overflow beyond the floor plan area.
    final bool hasRooms = rooms.isNotEmpty;
    if (hasRooms) {
      final clipPath = Path();
      for (final room in rooms) {
        final b = room.bounds;
        clipPath.addRect(Rect.fromLTWH(b.x, b.y, b.width, b.height));
      }
      canvas.save();
      canvas.clipPath(clipPath);
    }

    for (final b in softBoundaries) {
      if (b.points.length < 2) continue;

      final isSelected = b.id == selectedSoftBoundaryId;
      final isHovered = b.id == hoveredSoftBoundaryId;

      final Color baseColor = b.colorOverride != null
          ? (_parseHexColor(b.colorOverride!) ?? colors.softBoundaryColor)
          : colors.softBoundaryColor;

      // ── Zone fill (drawn before the boundary line) ──────────────────────
      if (b.points.length >= 3 && b.fillStyleOverride != null) {
        _drawZoneFill(canvas, b, baseColor);
      }

      final Color color;
      if (isSelected) {
        color = colors.selectionColor;
      } else if (isHovered) {
        color = baseColor.withValues(alpha: 0.7);
      } else {
        color = baseColor;
      }

      final strokeWidth = (isSelected ? 2.0 : 1.5) / zoom;
      final style = b.styleOverride ?? config.softBoundaryStyle;

      final paint = Paint()
        ..color = color
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap =
            style == SoftBoundaryStyle.dotted ? StrokeCap.round : StrokeCap.butt;

      if (style == SoftBoundaryStyle.coloured) {
        paint.strokeCap = StrokeCap.round;
        for (int i = 0; i < b.points.length - 1; i++) {
          canvas.drawLine(
            Offset(b.points[i].x, b.points[i].y),
            Offset(b.points[i + 1].x, b.points[i + 1].y),
            paint,
          );
        }
      } else if (style == SoftBoundaryStyle.hatched) {
        _drawHatchedPolyline(canvas, b.points, paint);
      } else {
        final dashOn = style == SoftBoundaryStyle.dotted
            ? 1.0
            : (config.softBoundaryDashPattern.isNotEmpty
                ? config.softBoundaryDashPattern[0]
                : 8.0);
        final dashOff = config.softBoundaryDashPattern.length > 1
            ? config.softBoundaryDashPattern[1]
            : 4.0;
        _drawDashedPolyline(canvas, b.points, paint, dashOn, dashOff);
      }

      // Label at the centroid (only when the boundary has 3+ points so a
      // meaningful interior exists; for open polylines draw at the midpoint).
      _drawBoundaryLabel(canvas, b, color);
    }

    if (hasRooms) canvas.restore();
  }

  void _drawBoundaryLabel(Canvas canvas, SoftBoundary b, Color color) {
    final Offset centre;
    if (b.points.length >= 3) {
      // Arithmetic centroid of the polygon vertices (fast, good enough).
      double cx = 0, cy = 0;
      // Exclude the closing duplicate point if present.
      final pts = (b.points.first == b.points.last && b.points.length > 1)
          ? b.points.sublist(0, b.points.length - 1)
          : b.points;
      for (final p in pts) {
        cx += p.x;
        cy += p.y;
      }
      centre = Offset(cx / pts.length, cy / pts.length);
    } else {
      // Open 2-point polyline: midpoint.
      centre = Offset(
        (b.points.first.x + b.points.last.x) / 2,
        (b.points.first.y + b.points.last.y) / 2,
      );
    }

    _paintText(
      canvas,
      b.label,
      centre,
      fontSize: 12.0 / zoom * fontScale,
      color: color.withValues(alpha: 0.85),
    );
  }

  // ── Zone fill ─────────────────────────────────────────────────────────────

  void _drawZoneFill(Canvas canvas, SoftBoundary b, Color baseColor) {
    final fillStyle = b.fillStyleOverride!;
    if (fillStyle == ZoneFillStyle.none) return;

    final path = Path();
    path.moveTo(b.points[0].x, b.points[0].y);
    for (int i = 1; i < b.points.length; i++) {
      path.lineTo(b.points[i].x, b.points[i].y);
    }
    path.close();

    if (fillStyle == ZoneFillStyle.solid) {
      canvas.drawPath(
        path,
        Paint()
          ..color = baseColor.withValues(alpha: 0.18)
          ..style = PaintingStyle.fill,
      );
    } else if (fillStyle == ZoneFillStyle.hatched) {
      // Clip to polygon, then draw 45° diagonal lines across the bounding box.
      canvas.save();
      canvas.clipPath(path);

      final bounds = path.getBounds();
      final hatchPaint = Paint()
        ..color = baseColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.5 / zoom
        ..style = PaintingStyle.stroke;

      // Spacing between hatch lines in mm.
      const spacingMm = 400.0;
      final left = bounds.left;
      final top = bounds.top;
      final right = bounds.right;
      final bottom = bounds.bottom;
      final span = (right - left) + (bottom - top);

      // Lines of the form y = x + c, for varying c values.
      // At 45° in mm-space: each line passes through (left, top + c) and
      // (left + (bottom-top-c), bottom) when c < 0, etc.
      // Simpler: iterate c from -(bottom-top) to (right-left), step=spacingMm.
      double c = -(bottom - top);
      while (c <= span) {
        // Line y = x - left + top + c  →  y - x = top - left + c
        // intersect with bounding box
        final x0 = left;
        final y0 = top + c;
        final x1 = left + (bottom - top) - c;
        final y1 = bottom;
        canvas.drawLine(Offset(x0, y0), Offset(x1, y1), hatchPaint);
        c += spacingMm;
      }

      canvas.restore();
    }
  }

  // ── Wall ──────────────────────────────────────────────────────────────────

  void _drawWall(Canvas canvas, Wall wall) {
    final isSelWall = wall.id == selectedWallId;
    final isHovWall = wall.id == hoveredWallId;

    Color wallColor;
    if (isSelWall) {
      wallColor = colors.selectionColor;
    } else if (isHovWall) {
      wallColor = (wall.rendersAsInternal
              ? colors.internalWallColor
              : colors.externalWallColor)
          .withValues(alpha: 0.7);
    } else {
      wallColor = wall.rendersAsInternal
          ? colors.internalWallColor
          : colors.externalWallColor;
    }

    final seg = wall.segment;
    final wallLength = seg.length;
    if (wallLength < AppConstants.degenerateEpsilonMm) return;

    // §5.2 — glow behind a wall when the Door / Window tool is hovering it.
    if (wall.id == highlightedWallId) {
      canvas.drawLine(
        Offset(seg.start.x, seg.start.y),
        Offset(seg.end.x, seg.end.y),
        Paint()
          ..color = colors.selectionColor.withValues(alpha: 0.30)
          ..strokeWidth = (wall.thickness + 8.0 / zoom)
          ..strokeCap = StrokeCap.round,
      );
    }

    // Enforce a minimum rendered thickness of 1.5 px at any zoom level so
    // walls don't vanish when the user zooms out.
    final effectiveThickness = max(wall.thickness, 1.5 / zoom);

    final basePaint = Paint()
      ..color = wallColor
      ..strokeWidth = effectiveThickness;

    final hasOpenings = wall.doors.isNotEmpty || wall.windows.isNotEmpty;
    if (!hasOpenings) {
      canvas.drawLine(
        Offset(seg.start.x, seg.start.y),
        Offset(seg.end.x, seg.end.y),
        basePaint..strokeCap = StrokeCap.square,
      );
    } else {
      final gaps = _openingGaps(wall.doors, wall.windows, wallLength);

      final segPaint = Paint()
        ..color = wallColor
        ..strokeWidth = effectiveThickness
        ..strokeCap = StrokeCap.butt;

      double pos = 0;
      for (final (from, to) in gaps) {
        if (from - pos > 0.5) {
          canvas.drawLine(
            _ptAlong(seg, pos / wallLength),
            _ptAlong(seg, from / wallLength),
            segPaint,
          );
        }
        // Only advance pos — never go backwards (gaps may overlap).
        if (to > pos) pos = to;
      }
      if (wallLength - pos > 0.5) {
        canvas.drawLine(
          _ptAlong(seg, pos / wallLength),
          Offset(seg.end.x, seg.end.y),
          segPaint,
        );
      }

      for (final door in wall.doors) {
        _drawDoor(canvas, door, wall);
      }
      for (final window in wall.windows) {
        _drawWindow(canvas, window, wall);
      }
    }

    if (isSelWall && wall.rendersAsInternal) {
      canvas.drawLine(
        Offset(seg.start.x, seg.start.y),
        Offset(seg.end.x, seg.end.y),
        Paint()
          ..color = colors.selectionColor.withValues(alpha: 0.35)
          ..strokeWidth = effectiveThickness + 4.0 / zoom
          ..strokeCap = StrokeCap.square,
      );
    }
  }

  // ── Door ──────────────────────────────────────────────────────────────────

  void _drawDoor(Canvas canvas, Door door, Wall wall) {
    if (door.type == DoorType.sliding) {
      _drawSlidingDoor(canvas, door, wall);
    } else {
      _drawHingedDoor(canvas, door, wall);
    }
  }

  void _drawHingedDoor(Canvas canvas, Door door, Wall wall) {
    final geo = HitTester.computeDoorGeo(door, wall.segment);
    if (geo == null) return;

    final isSelDoor = door.id == selectedDoorId;
    final isHovDoor = door.id == hoveredDoorId;

    final doorColor = isSelDoor
        ? colors.selectionColor
        : (isHovDoor
            ? colors.doorColor.withValues(alpha: 0.7)
            : colors.doorColor);

    final doorPaint = Paint()
      ..color = doorColor
      ..strokeWidth = 2.0 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(geo.hinge.x, geo.hinge.y),
      Offset(geo.leafEnd.x, geo.leafEnd.y),
      doorPaint,
    );

    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(geo.hinge.x, geo.hinge.y),
        width: door.widthMm * 2,
        height: door.widthMm * 2,
      ),
      geo.startAngle,
      geo.sweepAngle,
      false,
      doorPaint,
    );
  }

  /// Draws the ranch-slider symbol: a rectangular track channel spanning the
  /// opening, with a solid panel rect at the parked position ([DoorSwing.left]
  /// = parked at the wall-start end, [DoorSwing.right] = parked at the end).
  void _drawSlidingDoor(Canvas canvas, Door door, Wall wall) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final isSelDoor = door.id == selectedDoorId;
    final isHovDoor = door.id == hoveredDoorId;

    final doorColor = isSelDoor
        ? colors.selectionColor
        : (isHovDoor
            ? colors.doorColor.withValues(alpha: 0.7)
            : colors.doorColor);

    final center = basis.pointAt(wall.segment, door.positionAlongWall);
    final hw = door.widthMm / 2;

    // Opening endpoints along the wall.
    final sx = center.x - hw * basis.wdx;
    final sy = center.y - hw * basis.wdy;
    final ex = center.x + hw * basis.wdx;
    final ey = center.y + hw * basis.wdy;

    // Track depth in mm (perpendicular to wall) — roughly matches wall thickness.
    final trackMm = config.externalWallThicknessMm * 0.6;
    final ox = trackMm * basis.pdx;
    final oy = trackMm * basis.pdy;

    final trackPaint = Paint()
      ..color = doorColor
      ..strokeWidth = 1.5 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    // Track outer line (offset perpendicularly).
    canvas.drawLine(
      Offset(sx + ox, sy + oy), Offset(ex + ox, ey + oy), trackPaint);
    // Track inner line (at wall line).
    canvas.drawLine(Offset(sx, sy), Offset(ex, ey), trackPaint);
    // Track end caps.
    canvas.drawLine(Offset(sx, sy), Offset(sx + ox, sy + oy), trackPaint);
    canvas.drawLine(Offset(ex, ey), Offset(ex + ox, ey + oy), trackPaint);

    // Panel: filled rectangle occupying one half of the track, at the parked end.
    // DoorSwing.left → parked at start; DoorSwing.right → parked at end.
    final panelPaint = Paint()
      ..color = doorColor
      ..style = PaintingStyle.fill;

    final double p1x, p1y, p2x, p2y;
    if (door.swing == DoorSwing.left) {
      p1x = sx; p1y = sy;
      p2x = center.x; p2y = center.y;
    } else {
      p1x = center.x; p1y = center.y;
      p2x = ex; p2y = ey;
    }

    final path = Path()
      ..moveTo(p1x, p1y)
      ..lineTo(p2x, p2y)
      ..lineTo(p2x + ox, p2y + oy)
      ..lineTo(p1x + ox, p1y + oy)
      ..close();
    canvas.drawPath(path, panelPaint);

    // Outline the panel so it reads as a distinct rectangle within the track.
    canvas.drawPath(
      path,
      Paint()
        ..color = doorColor.withValues(alpha: 0.4)
        ..strokeWidth = 1.5 / zoom
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt,
    );
  }

  // ── Window ────────────────────────────────────────────────────────────────

  void _drawWindow(Canvas canvas, FloorWindow window, Wall wall) {
    if (window.id == ghostWindowId) return;
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final isSelWin = window.id == selectedWindowId;
    final isHovWin = window.id == hoveredWindowId;

    final winColor = isSelWin
        ? colors.selectionColor
        : (isHovWin
            ? colors.windowColor.withValues(alpha: 0.7)
            : colors.windowColor);

    final center = basis.pointAt(wall.segment, window.positionAlongWall);
    final hw = window.widthMm / 2;
    final ht = wall.thickness / 2;

    final osx = center.x - hw * basis.wdx;
    final osy = center.y - hw * basis.wdy;
    final oex = center.x + hw * basis.wdx;
    final oey = center.y + hw * basis.wdy;

    final framePaint = Paint()
      ..color = winColor
      ..strokeWidth = 1.5 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    final glassPaint = Paint()
      ..color = winColor.withValues(alpha: isSelWin ? 1.0 : 0.6)
      ..strokeWidth = 1.0 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    for (final sign in [-1.0, 1.0]) {
      final ox = sign * ht * basis.pdx;
      final oy = sign * ht * basis.pdy;
      canvas.drawLine(
        Offset(osx + ox, osy + oy),
        Offset(oex + ox, oey + oy),
        framePaint,
      );
    }

    canvas.drawLine(Offset(osx, osy), Offset(oex, oey), glassPaint);
  }

  // ── Labels & dimensions ───────────────────────────────────────────────────

  void _drawLabel(Canvas canvas, Room room) {
    final center = room.bounds.center;
    _paintText(
      canvas,
      room.label,
      Offset(center.x + room.labelOffset.x, center.y + room.labelOffset.y),
      fontSize: 14.0 / zoom * fontScale,
      color: colors.dimensionTextColor,
      bold: true,
    );
  }

  void _drawDimensions(Canvas canvas, Room room, List<Room> allRooms) {
    final b = room.bounds;
    final offset = 180.0 / zoom;
    final small = 10.0 / zoom * fontScale;
    final dimColor = colors.dimensionTextColor.withValues(alpha: 0.75);

    // Suppress the bottom label if another room's top wall would overlap it.
    // "Overlap" = another room that horizontally intersects this one AND whose
    // top edge is within [offset] mm below this room's bottom.
    final showBottomLabel = !allRooms.any((other) =>
        other.id != room.id &&
        other.bounds.x < b.right &&
        other.bounds.right > b.x &&
        other.bounds.y >= b.bottom &&
        other.bounds.y < b.bottom + offset);

    // Suppress the right label similarly for any room whose left edge is
    // within [offset] mm to the right of this room's right edge.
    final showRightLabel = !allRooms.any((other) =>
        other.id != room.id &&
        other.bounds.y < b.bottom &&
        other.bounds.bottom > b.y &&
        other.bounds.x >= b.right &&
        other.bounds.x < b.right + offset);

    if (showBottomLabel) {
      _paintText(
        canvas,
        _formatMm(b.width),
        Offset(b.x + b.width / 2, b.bottom + offset),
        fontSize: small,
        color: dimColor,
      );
    }

    if (showRightLabel) {
      _paintRotatedText(
        canvas,
        _formatMm(b.height),
        Offset(b.right + offset, b.y + b.height / 2),
        fontSize: small,
        color: dimColor,
      );
    }

    _paintText(
      canvas,
      _formatArea(b.area),
      Offset(b.x + b.width / 2, b.y + b.height / 2 + 22.0 / zoom * fontScale),
      fontSize: 9.0 / zoom * fontScale,
      color: colors.dimensionTextColor.withValues(alpha: 0.5),
    );
  }

  // ── Static helpers ────────────────────────────────────────────────────────

  /// Combined gap intervals (doors + windows) in mm from the wall start.
  /// Sorted by start, clamped to [0, wallLength].
  static List<(double, double)> _openingGaps(
    List<Door> doors,
    List<FloorWindow> windows,
    double wallLength,
  ) {
    final gaps = <(double, double)>[];
    for (final d in doors) {
      final c = d.positionAlongWall * wallLength;
      final hw = d.widthMm / 2;
      gaps.add((max(0.0, c - hw), min(wallLength, c + hw)));
    }
    for (final w in windows) {
      final c = w.positionAlongWall * wallLength;
      final hw = w.widthMm / 2;
      gaps.add((max(0.0, c - hw), min(wallLength, c + hw)));
    }
    gaps.sort((a, b) => a.$1.compareTo(b.$1));
    return gaps;
  }

  /// Draws a polyline as alternating dash/gap segments.
  static void _drawDashedPolyline(
    Canvas canvas,
    List<Point2D> points,
    Paint paint,
    double dashOn,
    double dashOff,
  ) {
    if (points.length < 2 || dashOn <= 0) return;
    double remaining = dashOn;
    bool isDash = true;

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = Offset(points[i].x, points[i].y);
      final p1 = Offset(points[i + 1].x, points[i + 1].y);
      final segLen = (p1 - p0).distance;
      if (segLen < 0.001) continue;
      final dir = (p1 - p0) / segLen;
      double walked = 0;

      while (walked < segLen) {
        final step = min(remaining, segLen - walked);
        if (isDash) {
          canvas.drawLine(
            p0 + dir * walked,
            p0 + dir * (walked + step),
            paint,
          );
        }
        walked += step;
        remaining -= step;
        if (remaining <= 0.001) {
          isDash = !isDash;
          remaining = isDash ? dashOn : dashOff;
        }
      }
    }
  }

  /// Draws a polyline as a solid center line with evenly-spaced perpendicular
  /// tick marks, giving a hatched/surveyor appearance.
  static void _drawHatchedPolyline(
    Canvas canvas,
    List<Point2D> points,
    Paint paint,
  ) {
    if (points.length < 2) return;
    const tickSpacingMm = 400.0;
    const tickHalfMm = 120.0;

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = Offset(points[i].x, points[i].y);
      final p1 = Offset(points[i + 1].x, points[i + 1].y);
      canvas.drawLine(p0, p1, paint);

      final segLen = (p1 - p0).distance;
      if (segLen < 0.001) continue;
      final dir = (p1 - p0) / segLen;
      // Perpendicular (rotated 90°).
      final perp = Offset(-dir.dy, dir.dx);

      double walked = 0;
      while (walked <= segLen) {
        final mid = p0 + dir * walked;
        canvas.drawLine(
          mid - perp * tickHalfMm,
          mid + perp * tickHalfMm,
          paint,
        );
        walked += tickSpacingMm;
      }
    }
  }

  /// Parses a CSS hex colour string (#RGB, #RRGGBB, #AARRGGBB) into a [Color].
  /// Returns null if the string is not a recognised format.
  static Color? _parseHexColor(String hex) {
    final s = hex.startsWith('#') ? hex.substring(1) : hex;
    final value = int.tryParse(s, radix: 16);
    if (value == null) return null;
    switch (s.length) {
      case 3:
        final r = (value >> 8 & 0xF) * 17;
        final g = (value >> 4 & 0xF) * 17;
        final b = (value & 0xF) * 17;
        return Color.fromARGB(255, r, g, b);
      case 6:
        return Color(value | 0xFF000000);
      case 8:
        return Color(value);
      default:
        return null;
    }
  }

  static Offset _ptAlong(Segment seg, double t) => Offset(
        seg.start.x + t * (seg.end.x - seg.start.x),
        seg.start.y + t * (seg.end.y - seg.start.y),
      );

  void _paintText(Canvas canvas, String text, Offset centre,
          {required double fontSize, required Color color, bool bold = false}) =>
      CanvasPainterUtils.paintCentredText(canvas, text, centre,
          fontSize: fontSize, color: color, bold: bold);

  void _paintRotatedText(Canvas canvas, String text, Offset centre,
          {required double fontSize, required Color color}) =>
      CanvasPainterUtils.paintRotatedText(canvas, text, centre,
          fontSize: fontSize, color: color);

  static String _formatMm(double mm) => CanvasPainterUtils.formatMm(mm);

  static String _formatArea(double mm2) =>
      '${(mm2 / 1e6).toStringAsFixed(2)} m²';

  // ── Export annotations ────────────────────────────────────────────────────

  // Distances from wall face (not centre) used by _drawOpeningDimensions.
  static const _annoExtStart = 18.0;   // ext line starts this far past wall face
  static const _annoDimGap   = 155.0;  // dim line sits this far past wall face
  static const _annoExtEnd   = 215.0;  // ext line ends this far past wall face
  static const _annoTextGap  = 270.0;  // text centre this far past wall face
  static const _annoStroke   = 28.0;   // stroke width (mm)
  static const _annoTickLen  = 60.0;   // diagonal tick half-length (mm)

  /// Returns +1 or -1 such that `sign * (basis.pdx, basis.pdy)` points
  /// away from the interior of the first room the wall belongs to.
  double _perpOutwardSign(Wall wall, WallBasis basis) {
    if (wall.roomIds.isEmpty) return 1.0;
    Room? room;
    for (final r in rooms) {
      if (r.id == wall.roomIds.first) { room = r; break; }
    }
    if (room == null) return 1.0;
    final rc = room.bounds.center;
    final wm = Offset(
      (wall.segment.start.x + wall.segment.end.x) / 2,
      (wall.segment.start.y + wall.segment.end.y) / 2,
    );
    final toRoom = Offset(rc.x - wm.dx, rc.y - wm.dy);
    final dot = basis.pdx * toRoom.dx + basis.pdy * toRoom.dy;
    // If positive perp points toward the room centre, flip it.
    return dot > 0 ? -1.0 : 1.0;
  }

  /// Draws a dimension chain along [wall] showing the widths of every door
  /// and window on that wall and the gap distances between them / to the ends.
  void _drawOpeningDimensions(Canvas canvas, Wall wall) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final L = basis.length;
    final seg = wall.segment;
    final halfThick = wall.thickness / 2;

    // Annotation direction: away from room interior.
    final sign  = _perpOutwardSign(wall, basis);
    final annoPdx = sign * basis.pdx;
    final annoPdy = sign * basis.pdy;

    // Collect tick positions along the wall (mm from wall start).
    final tickSet = <double>{0.0, L};
    for (final door in wall.doors) {
      final c = door.positionAlongWall * L;
      final hw = door.widthMm / 2;
      tickSet.add((c - hw).clamp(0.0, L));
      tickSet.add((c + hw).clamp(0.0, L));
    }
    for (final win in wall.windows) {
      final c = win.positionAlongWall * L;
      final hw = win.widthMm / 2;
      tickSet.add((c - hw).clamp(0.0, L));
      tickSet.add((c + hw).clamp(0.0, L));
    }

    final ticks = tickSet.toList()..sort();
    // Merge ticks < 5 mm apart.
    final merged = <double>[ticks.first];
    for (final d in ticks.skip(1)) {
      if (d - merged.last > 5.0) merged.add(d);
    }
    if (merged.length < 2) return;

    final annoColor = colors.dimensionTextColor.withValues(alpha: 0.70);
    final linePaint = Paint()
      ..color = annoColor
      ..strokeWidth = _annoStroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fontSize = 6.5 / zoom * fontScale;

    // Helper: world point offset by [dist] from wall face in the annotation direction.
    Offset perpPt(double d, double distFromFace) {
      final wallD = halfThick + distFromFace;
      return Offset(
        seg.start.x + d * basis.wdx + wallD * annoPdx,
        seg.start.y + d * basis.wdy + wallD * annoPdy,
      );
    }

    // Extension lines at each tick.
    for (final d in merged) {
      canvas.drawLine(
        perpPt(d, _annoExtStart),
        perpPt(d, _annoExtEnd),
        linePaint,
      );
    }

    // Dimension segments + diagonal ticks + labels.
    for (int i = 0; i < merged.length - 1; i++) {
      final d0 = merged[i];
      final d1 = merged[i + 1];
      final segLen = d1 - d0;

      final p0 = perpPt(d0, _annoDimGap);
      final p1 = perpPt(d1, _annoDimGap);

      // Dimension line.
      canvas.drawLine(p0, p1, linePaint);

      // Diagonal tick marks (45° slash between wall direction and anno perp).
      final tx = (basis.wdx + annoPdx) / sqrt(2) * _annoTickLen;
      final ty = (basis.wdy + annoPdy) / sqrt(2) * _annoTickLen;
      for (final p in [p0, p1]) {
        canvas.drawLine(
          Offset(p.dx - tx, p.dy - ty),
          Offset(p.dx + tx, p.dy + ty),
          linePaint,
        );
      }

      // Text label at midpoint (skip very short segments).
      if (segLen < 80.0) continue;
      final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
      final textPt = Offset(
        mid.dx + (_annoTextGap - _annoDimGap) * annoPdx,
        mid.dy + (_annoTextGap - _annoDimGap) * annoPdy,
      );
      _paintText(canvas, _formatMm(segLen), textPt,
          fontSize: fontSize, color: annoColor);
    }
  }

  /// Draws a scale bar in the bottom-left area of the plan (inside the export
  /// padding), labelled with the bar's real-world length.
  void _drawScaleBar(Canvas canvas) {
    if (rooms.isEmpty) return;

    double minX = rooms.first.bounds.x, maxX = rooms.first.bounds.right;
    double minY = rooms.first.bounds.y, maxY = rooms.first.bounds.bottom;
    for (final r in rooms) {
      if (r.bounds.x < minX) minX = r.bounds.x;
      if (r.bounds.right > maxX) maxX = r.bounds.right;
      if (r.bounds.y < minY) minY = r.bounds.y;
      if (r.bounds.bottom > maxY) maxY = r.bounds.bottom;
    }
    final planWidth = maxX - minX;
    final barLen = _niceBarLength(planWidth);

    // Place bar in the bottom-left corner of the padding area.
    const padMm = 480.0;
    final barX = minX;                      // left-align with plan
    final barY = maxY + padMm * 0.55;       // ~264 mm below plan bottom
    const tickH = 80.0;

    final barColor = colors.dimensionTextColor.withValues(alpha: 0.80);
    final barPaint = Paint()
      ..color = barColor
      ..strokeWidth = 35.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    canvas.drawLine(Offset(barX, barY), Offset(barX + barLen, barY), barPaint);
    canvas.drawLine(
        Offset(barX, barY - tickH / 2), Offset(barX, barY + tickH / 2), barPaint);
    canvas.drawLine(
        Offset(barX + barLen, barY - tickH / 2),
        Offset(barX + barLen, barY + tickH / 2),
        barPaint);

    _paintText(
      canvas,
      _formatMm(barLen),
      Offset(barX + barLen / 2, barY - tickH / 2 - 90.0),
      fontSize: 7.5 / zoom * fontScale,
      color: barColor,
    );
  }

  static double _niceBarLength(double planWidthMm) {
    const candidates = [500.0, 1000.0, 2000.0, 5000.0, 10000.0, 20000.0];
    for (final c in candidates) {
      final ratio = c / planWidthMm;
      if (ratio >= 0.10 && ratio <= 0.35) return c;
    }
    return planWidthMm < 1000 ? candidates.first : candidates.last;
  }

  @override
  bool shouldRepaint(FloorPlanPainter old) =>
      // Most-frequently-changing first so || short-circuits on every pan/zoom frame.
      zoom != old.zoom ||
      panOffset != old.panOffset ||
      // Model identity — cheap pointer comparisons.
      !identical(rooms, old.rooms) ||
      !identical(walls, old.walls) ||
      !identical(softBoundaries, old.softBoundaries) ||
      // Selection / hover state — change on pointer events.
      selectedEntityId != old.selectedEntityId ||
      hoveredEntityId != old.hoveredEntityId ||
      selectedWallId != old.selectedWallId ||
      hoveredWallId != old.hoveredWallId ||
      selectedDoorId != old.selectedDoorId ||
      hoveredDoorId != old.hoveredDoorId ||
      selectedWindowId != old.selectedWindowId ||
      hoveredWindowId != old.hoveredWindowId ||
      selectedSoftBoundaryId != old.selectedSoftBoundaryId ||
      hoveredSoftBoundaryId != old.hoveredSoftBoundaryId ||
      !identical(selectedRoomIds, old.selectedRoomIds) ||
      !identical(ghostRoomIds, old.ghostRoomIds) ||
      ghostWindowId != old.ghostWindowId ||
      highlightedWallId != old.highlightedWallId ||
      !identical(calibrationPoints, old.calibrationPoints) ||
      // Rarely-changing — evaluate last.
      referenceLayer != old.referenceLayer ||
      !identical(config, old.config) ||
      !identical(colors, old.colors) ||
      isExport != old.isExport;
}
