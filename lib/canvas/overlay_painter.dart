import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/enums.dart';
import '../models/floor_window.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../models/soft_boundary.dart';
import '../models/wall.dart';
import '../theme/floorplan_colors.dart';
import '../utils/constants.dart';
import '../utils/geometry_utils.dart';
import 'canvas_painter_utils.dart';
import 'hit_tester.dart';

/// Renders ephemeral canvas overlays that change on every pointer move:
/// the drag ghost, selection highlight, resize handles, door ghost,
/// window ghost, and the in-progress soft boundary polyline.
class OverlayPainter extends CustomPainter {
  final Rect2D? ghostRect;
  final Room? selectedRoom;
  final double zoom;
  final Offset panOffset;
  final FloorplanColors colors;
  final bool isMovingGhost;
  final bool showHandles;

  // Door placement ghost.
  final Wall? ghostDoorWall;
  final double? ghostDoorPosition; // normalised 0–1
  final double ghostDoorWidthMm;
  final DoorSwing ghostDoorSwing;

  // Window placement ghost.
  final Wall? ghostWindowWall;
  final double? ghostWindowPosition; // normalised 0–1
  final double ghostWindowWidthMm;

  // Group-move ghost rects (one per selected room).
  final List<Rect2D> additionalGhostRects;

  // Rubber-band marquee selection rect.
  final Rect2D? marqueeRect;

  // Selected window endpoint handles.
  final FloorWindow? selectedWindow;
  final Wall? selectedWindowWall;

  // Soft boundary in-progress polyline.
  final List<Point2D> boundaryInProgress;
  final Point2D? boundaryGhostEnd; // current cursor position in mm

  // §8.3 — selection confirmation pulse (0.0 = settled, 1.0 = peak-then-fades).
  final double selectionPulse;

  // §8.4 — room under the cursor (shows ghost handles when not selected).
  final Room? hoveredRoom;

  // Zone vertex handles + drag ghost.
  final SoftBoundary? selectedZone;

  /// Live ghost polygon vertices during a zone move or vertex drag. Null = idle.
  final List<Point2D>? zoneGhostPoints;

  /// Alignment guide lines in mm-space shown during snapped drags.
  final List<Segment> snapLines;

  // Measurement tool overlay.
  final Point2D? measureStart;
  final Point2D? measureEnd;
  final Point2D? measureGhost;

