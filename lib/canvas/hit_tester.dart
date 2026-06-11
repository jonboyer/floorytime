import 'dart:math';

import 'package:flutter/material.dart';
import '../models/door.dart';
import '../models/enums.dart';
import '../models/floor_window.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../models/soft_boundary.dart';
import '../models/wall.dart';
import '../utils/constants.dart';
import '../utils/geometry_utils.dart';
import 'canvas_painter_utils.dart';

// ─── HitTestResult ────────────────────────────────────────────────────────────

/// The result of a canvas hit test.  Priority order in [HitTester.hitTest]:
/// door > window > wall > soft boundary > room.
sealed class HitTestResult {}

/// A door opening was hit.
final class HitDoor extends HitTestResult {
  final Door door;

  /// The wall the door is attached to (needed for move operations).
  final Wall wall;
  HitDoor(this.door, this.wall);
}

/// A window opening was hit.
final class HitWindow extends HitTestResult {
  final FloorWindow window;

  /// The wall the window is attached to (needed for move operations).
  final Wall wall;
  HitWindow(this.window, this.wall);
}

/// An internal shared wall was hit.
final class HitWall extends HitTestResult {
  final Wall wall;
  HitWall(this.wall);
}

/// A soft boundary polyline was hit.
final class HitSoftBoundary extends HitTestResult {
  final SoftBoundary boundary;
  HitSoftBoundary(this.boundary);
}

/// A room body was hit.
final class HitRoom extends HitTestResult {
  final Room room;
  HitRoom(this.room);
}

/// A resize handle of the currently selected room was hit.
final class HitResizeHandle extends HitTestResult {
  final Room room;
  final ResizeHandle handle;
  HitResizeHandle(this.room, this.handle);
}

// ─── ResizeHandle ─────────────────────────────────────────────────────────────

/// The eight resize handles around a selected room.
enum ResizeHandle {
  topLeft,
  top,
  topRight,
  right,
  bottomRight,
  bottom,
  bottomLeft,
  left,
}

/// Geometry of a door symbol: the positions and arc angles needed to draw it.
class DoorGeo {
  final Point2D hinge;
  final Point2D leafEnd;
  final double startAngle;
  final double sweepAngle;

  const DoorGeo({
    required this.hinge,
    required this.leafEnd,
    required this.startAngle,
    required this.sweepAngle,
  });
}

abstract final class HitTester {
  /// Returns the first room whose bounds contain [point] (mm-space).
  static Room? roomAtPoint(Point2D point, List<Room> rooms) {
    for (final room in rooms.reversed) {
      if (room.bounds.contains(point)) return room;
    }
    return null;
  }

  /// The mm-space position of each resize handle for [bounds].
  ///
  /// Used by both the hit-tester and the overlay painter so the 8 positions
  /// are computed in one place and never duplicated.
  static Map<ResizeHandle, Point2D> handlePositions(Rect2D bounds) {
    final b = bounds;
    return {
      ResizeHandle.topLeft:     Point2D(b.x,              b.y),
      ResizeHandle.top:         Point2D(b.x + b.width / 2, b.y),
      ResizeHandle.topRight:    Point2D(b.right,           b.y),
      ResizeHandle.right:       Point2D(b.right,           b.y + b.height / 2),
      ResizeHandle.bottomRight: Point2D(b.right,           b.bottom),
      ResizeHandle.bottom:      Point2D(b.x + b.width / 2, b.bottom),
      ResizeHandle.bottomLeft:  Point2D(b.x,              b.bottom),
      ResizeHandle.left:        Point2D(b.x,              b.y + b.height / 2),
    };
  }

  /// Returns the resize handle under [point] for [room], or null.
  ///
  /// [zoom] is the current canvas zoom (px/mm) used to compute the handle
  /// hit area in mm-space: `handleRadius = hitTolerancePx / zoom`.
  static ResizeHandle? resizeHandleAtPoint(
    Point2D point,
    Room room,
    double zoom,
  ) {
    final r = AppConstants.hitTolerancePx / zoom;
    for (final entry in handlePositions(room.bounds).entries) {
      if (point.distanceTo(entry.value) <= r) return entry.key;
    }
    return null;
  }

