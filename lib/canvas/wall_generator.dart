import '../models/enums.dart';
import '../utils/constants.dart';
import '../models/floor.dart';
import '../models/geometry.dart';
import '../models/opening.dart';
import '../models/room.dart';
import '../models/wall.dart';

/// Derives the list of [Wall] objects for a [Floor] from its rooms and
/// persisted [DeletedWallRef]s.
///
/// Walls are purely runtime — never serialised.
abstract final class WallGenerator {

  static List<Wall> generate(
      Floor floor, double internalWallThicknessMm, double externalWallThicknessMm) {
    final rooms = floor.rooms;
    if (rooms.isEmpty) return const [];

    final deleted = floor.deletedWallRefs;
    final walls = <Wall>[];

    // ── Step 1: find every shared edge between room pairs ─────────────────
    final sharedEdges = <_SharedEdge>[];
    for (var i = 0; i < rooms.length; i++) {
      for (var j = i + 1; j < rooms.length; j++) {
        final e = _sharedEdge(rooms[i], rooms[j]);
        if (e != null) sharedEdges.add(e);
      }
    }

    // ── Step 2: internal walls (one per non-deleted shared edge) ──────────
    for (final edge in sharedEdges) {
      // Canonical normalisation: smaller roomId is always "A".
      final String roomIdA, roomIdB;
      final RoomSide side;
      if (edge.roomA.id.compareTo(edge.roomB.id) <= 0) {
        roomIdA = edge.roomA.id;
        roomIdB = edge.roomB.id;
        side = edge.sideOfA;
      } else {
        roomIdA = edge.roomB.id;
        roomIdB = edge.roomA.id;
        side = edge.sideOfA.opposite;
      }

      final isDeleted = deleted.any((d) =>
          d.roomIdA == roomIdA && d.roomIdB == roomIdB && d.edgeSide == side);
      if (isDeleted) continue;

      walls.add(Wall(
        id: Wall.internalId(roomIdA, roomIdB, side),
        type: WallType.internal,
        segment: edge.segment,
        thickness: internalWallThicknessMm,
        roomIds: [roomIdA, roomIdB],
        edgeSide: side,
      ));
    }

    // ── Step 3: external walls (each room side minus shared-edge coverage) ─
    final deletedOverlaps = floor.deletedOverlapRefs;
    for (final room in rooms) {
      final b = room.bounds;
      for (final side in RoomSide.values) {
        final covered = _coveredIntervals(room, side, sharedEdges);
        final overlapped = _overlappedIntervals(room, side, rooms, deletedOverlaps);
        _addExternalWalls(
          walls,
          room.id,
          side,
          _sideSegment(b, side),
          covered,
          overlapped,
          internalWallThicknessMm,
          externalWallThicknessMm,
        );
      }
    }

    // ── Step 4: attach persisted doors / windows ──────────────────────────
    return _attachOpenings(walls, floor);
  }

  // ── Shared-edge detection ─────────────────────────────────────────────────

  static _SharedEdge? _sharedEdge(Room a, Room b) {
    final ab = a.bounds;
    final bb = b.bounds;

    // A.right ≈ B.left (vertical wall on A's right)
    if ((ab.right - bb.x).abs() < AppConstants.wallAdjacencyTolMm) {
      final from = ab.y > bb.y ? ab.y : bb.y;
      final to = ab.bottom < bb.bottom ? ab.bottom : bb.bottom;
      if (to - from > AppConstants.wallAdjacencyTolMm) {
        return _SharedEdge(
          roomA: a, roomB: b, sideOfA: RoomSide.right,
          segment: Segment(Point2D(ab.right, from), Point2D(ab.right, to)),
        );
      }
    }

    // A.left ≈ B.right (vertical wall on A's left)
    if ((ab.x - bb.right).abs() < AppConstants.wallAdjacencyTolMm) {
      final from = ab.y > bb.y ? ab.y : bb.y;
      final to = ab.bottom < bb.bottom ? ab.bottom : bb.bottom;
      if (to - from > AppConstants.wallAdjacencyTolMm) {
        return _SharedEdge(
          roomA: a, roomB: b, sideOfA: RoomSide.left,
          segment: Segment(Point2D(ab.x, from), Point2D(ab.x, to)),
        );
      }
    }

    // A.bottom ≈ B.top (horizontal wall on A's bottom)
    if ((ab.bottom - bb.y).abs() < AppConstants.wallAdjacencyTolMm) {
      final from = ab.x > bb.x ? ab.x : bb.x;
      final to = ab.right < bb.right ? ab.right : bb.right;
      if (to - from > AppConstants.wallAdjacencyTolMm) {
        return _SharedEdge(
          roomA: a, roomB: b, sideOfA: RoomSide.bottom,
          segment: Segment(Point2D(from, ab.bottom), Point2D(to, ab.bottom)),
        );
      }
    }

    // A.top ≈ B.bottom (horizontal wall on A's top)
    if ((ab.y - bb.bottom).abs() < AppConstants.wallAdjacencyTolMm) {
      final from = ab.x > bb.x ? ab.x : bb.x;
      final to = ab.right < bb.right ? ab.right : bb.right;
      if (to - from > AppConstants.wallAdjacencyTolMm) {
        return _SharedEdge(
          roomA: a, roomB: b, sideOfA: RoomSide.top,
          segment: Segment(Point2D(from, ab.y), Point2D(to, ab.y)),
        );
      }
    }

    return null;
  }