  const OverlayPainter({
    required this.zoom,
    required this.panOffset,
    required this.colors,
    this.ghostRect,
    this.selectedRoom,
    this.isMovingGhost = false,
    this.showHandles = true,
    this.ghostDoorWall,
    this.ghostDoorPosition,
    this.ghostDoorWidthMm = 900,
    this.ghostDoorSwing = DoorSwing.left,
    this.ghostWindowWall,
    this.ghostWindowPosition,
    this.ghostWindowWidthMm = 1200,
    this.additionalGhostRects = const [],
    this.marqueeRect,
    this.selectedWindow,
    this.selectedWindowWall,
    this.boundaryInProgress = const [],
    this.boundaryGhostEnd,
    this.selectionPulse = 0,
    this.hoveredRoom,
    this.selectedZone,
    this.zoneGhostPoints,
    this.snapLines = const [],
    this.measureStart,
    this.measureEnd,
    this.measureGhost,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(panOffset.dx, panOffset.dy);
    canvas.scale(zoom, zoom);

    if (snapLines.isNotEmpty) _drawSnapLines(canvas);
    if (ghostRect != null) _drawGhost(canvas, ghostRect!, showDimensions: true);
    for (final r in additionalGhostRects) {
      _drawGhost(canvas, r, showDimensions: false);
    }
    if (marqueeRect != null) _drawMarquee(canvas, marqueeRect!);
    // §8.4 — ghost corner handles on hovered (non-selected) room.
    if (hoveredRoom != null && hoveredRoom != selectedRoom) {
      _drawHoverHandles(canvas, hoveredRoom!);
    }
    if (selectedRoom != null && showHandles) {
      _drawHandles(canvas, selectedRoom!);
    }
    // §8.3 — selection confirmation pulse ring.
    if (selectedRoom != null && selectionPulse > 0.001) {
      _drawSelectionPulse(canvas, selectedRoom!, selectionPulse);
    }
    if (ghostDoorWall != null && ghostDoorPosition != null) {
      _drawDoorGhost(canvas, ghostDoorWall!, ghostDoorPosition!);
    }
    if (ghostWindowWall != null && ghostWindowPosition != null) {
      _drawWindowGhost(canvas, ghostWindowWall!, ghostWindowPosition!);
    }
    if (selectedWindow != null && selectedWindowWall != null) {
      _drawWindowHandles(canvas, selectedWindow!, selectedWindowWall!);
    }
    if (boundaryInProgress.isNotEmpty) {
      _drawBoundaryGhost(canvas);
    }
    if (zoneGhostPoints != null && zoneGhostPoints!.length >= 2) {
      _drawZoneGhost(canvas, zoneGhostPoints!);
    }
    if (selectedZone != null && zoneGhostPoints == null) {
      _drawZoneHandles(canvas, selectedZone!);
    }
    if (measureStart != null) {
      _drawMeasurement(canvas, measureStart!, measureEnd ?? measureGhost);
    }

    canvas.restore();
  }

  void _drawGhost(Canvas canvas, Rect2D r, {required bool showDimensions}) {
    final rect = Rect.fromLTWH(r.x, r.y, r.width, r.height);
    canvas.drawRect(
      rect,
      Paint()
        ..color =
            colors.roomFill.withValues(alpha: isMovingGhost ? 0.6 : 0.4),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = colors.selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 / zoom,
    );

    if (!showDimensions) return;

    // Live dimension labels.
    final labelOffset = 200.0 / zoom;
    final fontSize = 12.0 / zoom;
    final dimColor = colors.selectionColor;

    CanvasPainterUtils.paintCentredText(
      canvas,
      CanvasPainterUtils.formatMm(r.width),
      Offset(r.x + r.width / 2, r.bottom + labelOffset),
      fontSize: fontSize,
      color: dimColor,
      bold: true,
    );
    CanvasPainterUtils.paintRotatedText(
      canvas,
      CanvasPainterUtils.formatMm(r.height),
      Offset(r.right + labelOffset, r.y + r.height / 2),
      fontSize: fontSize,
      color: dimColor,
      bold: true,
    );
  }

  void _drawHandles(Canvas canvas, Room room) {
    final r = AppConstants.resizeHandleSizePx / zoom;
    final positions = HitTester.handlePositions(room.bounds);

    final fillPaint = Paint()
      ..color = colors.canvasBackground
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = colors.selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;

    for (final p in positions.values) {
      final rect = Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: r * 2,
        height: r * 2,
      );
      canvas.drawRect(rect, fillPaint);
      canvas.drawRect(rect, strokePaint);
    }
  }

  void _drawDoorGhost(Canvas canvas, Wall wall, double position) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final center = basis.pointAt(wall.segment, position);
    final hw = ghostDoorWidthMm / 2;

    final hx = center.x - hw * basis.wdx;
    final hy = center.y - hw * basis.wdy;
    final fx = center.x + hw * basis.wdx;
    final fy = center.y + hw * basis.wdy;
    // Flip perpendicular direction based on inferred swing so the arc opens
    // into the room rather than through the wall.
    final swingSign = ghostDoorSwing == DoorSwing.left ? 1.0 : -1.0;
    final lx = hx + ghostDoorWidthMm * swingSign * basis.pdx;
    final ly = hy + ghostDoorWidthMm * swingSign * basis.pdy;

    final startAngle = math.atan2(fy - hy, fx - hx);
    final sweep = CanvasPainterUtils.normalizeAngle(
        math.atan2(ly - hy, lx - hx) - startAngle);