  /// Compute the new room bounds after dragging [handle] by [delta] (mm).
  static Rect2D applyResize(
    Rect2D original,
    ResizeHandle handle,
    Point2D delta,
  ) {
    var x = original.x;
    var y = original.y;
    var right = original.right;
    var bottom = original.bottom;

    switch (handle) {
      case ResizeHandle.topLeft:
        x += delta.x;
        y += delta.y;
      case ResizeHandle.top:
        y += delta.y;
      case ResizeHandle.topRight:
        right += delta.x;
        y += delta.y;
      case ResizeHandle.right:
        right += delta.x;
      case ResizeHandle.bottomRight:
        right += delta.x;
        bottom += delta.y;
      case ResizeHandle.bottom:
        bottom += delta.y;
      case ResizeHandle.bottomLeft:
        x += delta.x;
        bottom += delta.y;
      case ResizeHandle.left:
        x += delta.x;
    }

    // Enforce minimum room size.
    const minSize = AppConstants.minRoomSizeMm;
    if (right - x < minSize) {
      final isLeftHandle = handle == ResizeHandle.left ||
          handle == ResizeHandle.topLeft ||
          handle == ResizeHandle.bottomLeft;
      if (isLeftHandle) {
        x = right - minSize;
      } else {
        right = x + minSize;
      }
    }
    if (bottom - y < minSize) {
      final isTopHandle = handle == ResizeHandle.top ||
          handle == ResizeHandle.topLeft ||
          handle == ResizeHandle.topRight;
      if (isTopHandle) {
        y = bottom - minSize;
      } else {
        bottom = y + minSize;
      }
    }

    return Rect2D(x: x, y: y, width: right - x, height: bottom - y);
  }

  /// Returns the nearest **external** [Wall] within window-placement tolerance
  /// of [point], or null. Uses a 3× larger tolerance to make snapping easy.
  static Wall? nearestExternalWallAtPoint(
    Point2D point,
    List<Wall> walls,
    double zoom,
  ) {
    final tol = AppConstants.hitTolerancePx * 3 / zoom;
    Wall? best;
    double bestDist = double.infinity;
    for (final wall in walls) {
      if (!wall.isExternal) continue;
      final d = GeometryUtils.pointToSegmentDistance(point, wall.segment);
      if (d < tol && d < bestDist) {
        bestDist = d;
        best = wall;
      }
    }
    return best;
  }

  /// Returns the nearest [Wall] (any type) within door-placement tolerance of
  /// [point], or null. Uses a 3× larger tolerance than selection to make it
  /// easy to snap to walls when placing doors.
  static Wall? nearestWallAtPoint(
    Point2D point,
    List<Wall> walls,
    double zoom,
  ) {
    final tol = AppConstants.hitTolerancePx * 3 / zoom;
    Wall? best;
    double bestDist = double.infinity;
    for (final wall in walls) {
      final d = GeometryUtils.pointToSegmentDistance(point, wall.segment);
      if (d < tol && d < bestDist) {
        bestDist = d;
        best = wall;
      }
    }
    return best;
  }

  /// Returns 0 if [point] is near the start-end handle of [window], 1 if near
  /// the end-end handle, or null if neither.  Uses a slightly larger tolerance
  /// than the standard hit test so handles are easy to grab.
  static int? windowResizeHandleAtPoint(
    Point2D point,
    FloorWindow window,
    Segment wallSeg,
    double zoom,
  ) {
    final basis = GeometryUtils.wallBasis(wallSeg);
    if (basis == null) return null;
    final center = basis.pointAt(wallSeg, window.positionAlongWall);
    final hw = window.widthMm / 2;
    final startPt =
        Point2D(center.x - hw * basis.wdx, center.y - hw * basis.wdy);
    final endPt =
        Point2D(center.x + hw * basis.wdx, center.y + hw * basis.wdy);
    final tol = AppConstants.resizeHandleSizePx * 1.5 / zoom;
    if (point.distanceTo(startPt) <= tol) return 0;
    if (point.distanceTo(endPt) <= tol) return 1;
    return null;
  }

  /// Returns the [Door] whose symbol (leaf line or swing arc for hinged; track
  /// channel for sliding) is within hit tolerance of [point].
  ///
  /// [walls] should include the attached doors (as produced by [WallGenerator]).
  static Door? doorAtPoint(Point2D point, List<Wall> walls, double zoom) {
    final tol = AppConstants.hitTolerancePx / zoom;
    for (final wall in walls) {
      for (final door in wall.doors) {
        if (door.type == DoorType.sliding) {
          final span = computeSlidingDoorSpan(door, wall.segment);
          if (span != null &&
              GeometryUtils.pointToSegmentDistance(point, span) < tol) {
            return door;
          }
        } else {
          final geo = computeDoorGeo(door, wall.segment);
          if (geo != null && _doorHit(point, geo, door.widthMm, tol)) {
            return door;
          }
        }
      }
    }
    return null;
  }

