import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/canvas/hit_tester.dart' as ht;
import 'package:floorytime/canvas/wall_generator.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/models/door.dart';
import 'package:floorytime/models/enums.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/soft_boundary.dart';
import 'package:floorytime/models/wall.dart';

const AppConfig _cfg = AppConfig();
const double _zoom = 1.0; // 1 px/mm → hitTolerancePx (8.0) = 8.0 mm

// ── Helpers ───────────────────────────────────────────────────────────────────

Room _room(String id, {required double x, required double y, required double w, required double h}) =>
    Room(id: id, label: 'R-$id', bounds: Rect2D(x: x, y: y, width: w, height: h));

/// Generates walls for a floor using [WallGenerator], so door attachment
/// (matching Door.wallId to the runtime Wall) is handled automatically.
List<Wall> _walls(Floor floor) => WallGenerator.generate(floor, _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);

void main() {
  // ── hitTestAll – empty scene ───────────────────────────────────────────────

  group('hitTestAll – empty scene', () {
    test('returns empty list when no entities', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(0, 0), [], [], [], _zoom,
      );
      expect(hits, isEmpty);
    });
  });

  // ── hitTestAll – single room ───────────────────────────────────────────────

  group('hitTestAll – single room', () {
    final room = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
    final walls = _walls(Floor(rooms: [room]));

    test('point inside room returns HitRoom', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(500, 500), [room], walls, [], _zoom,
      );
      expect(hits, hasLength(1));
      expect(hits.first, isA<ht.HitRoom>());
      expect((hits.first as ht.HitRoom).room.id, 'r1');
    });

    test('point outside room returns empty list', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(1500, 500), [room], walls, [], _zoom,
      );
      expect(hits, isEmpty);
    });
  });

  // ── hitTestAll – door and room at the same point ───────────────────────────

  group('hitTestAll – door and room overlap', () {
    // Room at (0,0) 1000×1000.  External top wall id: "r1_top_0_1000".
    // Place a door at position 0.5 (midpoint = x=500, y=0).
    final room = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
    const wallId = 'r1_top_0_1000';
    final door = Door(
      id: 'd1',
      wallId: wallId,
      positionAlongWall: 0.5,
      swing: DoorSwing.left,
      hinge: DoorHinge.top,
      widthMm: 200, // narrow so the leaf stays near the wall
    );
    final floor = Floor(rooms: [room], doors: [door]);
    final walls = _walls(floor);

    test('returns both door and room (door listed first)', () {
      // The door leaf goes from hinge (x=400, y=0) to leaf end.
      // Test near the hinge point which is on the wall edge.
      final geo = ht.HitTester.computeDoorGeo(door, walls.firstWhere((w) => w.id == wallId).segment)!;
      final nearHinge = geo.hinge;

      final hits = ht.HitTester.hitTestAll(nearHinge, [room], walls, [], _zoom);

      expect(hits.length, greaterThanOrEqualTo(2));
      expect(hits.first, isA<ht.HitDoor>());
      // Room should also appear since hinge is on the room's top edge.
      expect(hits.any((h) => h is ht.HitRoom), isTrue);
    });

    test('door is always listed before room in results', () {
      final geo = ht.HitTester.computeDoorGeo(
        door,
        walls.firstWhere((w) => w.id == wallId).segment,
      )!;
      final hits = ht.HitTester.hitTestAll(geo.hinge, [room], walls, [], _zoom);

      final doorIdx = hits.indexWhere((h) => h is ht.HitDoor);
      final roomIdx = hits.indexWhere((h) => h is ht.HitRoom);
      if (doorIdx != -1 && roomIdx != -1) {
        expect(doorIdx, lessThan(roomIdx));
      }
    });
  });

  // ── hitTestAll – internal wall and room ────────────────────────────────────

  group('hitTestAll – internal wall and rooms', () {
    // Two adjacent rooms share a wall at x=1000.
    final roomA = _room('aaa', x: 0, y: 0, w: 1000, h: 1000);
    final roomB = _room('bbb', x: 1000, y: 0, w: 1000, h: 1000);
    final floor = Floor(rooms: [roomA, roomB]);
    final walls = _walls(floor);

    test('point on shared wall returns wall and may return both rooms', () {
      // Midpoint of shared wall: x=1000, y=500.
      // This is on the boundary of both rooms (right edge of A, left edge of B).
      final hits = ht.HitTester.hitTestAll(
        const Point2D(1000, 500), [roomA, roomB], walls, [], _zoom,
      );

      expect(hits.any((h) => h is ht.HitWall), isTrue);
    });

    test('internal wall appears before rooms', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(1000, 500), [roomA, roomB], walls, [], _zoom,
      );
      final wallIdx = hits.indexWhere((h) => h is ht.HitWall);
      final roomIdx = hits.indexWhere((h) => h is ht.HitRoom);
      if (wallIdx != -1 && roomIdx != -1) {
        expect(wallIdx, lessThan(roomIdx));
      }
    });
  });

  // ── hitTestAll – soft boundary ─────────────────────────────────────────────

  group('hitTestAll – soft boundary', () {
    final room = _room('r1', x: 0, y: 0, w: 2000, h: 2000);
    final boundary = SoftBoundary(
      id: 'b1',
      points: const [Point2D(500, 0), Point2D(500, 2000)],
    );
    final walls = _walls(Floor(rooms: [room]));

    test('point on boundary line returns HitSoftBoundary', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(500, 1000), [room], walls, [boundary], _zoom,
      );
      expect(hits.any((h) => h is ht.HitSoftBoundary), isTrue);
    });

    test('soft boundary appears before room in results', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(500, 1000), [room], walls, [boundary], _zoom,
      );
      final bIdx = hits.indexWhere((h) => h is ht.HitSoftBoundary);
      final rIdx = hits.indexWhere((h) => h is ht.HitRoom);
      if (bIdx != -1 && rIdx != -1) {
        expect(bIdx, lessThan(rIdx));
      }
    });
  });

  // ── hitTestAll – priority ordering compared to hitTest ────────────────────

  group('hitTestAll – top result matches hitTest', () {
    // Whatever hitTest returns should equal hitTestAll.first (same priority).
    final room = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
    final walls = _walls(Floor(rooms: [room]));

    test('room only: both return HitRoom', () {
      const p = Point2D(500, 500);
      final single = ht.HitTester.hitTest(p, [room], walls, [], _zoom);
      final all = ht.HitTester.hitTestAll(p, [room], walls, [], _zoom);

      expect(single, isA<ht.HitRoom>());
      expect(all.first, isA<ht.HitRoom>());
    });

    test('empty: both return null / empty', () {
      const p = Point2D(5000, 5000);
      final single = ht.HitTester.hitTest(p, [room], walls, [], _zoom);
      final all = ht.HitTester.hitTestAll(p, [room], walls, [], _zoom);

      expect(single, isNull);
      expect(all, isEmpty);
    });
  });

  // ── hitTestAll – multiple rooms (overlapping) ──────────────────────────────

  group('hitTestAll – stacked rooms', () {
    // Two rooms occupying the same space (unusual but valid model state).
    final r1 = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
    final r2 = _room('r2', x: 0, y: 0, w: 1000, h: 1000);
    final walls = _walls(Floor(rooms: [r1, r2]));

    test('returns a hit for every room containing the point', () {
      final hits = ht.HitTester.hitTestAll(
        const Point2D(500, 500), [r1, r2], walls, [], _zoom,
      );
      final rooms = hits.whereType<ht.HitRoom>().toList();
      expect(rooms, hasLength(2));
    });
  });
}