  // ── External wall helpers ─────────────────────────────────────────────────

  /// Full segment for [side] of [b].
  static Segment _sideSegment(Rect2D b, RoomSide side) {
    switch (side) {
      case RoomSide.top:
        return Segment(Point2D(b.x, b.y), Point2D(b.right, b.y));
      case RoomSide.right:
        return Segment(Point2D(b.right, b.y), Point2D(b.right, b.bottom));
      case RoomSide.bottom:
        return Segment(Point2D(b.x, b.bottom), Point2D(b.right, b.bottom));
      case RoomSide.left:
        return Segment(Point2D(b.x, b.y), Point2D(b.x, b.bottom));
    }
  }

  /// Intervals along [side] of [room] that are covered by a shared edge.
  /// Covered regardless of deletion — no external wall is ever drawn where
  /// two rooms touch (there's either an internal wall or an open passage).
  static List<_WallInterval> _coveredIntervals(
    Room room,
    RoomSide side,
    List<_SharedEdge> sharedEdges,
  ) {
    final result = <_WallInterval>[];

    for (final edge in sharedEdges) {
      RoomSide? roomSide;
      if (edge.roomA.id == room.id) {
        roomSide = edge.sideOfA;
      } else if (edge.roomB.id == room.id) {
        roomSide = edge.sideOfA.opposite;
      }
      if (roomSide != side) continue;

      final seg = edge.segment;
      if (seg.isVertical) {
        result.add(_CoveredInterval(seg.start.y, seg.end.y));
      } else {
        result.add(_CoveredInterval(seg.start.x, seg.end.x));
      }
    }
    return result;
  }

  /// Intervals along [side] of [room] where the wall passes through the
  /// interior of another room (i.e., the rooms overlap).
  ///
  /// A wall at coordinate [fixed] on [side] passes through room [other] when
  /// [fixed] is **strictly inside** [other] along the perpendicular axis.
  /// Touching edges (`fixed == other.edge`) are adjacency, not overlap, and
  /// are already handled by [_coveredIntervals].
  static List<_WallInterval> _overlappedIntervals(
    Room room,
    RoomSide side,
    List<Room> allRooms,
    List<DeletedOverlapRef> deletedOverlaps,
  ) {
    final result = <_WallInterval>[];
    final b = room.bounds;

    for (final other in allRooms) {
      if (other.id == room.id) continue;
      final isDeleted = deletedOverlaps.any((d) =>
          d.ownerRoomId == room.id &&
          d.otherRoomId == other.id &&
          d.side == side);
      final ob = other.bounds;

      switch (side) {
        case RoomSide.right:
          // Vertical wall at x = b.right; strictly inside [ob.x, ob.right].
          if (b.right > ob.x + AppConstants.wallAdjacencyTolMm && b.right < ob.right - AppConstants.wallAdjacencyTolMm) {
            final from = b.y > ob.y ? b.y : ob.y;
            final to = b.bottom < ob.bottom ? b.bottom : ob.bottom;
            if (to - from > AppConstants.wallAdjacencyTolMm) {
              result.add(isDeleted
                  ? _DeletedOverlappingInterval(from, to, other.id)
                  : _OverlappingInterval(from, to, other.id));
            }
          }
        case RoomSide.left:
          // Vertical wall at x = b.x; strictly inside [ob.x, ob.right].
          if (b.x > ob.x + AppConstants.wallAdjacencyTolMm && b.x < ob.right - AppConstants.wallAdjacencyTolMm) {
            final from = b.y > ob.y ? b.y : ob.y;
            final to = b.bottom < ob.bottom ? b.bottom : ob.bottom;
            if (to - from > AppConstants.wallAdjacencyTolMm) {
              result.add(isDeleted
                  ? _DeletedOverlappingInterval(from, to, other.id)
                  : _OverlappingInterval(from, to, other.id));
            }
          }
        case RoomSide.bottom:
          // Horizontal wall at y = b.bottom; strictly inside [ob.y, ob.bottom].
          if (b.bottom > ob.y + AppConstants.wallAdjacencyTolMm && b.bottom < ob.bottom - AppConstants.wallAdjacencyTolMm) {
            final from = b.x > ob.x ? b.x : ob.x;
            final to = b.right < ob.right ? b.right : ob.right;
            if (to - from > AppConstants.wallAdjacencyTolMm) {
              result.add(isDeleted
                  ? _DeletedOverlappingInterval(from, to, other.id)
                  : _OverlappingInterval(from, to, other.id));
            }
          }
        case RoomSide.top:
          // Horizontal wall at y = b.y; strictly inside [ob.y, ob.bottom].
          if (b.y > ob.y + AppConstants.wallAdjacencyTolMm && b.y < ob.bottom - AppConstants.wallAdjacencyTolMm) {
            final from = b.x > ob.x ? b.x : ob.x;
            final to = b.right < ob.right ? b.right : ob.right;
            if (to - from > AppConstants.wallAdjacencyTolMm) {
              result.add(isDeleted
                  ? _DeletedOverlappingInterval(from, to, other.id)
                  : _OverlappingInterval(from, to, other.id));
            }
          }
      }
    }
    return result;
  }