  /// Centerline span of a sliding door opening — same geometry as a window.
  /// Used for hit testing and [hitTestAll].
  static Segment? computeSlidingDoorSpan(Door door, Segment wallSeg) {
    final basis = GeometryUtils.wallBasis(wallSeg);
    if (basis == null) return null;
    final center = basis.pointAt(wallSeg, door.positionAlongWall);
    final hw = door.widthMm / 2;
    return Segment(
      Point2D(center.x - hw * basis.wdx, center.y - hw * basis.wdy),
      Point2D(center.x + hw * basis.wdx, center.y + hw * basis.wdy),
    );
  }

  /// Returns true if [point] is inside the door's sector (the pie-slice area
  /// enclosed by the leaf line, the swing arc, and the wall opening).
  static bool _doorHit(Point2D point, DoorGeo geo, double widthMm, double tol) {
    final dx = point.x - geo.hinge.x;
    final dy = point.y - geo.hinge.y;
    final dist = sqrt(dx * dx + dy * dy);
    // Must be within the arc radius (plus a small tolerance for the arc edge).
    if (dist > widthMm + tol) return false;
    // Angle must fall within the sweep.
    var angle = atan2(dy, dx) - geo.startAngle;
    if (geo.sweepAngle >= 0) {
      angle = angle % (2 * pi);
      if (angle < 0) angle += 2 * pi;
      return angle <= geo.sweepAngle + 0.05;
    } else {
      angle = angle % (2 * pi);
      if (angle > 0) angle -= 2 * pi;
      return angle >= geo.sweepAngle - 0.05;
    }
  }

  /// Returns the [FloorWindow] whose opening span is within hit tolerance of
  /// [point]. Tests against the centerline of the opening.
  static FloorWindow? windowAtPoint(
    Point2D point,
    List<Wall> walls,
    double zoom,
  ) {
    final tol = AppConstants.hitTolerancePx / zoom;
    for (final wall in walls) {
      for (final window in wall.windows) {
        final span = _windowSpan(window, wall.segment);
        if (span == null) continue;
        if (GeometryUtils.pointToSegmentDistance(point, span) < tol) {
          return window;
        }
      }
    }
    return null;
  }

  /// Computes the centerline [Segment] of a window opening along a wall.
  /// Returns null if the wall segment is degenerate.
  static Segment? _windowSpan(FloorWindow window, Segment wallSeg) {
    final basis = GeometryUtils.wallBasis(wallSeg);
    if (basis == null) return null;
    final center = basis.pointAt(wallSeg, window.positionAlongWall);
    final hw = window.widthMm / 2;
    return Segment(
      Point2D(center.x - hw * basis.wdx, center.y - hw * basis.wdy),
      Point2D(center.x + hw * basis.wdx, center.y + hw * basis.wdy),
    );
  }

  /// Returns the closest internal [Wall] within hit tolerance of [point], or null.
  ///
  /// Internal and overlapping walls are eligible for selection.
  /// Plain external walls are considered room boundaries, not user-selectable.
  static Wall? wallAtPoint(Point2D point, List<Wall> walls, double zoom) {
    final tol = AppConstants.hitTolerancePx / zoom;
    Wall? best;
    double bestDist = double.infinity;

    for (final wall in walls) {
      if (!wall.rendersAsInternal) continue;
      final d = GeometryUtils.pointToSegmentDistance(point, wall.segment);
      if (d < tol && d < bestDist) {
        bestDist = d;
        best = wall;
      }
    }
    return best;
  }

  // Caches DoorGeo by Door identity. Door objects are immutable and their wall
  // segment is fixed, so the result is stable for the lifetime of each Door instance.
  // Degenerate-wall nulls are not cached (they are exceptional and rare).
  static final _doorGeoCache = Expando<DoorGeo>();

