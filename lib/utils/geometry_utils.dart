import 'dart:math';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import '../models/enums.dart';
import '../models/geometry.dart';
import '../models/wall.dart';
import 'constants.dart';

/// Orthonormal basis of a wall segment: along-wall and perpendicular unit
/// vectors, plus the segment length.
///
/// Computed once by [GeometryUtils.wallBasis] and reused wherever door/window
/// geometry needs to be calculated or rendered.
class WallBasis {
  /// Total length of the segment in mm.
  final double length;

  /// Unit vector in the along-wall direction (from start → end).
  final double wdx;
  final double wdy;

  /// Unit vector perpendicular to the wall (CCW 90° of [wdx, wdy]).
  final double pdx;
  final double pdy;

  const WallBasis({
    required this.length,
    required this.wdx,
    required this.wdy,
    required this.pdx,
    required this.pdy,
  });

  /// mm-space point at normalised position [t] along [seg].
  Point2D pointAt(Segment seg, double t) => Point2D(
        seg.start.x + t * length * wdx,
        seg.start.y + t * length * wdy,
      );
}

abstract final class GeometryUtils {
  /// Distance from [point] to the nearest point on [segment] (clamped).
  static double pointToSegmentDistance(Point2D point, Segment segment) {
    final dx = segment.end.x - segment.start.x;
    final dy = segment.end.y - segment.start.y;
    final lenSq = dx * dx + dy * dy;
    if (lenSq == 0) return point.distanceTo(segment.start);
    final t = ((point.x - segment.start.x) * dx +
                (point.y - segment.start.y) * dy) /
        lenSq;
    final tc = t.clamp(0.0, 1.0);
    return point.distanceTo(
      Point2D(segment.start.x + tc * dx, segment.start.y + tc * dy),
    );
  }

  /// Normalised t value of the projection of [point] onto [segment] (unclamped).
  static double projectOntoSegment(Point2D point, Segment segment) {
    final dx = segment.end.x - segment.start.x;
    final dy = segment.end.y - segment.start.y;
    final lenSq = dx * dx + dy * dy;
    if (lenSq == 0) return 0;
    return ((point.x - segment.start.x) * dx +
            (point.y - segment.start.y) * dy) /
        lenSq;
  }

  /// Returns the orthonormal basis of [seg], or null if [seg] is degenerate
  /// (length < [AppConstants.degenerateEpsilonMm]).
  ///
  /// Use this instead of manually computing wdx/wdy/pdx/pdy in multiple places.
  static WallBasis? wallBasis(Segment seg) {
    final length = seg.length;
    if (length < AppConstants.degenerateEpsilonMm) {
      if (kDebugMode) {
        debugPrint(
          'GeometryUtils.wallBasis: degenerate wall segment '
          '(length=${length.toStringAsFixed(2)} mm) — rendering skipped.',
        );
      }
      return null;
    }
    final wdx = (seg.end.x - seg.start.x) / length;
    final wdy = (seg.end.y - seg.start.y) / length;
    return WallBasis(
      length: length,
      wdx: wdx,
      wdy: wdy,
      pdx: -wdy,
      pdy: wdx,
    );
  }

  /// Returns the normalised position (0–1) of [mm] projected and clamped onto
  /// [wallSeg] so that an opening of [widthMm] fits entirely within the wall.
  ///
  /// Returns 0.5 (centred) if the wall is shorter than the opening width or
  /// degenerate, rather than producing inverted clamp bounds.
  static double clampOpeningPosition(
    Point2D mm,
    Segment wallSeg,
    double widthMm,
  ) {
    final wallLength = wallSeg.length;
    if (wallLength < AppConstants.degenerateEpsilonMm) return 0.5;
    // If the opening is wider than the wall there is no valid clamped position;
    // centre it so at least it renders sensibly.
    if (widthMm >= wallLength) return 0.5;
    final t = projectOntoSegment(mm, wallSeg);
    final hw = widthMm / 2;
    return t.clamp(hw / wallLength, 1.0 - hw / wallLength);
  }

  /// Overlap length of two 1-D intervals. Returns 0 if they don't overlap.
  static double overlap1D(
    double aMin,
    double aMax,
    double bMin,
    double bMax,
  ) =>
      max(0, min(aMax, bMax) - max(aMin, bMin));

  /// Rect from two arbitrary (possibly unordered) corner points.
  static Rect2D rectFromPoints(Point2D a, Point2D b) => Rect2D(
        x: min(a.x, b.x),
        y: min(a.y, b.y),
        width: (a.x - b.x).abs(),
        height: (a.y - b.y).abs(),
      );

  /// Returns +1 if [basis]'s perpendicular vector points outward from [wall]'s
  /// room (i.e. away from the interior), or −1 if it points inward.
  ///
  /// Used by sunlight geometry and sun-hours calculations to determine which
  /// walls face the sun. Falls back to +1 for internal walls or walls with
  /// unparseable IDs.
  static double wallOutwardSign(Wall wall, WallBasis basis) {
    final side = Wall.parseSideFromExternalId(wall.id);
    if (side == null) return 1.0;
    final (exDx, exDy) = switch (side) {
      RoomSide.top    => (0.0, -1.0),
      RoomSide.right  => (1.0,  0.0),
      RoomSide.bottom => (0.0,  1.0),
      RoomSide.left   => (-1.0, 0.0),
    };
    return (basis.pdx * exDx + basis.pdy * exDy) >= 0 ? 1.0 : -1.0;
  }
}
