import 'dart:math';
import '../models/geometry.dart';
import '../models/room.dart';
import '../config/app_config.dart';

class SnapEngine {
  SnapEngine._();

  // ─── Public API ─────────────────────────────────────────────────────────────

  /// Snap a free corner [point] while drawing a new room.
  ///
  /// [anchor] is the fixed opposite corner (established on pointer-down).
  /// The method first snaps to the grid, then overrides with edge-to-edge snap
  /// if a nearby room edge is within [config.snapToleranceMm].
  static Point2D snapPoint(
    Point2D point,
    Point2D anchor,
    List<Room> rooms,
    AppConfig config,
  ) =>
      snapPointWithLines(point, anchor, rooms, config).$1;

  /// Like [snapPoint] but also returns the alignment guide lines (mm-space)
  /// indicating which edges caused the snap.
  static (Point2D, List<Segment>) snapPointWithLines(
    Point2D point,
    Point2D anchor,
    List<Room> rooms,
    AppConfig config,
  ) {
    var x = _grid(point.x, config.gridSizeMm);
    var y = _grid(point.y, config.gridSizeMm);
    final tol = config.snapToleranceMm;
    final alignTol = config.alignmentToleranceMm;

    Room? xSnapRoom;
    double? xSnapValue;
    Room? ySnapRoom;
    double? ySnapValue;

    final xMin = min(anchor.x, x);
    final xMax = max(anchor.x, x);
    final yMin = min(anchor.y, y);
    final yMax = max(anchor.y, y);

    for (final room in rooms) {
      final b = room.bounds;
      for (final edge in [b.x, b.right]) {
        if ((x - edge).abs() < tol &&
            _overlap(yMin, yMax, b.y, b.bottom, alignTol)) {
          if (xSnapRoom == null || (x - edge).abs() < (x - xSnapValue!).abs()) {
            x = edge;
            xSnapRoom = room;
            xSnapValue = edge;
          }
          break;
        }
      }
      for (final edge in [b.y, b.bottom]) {
        if ((y - edge).abs() < tol &&
            _overlap(xMin, xMax, b.x, b.right, alignTol)) {
          if (ySnapRoom == null || (y - edge).abs() < (y - ySnapValue!).abs()) {
            y = edge;
            ySnapRoom = room;
            ySnapValue = edge;
          }
          break;
        }
      }
    }

    final snapped = Point2D(x, y);
    final lines = <Segment>[];

    if (xSnapRoom != null && xSnapValue != null) {
      final drawYMin = min(anchor.y, y);
      final drawYMax = max(anchor.y, y);
      final lineYMin = min(drawYMin, xSnapRoom.bounds.y);
      final lineYMax = max(drawYMax, xSnapRoom.bounds.bottom);
      lines.add(Segment(Point2D(xSnapValue, lineYMin), Point2D(xSnapValue, lineYMax)));
    }
    if (ySnapRoom != null && ySnapValue != null) {
      final drawXMin = min(anchor.x, x);
      final drawXMax = max(anchor.x, x);
      final lineXMin = min(drawXMin, ySnapRoom.bounds.x);
      final lineXMax = max(drawXMax, ySnapRoom.bounds.right);
      lines.add(Segment(Point2D(lineXMin, ySnapValue), Point2D(lineXMax, ySnapValue)));
    }

    return (snapped, lines);
  }

  /// Snap a moved rect while preserving its size.
  ///
  /// First snaps the top-left corner to the grid, then picks the closest
  /// edge-to-edge snap candidate along each axis independently.
  /// [others] should exclude the room being moved.
  static Rect2D snapMoveRect(
    Rect2D proposed,
    List<Room> others,
    AppConfig config,
  ) =>
      snapMoveRectWithLines(proposed, others, config).$1;

  /// Like [snapMoveRect] but also returns the alignment guide lines (mm-space).
  static (Rect2D, List<Segment>) snapMoveRectWithLines(
    Rect2D proposed,
    List<Room> others,
    AppConfig config,
  ) {
    final gx = _grid(proposed.x, config.gridSizeMm);
    final gy = _grid(proposed.y, config.gridSizeMm);
    final w = proposed.width;
    final h = proposed.height;
    final tol = config.snapToleranceMm;
    final alignTol = config.alignmentToleranceMm;

    double? bestDx;
    double? bestDy;
    Room? xSnapRoom;
    Room? ySnapRoom;
    double? xSnapValue;
    double? ySnapValue;

    for (final room in others) {
      final b = room.bounds;
      // Left edge ↔ other's right edge
      if ((gx - b.right).abs() < tol &&
          _overlap(gy, gy + h, b.y, b.bottom, alignTol)) {
        final d = b.right - gx;
        if (bestDx == null || d.abs() < bestDx.abs()) {
          bestDx = d;
          xSnapRoom = room;
          xSnapValue = b.right;
        }
      }
      // Right edge ↔ other's left edge
      if ((gx + w - b.x).abs() < tol &&
          _overlap(gy, gy + h, b.y, b.bottom, alignTol)) {
        final d = b.x - w - gx;
        if (bestDx == null || d.abs() < bestDx.abs()) {
          bestDx = d;
          xSnapRoom = room;
          xSnapValue = b.x;
        }
      }
      // Top edge ↔ other's bottom edge
      if ((gy - b.bottom).abs() < tol &&
          _overlap(gx, gx + w, b.x, b.right, alignTol)) {
        final d = b.bottom - gy;
        if (bestDy == null || d.abs() < bestDy.abs()) {
          bestDy = d;
          ySnapRoom = room;
          ySnapValue = b.bottom;
        }
      }
      // Bottom edge ↔ other's top edge
      if ((gy + h - b.y).abs() < tol &&
          _overlap(gx, gx + w, b.x, b.right, alignTol)) {
        final d = b.y - h - gy;
        if (bestDy == null || d.abs() < bestDy.abs()) {
          bestDy = d;
          ySnapRoom = room;
          ySnapValue = b.y;
        }
      }
    }

    final snappedX = gx + (bestDx ?? 0);
    final snappedY = gy + (bestDy ?? 0);
    final snapped = Rect2D(x: snappedX, y: snappedY, width: w, height: h);

    final lines = <Segment>[];
    if (xSnapRoom != null && xSnapValue != null) {
      final lineYMin = min(snapped.y, xSnapRoom.bounds.y);
      final lineYMax = max(snapped.bottom, xSnapRoom.bounds.bottom);
      lines.add(Segment(Point2D(xSnapValue, lineYMin), Point2D(xSnapValue, lineYMax)));
    }
    if (ySnapRoom != null && ySnapValue != null) {
      final lineXMin = min(snapped.x, ySnapRoom.bounds.x);
      final lineXMax = max(snapped.right, ySnapRoom.bounds.right);
      lines.add(Segment(Point2D(lineXMin, ySnapValue), Point2D(lineXMax, ySnapValue)));
    }

    return (snapped, lines);
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  static double _grid(double v, double size) => (v / size).round() * size;

  /// Returns true when intervals [aMin, aMax] and [bMin, bMax] overlap,
  /// extended by [tolerance] on each side.
  static bool _overlap(
    double aMin,
    double aMax,
    double bMin,
    double bMax,
    double tolerance,
  ) =>
      aMin < bMax + tolerance && aMax > bMin - tolerance;
}