  /// Computes the door symbol geometry (hinge, leaf end, arc angles).
  ///
  /// Returns null if the wall segment is degenerate (see [AppConstants.degenerateEpsilonMm]).
  /// Shared by [FloorPlanPainter] for rendering and [doorAtPoint] for hit testing.
  static DoorGeo? computeDoorGeo(Door door, Segment wallSeg) {
    final cached = _doorGeoCache[door];
    if (cached != null) return cached;
    final basis = GeometryUtils.wallBasis(wallSeg);
    if (basis == null) return null;

    final center = basis.pointAt(wallSeg, door.positionAlongWall);
    final hw = door.widthMm / 2;

    // Opening start and end along wall.
    final osx = center.x - hw * basis.wdx;
    final osy = center.y - hw * basis.wdy;
    final oex = center.x + hw * basis.wdx;
    final oey = center.y + hw * basis.wdy;

    // Hinge at the "top" (start) or "bottom" (end) of the opening
    final double hx, hy, fx, fy;
    if (door.hinge == DoorHinge.top) {
      hx = osx; hy = osy;
      fx = oex; fy = oey;
    } else {
      hx = oex; hy = oey;
      fx = osx; fy = osy;
    }

    // Swing direction: left → +perp, right → −perp
    final double sx = door.swing == DoorSwing.left ? basis.pdx : -basis.pdx;
    final double sy = door.swing == DoorSwing.left ? basis.pdy : -basis.pdy;

    // Leaf end: where door stands when fully open (perpendicular to wall)
    final lx = hx + door.widthMm * sx;
    final ly = hy + door.widthMm * sy;

    // Arc: quarter circle from free end to leaf end, centred at hinge
    final startAngle = atan2(fy - hy, fx - hx);
    final sweep = CanvasPainterUtils.normalizeAngle(
        atan2(ly - hy, lx - hx) - startAngle);

    final geo = DoorGeo(
      hinge: Point2D(hx, hy),
      leafEnd: Point2D(lx, ly),
      startAngle: startAngle,
      sweepAngle: sweep,
    );
    _doorGeoCache[door] = geo;
    return geo;
  }

  /// Tests [point] against all canvas entities and returns every hit in
  /// priority order (door > window > wall > soft boundary > room).
  ///
  /// Unlike [hitTest], this does **not** stop at the first match.  Used by the
  /// right-click context menu to list all entities at the cursor position.
  static List<HitTestResult> hitTestAll(
    Point2D point,
    List<Room> rooms,
    List<Wall> walls,
    List<SoftBoundary> boundaries,
    double zoom,
  ) {
    final tol = AppConstants.hitTolerancePx / zoom;
    final results = <HitTestResult>[];

    for (final wall in walls) {
      for (final door in wall.doors) {
        if (door.type == DoorType.sliding) {
          final span = computeSlidingDoorSpan(door, wall.segment);
          if (span != null &&
              GeometryUtils.pointToSegmentDistance(point, span) < tol) {
            results.add(HitDoor(door, wall));
          }
        } else {
          final geo = computeDoorGeo(door, wall.segment);
          if (geo != null && _doorHit(point, geo, door.widthMm, tol)) {
            results.add(HitDoor(door, wall));
          }
        }
      }
    }

    for (final wall in walls) {
      for (final window in wall.windows) {
        final span = _windowSpan(window, wall.segment);
        if (span == null) continue;
        if (GeometryUtils.pointToSegmentDistance(point, span) < tol) {
          results.add(HitWindow(window, wall));
        }
      }
    }

    final nearestWall = wallAtPoint(point, walls, zoom);
    if (nearestWall != null) results.add(HitWall(nearestWall));

    final boundary = softBoundaryAtPoint(point, boundaries, zoom);
    if (boundary != null) results.add(HitSoftBoundary(boundary));

    for (final room in rooms.reversed) {
      if (room.bounds.contains(point)) results.add(HitRoom(room));
    }

    return results;
  }

