import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/canvas/wall_generator.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/models/enums.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/wall.dart';
import 'package:floorytime/models/door.dart';

const AppConfig _cfg = AppConfig();

Room _room(String id, {required double x, required double y, required double w, required double h}) =>
    Room(id: id, label: 'Room', bounds: Rect2D(x: x, y: y, width: w, height: h));

void main() {
  group('WallGenerator – empty floor', () {
    test('returns empty list when no rooms', () {
      final walls = WallGenerator.generate(Floor(), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
      expect(walls, isEmpty);
    });
  });

  group('WallGenerator – single isolated room', () {
    // Room at (0,0) 2000×1000
    late List<Wall> walls;

    setUp(() {
      final room = _room('r1', x: 0, y: 0, w: 2000, h: 1000);
      walls = WallGenerator.generate(Floor(rooms: [room]), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('generates exactly 4 walls', () {
      expect(walls, hasLength(4));
    });

    test('all walls are external', () {
      expect(walls.every((w) => w.isExternal), isTrue);
    });

    test('all walls reference the room', () {
      expect(walls.every((w) => w.roomIds.contains('r1')), isTrue);
    });

    test('wall thicknesses match config', () {
      expect(walls.every((w) => w.thickness == _cfg.externalWallThicknessMm), isTrue);
    });

    test('top wall is horizontal at y=0', () {
      final top = walls.firstWhere((w) => w.id.contains('_top_'));
      expect(top.segment.isHorizontal, isTrue);
      expect(top.segment.start.y, closeTo(0.0, 0.01));
    });

    test('bottom wall is horizontal at y=1000', () {
      final bot = walls.firstWhere((w) => w.id.contains('_bottom_'));
      expect(bot.segment.start.y, closeTo(1000.0, 0.01));
    });

    test('left wall is vertical at x=0', () {
      final left = walls.firstWhere((w) => w.id.contains('_left_'));
      expect(left.segment.isVertical, isTrue);
      expect(left.segment.start.x, closeTo(0.0, 0.01));
    });

    test('right wall is vertical at x=2000', () {
      final right = walls.firstWhere((w) => w.id.contains('_right_'));
      expect(right.segment.start.x, closeTo(2000.0, 0.01));
    });
  });

  group('WallGenerator – two adjacent rooms (side by side)', () {
    // Room A: (0,0) 1000×1000 | Room B: (1000,0) 1000×1000
    // Shared edge: x=1000, y∈[0,1000]  → A.right side, B.left side
    late List<Wall> walls;
    late Floor floor;

    setUp(() {
      final roomA = _room('aaa', x: 0, y: 0, w: 1000, h: 1000);
      final roomB = _room('bbb', x: 1000, y: 0, w: 1000, h: 1000);
      floor = Floor(rooms: [roomA, roomB]);
      walls = WallGenerator.generate(floor, _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('has exactly 1 internal wall', () {
      final internal = walls.where((w) => w.isInternal).toList();
      expect(internal, hasLength(1));
    });

    test('internal wall is vertical at x=1000', () {
      final internal = walls.firstWhere((w) => w.isInternal);
      expect(internal.segment.isVertical, isTrue);
      expect(internal.segment.start.x, closeTo(1000.0, 0.01));
    });

    test('internal wall thickness matches config', () {
      final internal = walls.firstWhere((w) => w.isInternal);
      expect(internal.thickness, _cfg.internalWallThicknessMm);
    });

    test('internal wall references both rooms', () {
      final internal = walls.firstWhere((w) => w.isInternal);
      expect(internal.roomIds, containsAll(['aaa', 'bbb']));
    });

    test('no external wall on the shared edge', () {
      // There should be no external wall at x=1000 for either room
      final externalAtBoundary = walls.where((w) =>
          w.isExternal &&
          w.segment.isVertical &&
          w.segment.start.x.abs() == 1000.0).toList();
      expect(externalAtBoundary, isEmpty);
    });

    test('each room still has 3 external walls', () {
      final extA = walls.where((w) => w.isExternal && w.roomIds.contains('aaa')).toList();
      final extB = walls.where((w) => w.isExternal && w.roomIds.contains('bbb')).toList();
      expect(extA, hasLength(3));
      expect(extB, hasLength(3));
    });
  });

  group('WallGenerator – two rooms stacked (top/bottom)', () {
    // Room A: (0,0) 1000×1000 | Room B: (0,1000) 1000×1000
    late List<Wall> walls;

    setUp(() {
      final roomA = _room('aaa', x: 0, y: 0, w: 1000, h: 1000);
      final roomB = _room('bbb', x: 0, y: 1000, w: 1000, h: 1000);
      walls = WallGenerator.generate(Floor(rooms: [roomA, roomB]), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('has exactly 1 internal wall', () {
      expect(walls.where((w) => w.isInternal), hasLength(1));
    });

    test('internal wall is horizontal at y=1000', () {
      final internal = walls.firstWhere((w) => w.isInternal);
      expect(internal.segment.isHorizontal, isTrue);
      expect(internal.segment.start.y, closeTo(1000.0, 0.01));
    });
  });

  group('WallGenerator – deleted internal wall creates open passage', () {
    // Same two adjacent rooms, but the shared wall is deleted
    late List<Wall> walls;

    setUp(() {
      final roomA = _room('aaa', x: 0, y: 0, w: 1000, h: 1000);
      final roomB = _room('bbb', x: 1000, y: 0, w: 1000, h: 1000);
      // Canonical: 'aaa' < 'bbb' so roomIdA='aaa', edgeSide=right
      const deletedRef = DeletedWallRef(
        roomIdA: 'aaa',
        roomIdB: 'bbb',
        edgeSide: RoomSide.right,
      );
      walls = WallGenerator.generate(
        Floor(rooms: [roomA, roomB], deletedWallRefs: [deletedRef]),
        _cfg.internalWallThicknessMm,
        _cfg.externalWallThicknessMm,
      );
    });

    test('no internal walls when shared wall is deleted', () {
      expect(walls.where((w) => w.isInternal), isEmpty);
    });

    test('no external wall at x=1000 either (it is an open passage)', () {
      final atBoundary = walls.where((w) =>
          w.segment.isVertical &&
          (w.segment.start.x - 1000.0).abs() < 0.1).toList();
      expect(atBoundary, isEmpty);
    });
  });

  group('WallGenerator – T-junction (partial overlap)', () {
    // Room A occupies (0,0)→(2000×1000), Room B occupies (0,1000)→(1000×1000)
    // Shared edge: only the left half of A's bottom (x∈[0,1000])
    late List<Wall> walls;

    setUp(() {
      final roomA = _room('aaa', x: 0, y: 0, w: 2000, h: 1000);
      final roomB = _room('bbb', x: 0, y: 1000, w: 1000, h: 1000);
      walls = WallGenerator.generate(Floor(rooms: [roomA, roomB]), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('one internal wall covering partial overlap', () {
      expect(walls.where((w) => w.isInternal), hasLength(1));
    });

    test('A has external wall on the right half of its bottom edge', () {
      // Segment from x=1000 to x=2000 at y=1000
      final extBottom = walls.where((w) =>
          w.isExternal &&
          w.roomIds.contains('aaa') &&
          w.id.contains('_bottom_')).toList();
      expect(extBottom, hasLength(1));
      expect(extBottom.first.segment.start.x, closeTo(1000.0, 0.01));
      expect(extBottom.first.segment.end.x, closeTo(2000.0, 0.01));
    });
  });

  group('WallGenerator – door attachment', () {
    test('door is attached to the matching wall', () {
      final room = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
      // Find the external top wall id first (r1_top_0_1000)
      final wallId = 'r1_top_0_1000';
      final door = Door(id: 'd1', wallId: wallId, positionAlongWall: 0.5, widthMm: 900);
      final floor = Floor(rooms: [room], doors: [door]);
      final walls = WallGenerator.generate(floor, _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
      final topWall = walls.firstWhere((w) => w.id == wallId);
      expect(topWall.doors, hasLength(1));
      expect(topWall.doors.first.id, 'd1');
    });

    test('wall with no matching door has empty doors list', () {
      final room = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
      final floor = Floor(rooms: [room]);
      final walls = WallGenerator.generate(floor, _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
      expect(walls.every((w) => w.doors.isEmpty), isTrue);
    });
  });

  group('Wall.internalId determinism', () {
    test('same id regardless of argument order', () {
      final id1 = Wall.internalId('aaa', 'bbb', RoomSide.right);
      final id2 = Wall.internalId('bbb', 'aaa', RoomSide.right);
      expect(id1, id2);
    });

    test('includes side name', () {
      final id = Wall.internalId('aaa', 'bbb', RoomSide.top);
      expect(id, contains('top'));
    });
  });

  group('RoomSide.opposite', () {
    test('top ↔ bottom', () {
      expect(RoomSide.top.opposite, RoomSide.bottom);
      expect(RoomSide.bottom.opposite, RoomSide.top);
    });

    test('left ↔ right', () {
      expect(RoomSide.left.opposite, RoomSide.right);
      expect(RoomSide.right.opposite, RoomSide.left);
    });
  });

  group('WallGenerator – overlapping rooms (corner overlap)', () {
    // Room A: (0,0) 2000×1000
    // Room B: (1500,0) 2000×1000
    // B's left edge at x=1500 is strictly inside A (A.x=0, A.right=2000).
    // A's right edge at x=2000 is strictly inside B (B.x=1500, B.right=3500).
    late List<Wall> walls;

    setUp(() {
      final roomA = _room('aaa', x: 0, y: 0, w: 2000, h: 1000);
      final roomB = _room('bbb', x: 1500, y: 0, w: 2000, h: 1000);
      walls = WallGenerator.generate(Floor(rooms: [roomA, roomB]), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('overlapping walls are generated (isOverlapping = true)', () {
      final overlapping = walls.where((w) => w.isOverlapping).toList();
      expect(overlapping, isNotEmpty);
    });

    test('overlapping wall for B left side references both rooms', () {
      // B's left wall at x=1500 passes through A.
      final bLeftOverlap = walls.where((w) =>
          w.isOverlapping &&
          w.roomIds.contains('bbb') &&
          w.segment.isVertical &&
          (w.segment.start.x - 1500.0).abs() < 0.1).toList();
      expect(bLeftOverlap, hasLength(1));
      expect(bLeftOverlap.first.roomIds, containsAll(['aaa', 'bbb']));
    });

    test('overlapping wall renders as internal (rendersAsInternal = true)', () {
      final overlapping = walls.where((w) => w.isOverlapping).toList();
      expect(overlapping.every((w) => w.rendersAsInternal), isTrue);
    });

    test('overlapping wall is still WallType.external', () {
      final overlapping = walls.where((w) => w.isOverlapping).toList();
      expect(overlapping.every((w) => w.isExternal), isTrue);
    });
  });

  group('WallGenerator – fully contained room', () {
    // Room A: (0,0) 4000×3000 (outer)
    // Room B: (500,500) 1000×1000 (fully inside A, no touching edges)
    // All 4 of B's walls pass through A's interior.
    late List<Wall> walls;

    setUp(() {
      final roomA = _room('outer', x: 0, y: 0, w: 4000, h: 3000);
      final roomB = _room('inner', x: 500, y: 500, w: 1000, h: 1000);
      walls = WallGenerator.generate(Floor(rooms: [roomA, roomB]), _cfg.internalWallThicknessMm, _cfg.externalWallThicknessMm);
    });

    test('all 4 sides of the inner room generate overlapping walls', () {
      final overlapping = walls
          .where((w) => w.isOverlapping && w.roomIds.contains('inner'))
          .toList();
      expect(overlapping, hasLength(4));
    });

    test('outer room generates no overlapping walls', () {
      final outerOverlapping = walls
          .where((w) => w.isOverlapping && !w.roomIds.contains('inner'))
          .toList();
      expect(outerOverlapping, isEmpty);
    });
  });

  group('WallGenerator – DeletedOverlapRef suppresses overlapping wall', () {
    // Same corner overlap: A (0,0) 2000×1000, B (1500,0) 2000×1000.
    // B's left wall through A is deleted via DeletedOverlapRef.
    test('deleted overlap ref removes the overlapping wall segment', () {
      final roomA = _room('aaa', x: 0, y: 0, w: 2000, h: 1000);
      final roomB = _room('bbb', x: 1500, y: 0, w: 2000, h: 1000);
      const deletedRef = DeletedOverlapRef(
        ownerRoomId: 'bbb',
        otherRoomId: 'aaa',
        side: RoomSide.left,
      );
      final walls = WallGenerator.generate(
        Floor(rooms: [roomA, roomB], deletedOverlapRefs: [deletedRef]),
        _cfg.internalWallThicknessMm,
        _cfg.externalWallThicknessMm,
      );
      // No overlapping wall at x=1500 for B's left side.
      final bLeftOverlap = walls.where((w) =>
          w.isOverlapping &&
          w.roomIds.contains('bbb') &&
          w.segment.isVertical &&
          (w.segment.start.x - 1500.0).abs() < 0.1).toList();
      expect(bLeftOverlap, isEmpty);
    });

    test('deleting one overlap ref does not suppress other overlapping walls', () {
      final roomA = _room('aaa', x: 0, y: 0, w: 2000, h: 1000);
      final roomB = _room('bbb', x: 1500, y: 0, w: 2000, h: 1000);
      const deletedRef = DeletedOverlapRef(
        ownerRoomId: 'bbb',
        otherRoomId: 'aaa',
        side: RoomSide.left,
      );
      final walls = WallGenerator.generate(
        Floor(rooms: [roomA, roomB], deletedOverlapRefs: [deletedRef]),
        _cfg.internalWallThicknessMm,
        _cfg.externalWallThicknessMm,
      );
      // A's right wall through B should still be overlapping (not deleted).
      final aRightOverlap = walls.where((w) =>
          w.isOverlapping &&
          w.roomIds.contains('aaa') &&
          w.segment.isVertical &&
          (w.segment.start.x - 2000.0).abs() < 0.1).toList();
      expect(aRightOverlap, isNotEmpty);
    });
  });
}