  static void _addExternalWalls(
    List<Wall> walls,
    String roomId,
    RoomSide side,
    Segment fullSeg,
    List<_WallInterval> covered,
    List<_WallInterval> overlapped,
    double internalWallThicknessMm,
    double externalWallThicknessMm,
  ) {
    final isVert = fullSeg.isVertical;
    final fixed = isVert ? fullSeg.start.x : fullSeg.start.y;
    final rangeStart = isVert ? fullSeg.start.y : fullSeg.start.x;
    final rangeEnd = isVert ? fullSeg.end.y : fullSeg.end.x;

    // Merge both interval lists and sort by start position.
    final all = [...covered, ...overlapped]
      ..sort((a, b) => a.start.compareTo(b.start));

    if (all.isEmpty) {
      walls.add(_extWall(roomId, side, isVert, fixed, rangeStart, rangeEnd, externalWallThicknessMm));
      return;
    }

    double pos = rangeStart;
    for (final iv in all) {
      // Gap before this interval → full external wall.
      if (iv.start - pos > AppConstants.wallAdjacencyTolMm) {
        walls.add(_extWall(roomId, side, isVert, fixed, pos, iv.start, externalWallThicknessMm));
      }

      // Overlapping sub-interval → internal-style wall.
      // Clamp start to `pos` to avoid re-emitting a range already consumed by
      // an earlier (possibly covered) interval.
      if (iv case _OverlappingInterval(:final otherRoomId)) {
        final from = iv.start > pos ? iv.start : pos;
        if (iv.end - from > AppConstants.wallAdjacencyTolMm) {
          walls.add(_overlappingWall(
              roomId, otherRoomId, side, isVert, fixed, from, iv.end, internalWallThicknessMm));
        }
      }
      // Covered intervals: suppressed here because the true internal wall
      // was already added in step 2 of [generate].

      if (iv.end > pos) pos = iv.end;
    }
    if (rangeEnd - pos > AppConstants.wallAdjacencyTolMm) {
      walls.add(_extWall(roomId, side, isVert, fixed, pos, rangeEnd, externalWallThicknessMm));
    }
  }

  static Wall _extWall(
    String roomId,
    RoomSide side,
    bool isVert,
    double fixed,
    double from,
    double to,
    double externalWallThicknessMm,
  ) {
    final seg = isVert
        ? Segment(Point2D(fixed, from), Point2D(fixed, to))
        : Segment(Point2D(from, fixed), Point2D(to, fixed));
    // ID includes sub-segment range so split sides produce unique IDs.
    // `.round()` assumes rooms are snapped to the 1mm grid — two segments
    // differing by <0.5mm share an ID, which is intentional (they are the same
    // wall for snapping purposes).
    final id = '${roomId}_${side.name}_${from.round()}_${to.round()}';
    return Wall(
      id: id,
      type: WallType.external,
      segment: seg,
      thickness: externalWallThicknessMm,
      roomIds: [roomId],
    );
  }