  /// Tests [point] against all canvas entities and returns the highest-priority
  /// hit, or null if nothing was hit.
  ///
  /// Priority: door > window > wall > soft boundary > room.
  ///
  /// The door and window cases carry the containing [Wall] directly to avoid
  /// a secondary `firstWhere` lookup that could fail if the walls list changes.
  static HitTestResult? hitTest(
    Point2D point,
    List<Room> rooms,
    List<Wall> walls,
    List<SoftBoundary> boundaries,
    double zoom, {
    Room? selectedRoom,
  }) {
    // Resize handles take highest priority when a room is selected.
    if (selectedRoom != null) {
      final handle = resizeHandleAtPoint(point, selectedRoom, zoom);
      if (handle != null) return HitResizeHandle(selectedRoom, handle);
    }

    final tol = AppConstants.hitTolerancePx / zoom;

    // Door — single pass returns both the door and its wall.
    for (final wall in walls) {
      for (final door in wall.doors) {
        if (door.type == DoorType.sliding) {
          final span = computeSlidingDoorSpan(door, wall.segment);
          if (span != null &&
              GeometryUtils.pointToSegmentDistance(point, span) < tol) {
            return HitDoor(door, wall);
          }
        } else {
          final geo = computeDoorGeo(door, wall.segment);
          if (geo != null && _doorHit(point, geo, door.widthMm, tol)) {
            return HitDoor(door, wall);
          }
        }
      }
    }

    // Window — single pass returns both the window and its wall.
    for (final wall in walls) {
      for (final window in wall.windows) {
        final span = _windowSpan(window, wall.segment);
        if (span == null) continue;
        if (GeometryUtils.pointToSegmentDistance(point, span) < tol) {
          return HitWindow(window, wall);
        }
      }
    }

    final wall = wallAtPoint(point, walls, zoom);
    if (wall != null) return HitWall(wall);

    final boundary = softBoundaryAtPoint(point, boundaries, zoom);
    if (boundary != null) return HitSoftBoundary(boundary);

    final room = roomAtPoint(point, rooms);
    if (room != null) return HitRoom(room);

    return null;
  }

  /// Returns the index of the nearest vertex of [boundary] within hit
  /// tolerance of [point], or -1 if none.
  ///
  /// For closed polygons the closing duplicate (last == first) is excluded so
  /// callers always get the logical index 0–(n-2).
  static int zoneVertexAtPoint(
    Point2D point,
    SoftBoundary boundary,
    double zoom,
  ) {
    final tol = AppConstants.resizeHandleSizePx * 1.5 / zoom;
    final pts = boundary.points;
    // For closed polygons skip the closing duplicate.
    final count = (pts.length > 1 && pts.first == pts.last)
        ? pts.length - 1
        : pts.length;
    int bestIdx = -1;
    double bestDist = tol;
    for (int i = 0; i < count; i++) {
      final d = point.distanceTo(pts[i]);
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  /// Returns the first [SoftBoundary] whose polyline or interior polygon
  /// contains [point], or null.
  ///
  /// Interior detection uses the even-odd ray-casting rule and only applies
  /// when the boundary forms a closed polygon (≥ 3 points).  Polyline
  /// proximity (within hit tolerance) is checked first so that the line
  /// itself always wins over the interior.
  static SoftBoundary? softBoundaryAtPoint(
    Point2D point,
    List<SoftBoundary> boundaries,
    double zoom,
  ) {
    final tol = AppConstants.hitTolerancePx / zoom;
    for (final b in boundaries) {
      // Line hit (always works, open or closed polyline).
      for (int i = 0; i < b.points.length - 1; i++) {
        final seg = Segment(b.points[i], b.points[i + 1]);
        if (GeometryUtils.pointToSegmentDistance(point, seg) < tol) return b;
      }
      // Interior hit — only for closed polygons (≥ 3 distinct points).
      if (b.points.length >= 3 && _pointInPolygon(point, b.points)) return b;
    }
    return null;
  }

  /// Even-odd ray-casting point-in-polygon test.
  ///
  /// A tiny vertical shift on the test ray breaks ties for points that land
  /// exactly on a horizontal edge, which is common in axis-aligned floor plans.
  static bool _pointInPolygon(Point2D point, List<Point2D> polygon) {
    int crossings = 0;
    final n = polygon.length;
    // Shift the ray slightly upward so a point exactly on a horizontal edge
    // is counted consistently rather than depending on floating-point rounding.
    final py = point.y + 1e-10;
    for (int i = 0; i < n; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % n];
      if ((a.y <= py && b.y > py) || (b.y <= py && a.y > py)) {
        final t = (py - a.y) / (b.y - a.y);
        if (point.x < a.x + t * (b.x - a.x)) crossings++;
      }
    }
    return crossings % 2 != 0;
  }

  /// Mouse cursor to use for a given resize handle.
  static MouseCursor cursorForHandle(ResizeHandle handle) {
    switch (handle) {
      case ResizeHandle.topLeft || ResizeHandle.bottomRight:
        return SystemMouseCursors.resizeUpLeftDownRight;
      case ResizeHandle.topRight || ResizeHandle.bottomLeft:
        return SystemMouseCursors.resizeUpRightDownLeft;
      case ResizeHandle.top || ResizeHandle.bottom:
        return SystemMouseCursors.resizeUpDown;
      case ResizeHandle.left || ResizeHandle.right:
        return SystemMouseCursors.resizeLeftRight;
    }
  }
}