    final ghostPaint = Paint()
      ..color = colors.doorColor.withValues(alpha: 0.5)
      ..strokeWidth = 2.0 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(hx, hy), Offset(lx, ly), ghostPaint);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(hx, hy),
        width: ghostDoorWidthMm * 2,
        height: ghostDoorWidthMm * 2,
      ),
      startAngle,
      sweep,
      false,
      ghostPaint,
    );
  }

  void _drawWindowGhost(Canvas canvas, Wall wall, double position) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final center = basis.pointAt(wall.segment, position);
    final hw = ghostWindowWidthMm / 2;
    final ht = wall.thickness / 2;

    final osx = center.x - hw * basis.wdx;
    final osy = center.y - hw * basis.wdy;
    final oex = center.x + hw * basis.wdx;
    final oey = center.y + hw * basis.wdy;

    // Filled opening rectangle so the ghost is clearly visible against the wall.
    final openingPath = Path()
      ..moveTo(osx - ht * basis.pdx, osy - ht * basis.pdy)
      ..lineTo(oex - ht * basis.pdx, oey - ht * basis.pdy)
      ..lineTo(oex + ht * basis.pdx, oey + ht * basis.pdy)
      ..lineTo(osx + ht * basis.pdx, osy + ht * basis.pdy)
      ..close();

    canvas.drawPath(
      openingPath,
      Paint()
        ..color = colors.windowColor.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );

    // Frame lines at the two wall faces.
    final framePaint = Paint()
      ..color = colors.windowColor.withValues(alpha: 0.9)
      ..strokeWidth = 2.0 / zoom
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

    // Centre glass line.
    canvas.drawLine(
      Offset(osx, osy),
      Offset(oex, oey),
      Paint()
        ..color = colors.windowColor.withValues(alpha: 0.6)
        ..strokeWidth = 1.0 / zoom
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt,
    );

    // Width label just outside the wall on the perpendicular side.
    final labelOffset = (ht + 160.0 / zoom);
    CanvasPainterUtils.paintCentredText(
      canvas,
      CanvasPainterUtils.formatMm(ghostWindowWidthMm),
      Offset(
        center.x + labelOffset * basis.pdx,
        center.y + labelOffset * basis.pdy,
      ),
      fontSize: 12.0 / zoom,
      color: colors.windowColor,
      bold: true,
    );
  }

  void _drawMarquee(Canvas canvas, Rect2D r) {
    final rect = Rect.fromLTWH(r.x, r.y, r.width, r.height);
    canvas.drawRect(
      rect,
      Paint()
        ..color = colors.selectionColor.withValues(alpha: 0.08)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = colors.selectionColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / zoom,
    );
  }

  void _drawWindowHandles(Canvas canvas, FloorWindow window, Wall wall) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final center = basis.pointAt(wall.segment, window.positionAlongWall);
    final hw = window.widthMm / 2;
    final startPt = Point2D(center.x - hw * basis.wdx, center.y - hw * basis.wdy);
    final endPt = Point2D(center.x + hw * basis.wdx, center.y + hw * basis.wdy);

    final r = AppConstants.resizeHandleSizePx / zoom;
    final fillPaint = Paint()
      ..color = colors.canvasBackground
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = colors.selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;

    for (final pt in [startPt, endPt]) {
      final rect = Rect.fromCenter(
        center: Offset(pt.x, pt.y),
        width: r * 2,
        height: r * 2,
      );
      canvas.drawRect(rect, fillPaint);
      canvas.drawRect(rect, strokePaint);
    }
  }

  /// §8.3 — Draws a ripple ring that expands and fades outward from the
  /// selected room to confirm the selection event.
  /// [t] goes 0 → 1 over the animation duration (AnimationController forward).
  void _drawSelectionPulse(Canvas canvas, Room room, double t) {
    final expansion = t * 40.0 / zoom;
    final opacity = (1.0 - t).clamp(0.0, 1.0);
    final b = room.bounds;
    canvas.drawRect(
      Rect.fromLTWH(
        b.x - expansion,
        b.y - expansion,
        b.width + expansion * 2,
        b.height + expansion * 2,
      ),
      Paint()
        ..color = colors.selectionColor.withValues(alpha: opacity * 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.0 - t * 1.5) / zoom,
    );
  }

  /// §8.4 — Draws the four corner handles at reduced opacity when a room is
  /// hovered but not yet selected, signalling that it is resizable.
  void _drawHoverHandles(Canvas canvas, Room room) {
    final r = AppConstants.resizeHandleSizePx / zoom;
    const corners = {
      ResizeHandle.topLeft,
      ResizeHandle.topRight,
      ResizeHandle.bottomRight,
      ResizeHandle.bottomLeft,
    };
    final allPositions = HitTester.handlePositions(room.bounds);

    final fillPaint = Paint()
      ..color = colors.canvasBackground.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = colors.selectionColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;

    for (final handle in corners) {
      final p = allPositions[handle]!;
      final rect = Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: r * 2,
        height: r * 2,
      );
      canvas.drawRect(rect, fillPaint);
      canvas.drawRect(rect, strokePaint);
    }
  }

  // ── Measurement tool ────────────────────────────────────────────────────────

  void _drawMeasurement(Canvas canvas, Point2D start, Point2D? end) {
    final dotPaint = Paint()
      ..color = colors.snapLineColor
      ..style = PaintingStyle.fill;
    final r = 4.0 / zoom;

    // Start dot.
    canvas.drawCircle(Offset(start.x, start.y), r, dotPaint);

    if (end == null) return;

    // Dashed line from start to end.
    final linePaint = Paint()
      ..color = colors.snapLineColor
      ..strokeWidth = 1.5 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final dx = end.x - start.x;
    final dy = end.y - start.y;
    final distMm = math.sqrt(dx * dx + dy * dy);

    if (distMm > AppConstants.degenerateEpsilonMm) {
      final nx = dx / distMm;
      final ny = dy / distMm;
      final dashMm = 8.0 / zoom;
      final gapMm = 5.0 / zoom;
      var t = 0.0;
      var drawing = true;
      while (t < distMm) {
        final segLen = drawing ? dashMm : gapMm;
        final t2 = (t + segLen).clamp(0.0, distMm);
        if (drawing) {
          canvas.drawLine(
            Offset(start.x + nx * t, start.y + ny * t),
            Offset(start.x + nx * t2, start.y + ny * t2),
            linePaint,
          );
        }
        t += segLen;
        drawing = !drawing;
      }
    }

    // End dot.
    canvas.drawCircle(Offset(end.x, end.y), r, dotPaint);

    if (distMm < AppConstants.degenerateEpsilonMm) return;

    // Distance label at midpoint.
    final label = _formatDistance(distMm);
    final fontSize = 13.0 / zoom;
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: colors.canvasBackground,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final mid = Offset((start.x + end.x) / 2, (start.y + end.y) / 2);
    final padH = 6.0 / zoom;
    final padV = 3.0 / zoom;
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: mid,
        width: tp.width + padH * 2,
        height: tp.height + padV * 2,
      ),
      Radius.circular(4.0 / zoom),
    );
    canvas.drawRRect(bgRect, Paint()..color = colors.snapLineColor);
    tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
  }

  static String _formatDistance(double mm) {
    if (mm >= 1000) {
      final m = mm / 1000;
      return '${m.toStringAsFixed(2)} m';
    }
    return '${mm.toStringAsFixed(0)} mm';
  }

  void _drawBoundaryGhost(Canvas canvas) {
    final linePaint = Paint()
      ..color = colors.softBoundaryColor.withValues(alpha: 0.8)
      ..strokeWidth = 1.5 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Draw committed segments.
    for (int i = 0; i < boundaryInProgress.length - 1; i++) {
      canvas.drawLine(
        Offset(boundaryInProgress[i].x, boundaryInProgress[i].y),
        Offset(boundaryInProgress[i + 1].x, boundaryInProgress[i + 1].y),
        linePaint,
      );
    }

    // Ghost line from last committed point to cursor.
    if (boundaryGhostEnd != null) {
      canvas.drawLine(
        Offset(boundaryInProgress.last.x, boundaryInProgress.last.y),
        Offset(boundaryGhostEnd!.x, boundaryGhostEnd!.y),
        Paint()
          ..color = colors.softBoundaryColor.withValues(alpha: 0.35)
          ..strokeWidth = 1.0 / zoom
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    // Dot at each committed point.
    final dotPaint = Paint()
      ..color = colors.softBoundaryColor
      ..style = PaintingStyle.fill;
    for (final pt in boundaryInProgress) {
      canvas.drawCircle(Offset(pt.x, pt.y), 3.0 / zoom, dotPaint);
    }
  }

  void _drawSnapLines(Canvas canvas) {
    final paint = Paint()
      ..color = colors.snapLineColor
      ..strokeWidth = 1.0 / zoom
      ..style = PaintingStyle.stroke;

    for (final seg in snapLines) {
      canvas.drawLine(
        Offset(seg.start.x, seg.start.y),
        Offset(seg.end.x, seg.end.y),
        paint,
      );
    }
  }

  /// Ghost overlay drawn while dragging a zone body or vertex.
  void _drawZoneGhost(Canvas canvas, List<Point2D> pts) {
    final linePaint = Paint()
      ..color = colors.selectionColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.5 / zoom
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()..moveTo(pts[0].x, pts[0].y);
    for (int i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].x, pts[i].y);
    }
    canvas.drawPath(path, linePaint);
    // Vertex dots.
    final dotPaint = Paint()
      ..color = colors.selectionColor
      ..style = PaintingStyle.fill;
    final count = (pts.length > 1 && pts.first == pts.last)
        ? pts.length - 1
        : pts.length;
    for (int i = 0; i < count; i++) {
      canvas.drawCircle(Offset(pts[i].x, pts[i].y), 4.0 / zoom, dotPaint);
    }
  }

  /// Vertex handle circles drawn on the selected zone when idle.
  void _drawZoneHandles(Canvas canvas, SoftBoundary zone) {
    if (zone.points.length < 2) return;
    final r = AppConstants.resizeHandleSizePx / zoom;
    final fillPaint = Paint()
      ..color = colors.canvasBackground
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = colors.selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / zoom;

    final count = (zone.points.length > 1 &&
            zone.points.first == zone.points.last)
        ? zone.points.length - 1
        : zone.points.length;
    for (int i = 0; i < count; i++) {
      final p = zone.points[i];
      canvas.drawCircle(Offset(p.x, p.y), r, fillPaint);
      canvas.drawCircle(Offset(p.x, p.y), r, strokePaint);
    }
  }

  @override
  bool shouldRepaint(OverlayPainter old) =>
      ghostRect != old.ghostRect ||
      !identical(selectedRoom, old.selectedRoom) ||
      isMovingGhost != old.isMovingGhost ||
      showHandles != old.showHandles ||
      !identical(ghostDoorWall, old.ghostDoorWall) ||
      ghostDoorPosition != old.ghostDoorPosition ||
      ghostDoorWidthMm != old.ghostDoorWidthMm ||
      ghostDoorSwing != old.ghostDoorSwing ||
      !identical(ghostWindowWall, old.ghostWindowWall) ||
      ghostWindowPosition != old.ghostWindowPosition ||
      ghostWindowWidthMm != old.ghostWindowWidthMm ||
      !identical(additionalGhostRects, old.additionalGhostRects) ||
      marqueeRect != old.marqueeRect ||
      !identical(selectedWindow, old.selectedWindow) ||
      !identical(selectedWindowWall, old.selectedWindowWall) ||
      !identical(boundaryInProgress, old.boundaryInProgress) ||
      boundaryGhostEnd != old.boundaryGhostEnd ||
      selectionPulse != old.selectionPulse ||
      !identical(hoveredRoom, old.hoveredRoom) ||
      !identical(selectedZone, old.selectedZone) ||
      !identical(zoneGhostPoints, old.zoneGhostPoints) ||
      !identical(snapLines, old.snapLines) ||
      measureStart != old.measureStart ||
      measureEnd != old.measureEnd ||
      measureGhost != old.measureGhost ||
      zoom != old.zoom ||
      panOffset != old.panOffset ||
      !identical(colors, old.colors);
}