  /// Builds a wall for the portion of room [roomId]'s [side] that passes
  /// through [otherRoomId].  Keeps [WallType.external] so that door/window
  /// attachment via [_doorsForSegment] continues to use the same ID scheme;
  /// sets [isOverlapping] so the painter renders it as an internal wall.
  static Wall _overlappingWall(
    String roomId,
    String otherRoomId,
    RoomSide side,
    bool isVert,
    double fixed,
    double from,
    double to,
    double internalWallThicknessMm,
  ) {
    final seg = isVert
        ? Segment(Point2D(fixed, from), Point2D(fixed, to))
        : Segment(Point2D(from, fixed), Point2D(to, fixed));
    final id = '${roomId}_${side.name}_${from.round()}_${to.round()}';
    return Wall(
      id: id,
      type: WallType.external,
      segment: seg,
      thickness: internalWallThicknessMm,
      roomIds: [roomId, otherRoomId],
      isOverlapping: true,
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static List<Wall> _attachOpenings(List<Wall> walls, Floor floor) {
    if (floor.doors.isEmpty && floor.windows.isEmpty) return walls;
    return walls.map((w) {
      final doors = w.isInternal
          ? floor.doors.where((d) => d.wallId == w.id).toList()
          : _openingsForSegment(floor.doors, w);
      final wins = w.isInternal
          ? floor.windows.where((win) => win.wallId == w.id).toList()
          : _openingsForSegment(floor.windows, w);
      if (doors.isEmpty && wins.isEmpty) return w;
      return Wall(
        id: w.id, type: w.type, segment: w.segment,
        thickness: w.thickness, roomIds: w.roomIds, edgeSide: w.edgeSide,
        doors: doors, windows: wins,
      );
    }).toList();
  }

  /// Matches openings of type [T] to an external wall segment using absolute
  /// position recovery.
  ///
  /// Each opening's stored [wallId] encodes the segment range at placement time
  /// (`${roomId}_${side}_${from}_${to}`).  Combining that range with
  /// [Opening.positionAlongWall] gives a stable absolute mm position that
  /// survives room resizes.  The opening is attached to whichever current
  /// sub-segment contains that position, with the position re-expressed as a
  /// local fraction of the sub-segment for rendering.
  static List<T> _openingsForSegment<T extends Opening>(
      List<T> all, Wall wall) {
    final wp = _parseExtId(wall.id);
    if (wp == null) return const [];
    final result = <T>[];
    for (final opening in all) {
      final dp = _parseExtId(opening.wallId);
      if (dp == null) continue;
      if (dp.roomId != wp.roomId || dp.side != wp.side) continue;
      final abs = dp.from + opening.positionAlongWall * (dp.to - dp.from);
      if (abs < wp.from - AppConstants.wallAdjacencyTolMm || abs > wp.to + AppConstants.wallAdjacencyTolMm) continue;
      final localT = ((abs - wp.from) / (wp.to - wp.from)).clamp(0.0, 1.0);
      result.add(opening.copyWithPosition(localT) as T);
    }
    return result;
  }

  /// Parses an external wall ID of the form `${roomId}_${side}_${from}_${to}`.
  ///
  /// UUIDs contain only hyphens (no underscores), so splitting on `_` reliably
  /// separates the four components. Returns null for internal wall IDs (3 parts).
  static _ExtWallId? _parseExtId(String id) {
    final parts = id.split('_');
    if (parts.length != 4) return null;
    final from = double.tryParse(parts[2]);
    final to = double.tryParse(parts[3]);
    if (from == null || to == null) return null;
    return _ExtWallId(roomId: parts[0], side: parts[1], from: from, to: to);
  }
}

class _SharedEdge {
  final Room roomA;
  final Room roomB;
  final RoomSide sideOfA;
  final Segment segment;

  const _SharedEdge({
    required this.roomA,
    required this.roomB,
    required this.sideOfA,
    required this.segment,
  });
}

// ─── Wall interval sealed hierarchy ──────────────────────────────────────────

/// A 1-D interval along a wall side, describing how that span should be handled.
sealed class _WallInterval {
  final double start;
  final double end;
  const _WallInterval(this.start, this.end);
}

/// The interval is covered by a shared edge — an internal wall was already
/// emitted in step 2 of [WallGenerator.generate]; suppress the external wall.
final class _CoveredInterval extends _WallInterval {
  const _CoveredInterval(super.start, super.end);
}

/// The wall passes through [otherRoomId]'s interior — emit an internal-style
/// overlapping wall segment ([Wall.isOverlapping] = true).
final class _OverlappingInterval extends _WallInterval {
  final String otherRoomId;
  const _OverlappingInterval(super.start, super.end, this.otherRoomId);
}

/// Like [_OverlappingInterval] but the user has deleted this wall — suppress
/// the external wall without emitting anything visible.
final class _DeletedOverlappingInterval extends _WallInterval {
  final String otherRoomId;
  const _DeletedOverlappingInterval(super.start, super.end, this.otherRoomId);
}

class _ExtWallId {
  final String roomId;
  final String side;
  final double from;
  final double to;
  const _ExtWallId({
    required this.roomId,
    required this.side,
    required this.from,
    required this.to,
  });
}
