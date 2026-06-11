import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/commands/add_room_command.dart';
import 'package:floorytime/commands/delete_room_command.dart';
import 'package:floorytime/commands/rename_room_command.dart';
import 'package:floorytime/commands/move_room_command.dart';
import 'package:floorytime/commands/resize_room_command.dart';
import 'package:floorytime/commands/add_door_command.dart';
import 'package:floorytime/commands/delete_door_command.dart';
import 'package:floorytime/commands/move_door_command.dart';
import 'package:floorytime/commands/update_door_command.dart';
import 'package:floorytime/commands/add_soft_boundary_command.dart';
import 'package:floorytime/commands/delete_soft_boundary_command.dart';
import 'package:floorytime/commands/move_zone_command.dart';
import 'package:floorytime/commands/move_zone_vertex_command.dart';
import 'package:floorytime/commands/update_soft_boundary_command.dart';
import 'package:floorytime/commands/add_window_command.dart';
import 'package:floorytime/commands/delete_window_command.dart';
import 'package:floorytime/commands/update_window_command.dart';
import 'package:floorytime/commands/delete_rooms_command.dart';
import 'package:floorytime/commands/move_rooms_command.dart';
import 'package:floorytime/commands/delete_overlap_wall_command.dart';
import 'package:floorytime/models/floor_plan.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/door.dart';
import 'package:floorytime/models/floor_window.dart';
import 'package:floorytime/models/soft_boundary.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/enums.dart';
import 'package:floorytime/models/wall.dart';

// ── Test helpers ───────────────────────────────────────────────────────────────

Room _room(String id, {double x = 0, double y = 0, double w = 1000, double h = 1000}) =>
    Room(id: id, label: 'Room', bounds: Rect2D(x: x, y: y, width: w, height: h));

Door _door(String id, {required String wallId, double pos = 0.5}) =>
    Door(id: id, wallId: wallId, positionAlongWall: pos, widthMm: 900);

SoftBoundary _zone(String id, {List<Point2D>? points, String label = 'Zone'}) =>
    SoftBoundary(
      id: id,
      label: label,
      points: points ??
          [const Point2D(0, 0), const Point2D(1000, 0)],
    );

FloorWindow _window(String id, {required String wallId, double pos = 0.5}) =>
    FloorWindow(id: id, wallId: wallId, positionAlongWall: pos, widthMm: 1200);

FloorPlan _planWith({
  List<Room>? rooms,
  List<Door>? doors,
  List<SoftBoundary>? zones,
  List<FloorWindow>? windows,
}) =>
    FloorPlan(
      floors: [
        Floor(
          rooms: rooms ?? [],
          doors: doors ?? [],
          softBoundaries: zones ?? [],
          windows: windows ?? [],
        )
      ],
    );

// ── AddRoomCommand ─────────────────────────────────────────────────────────────

void main() {
  group('AddRoomCommand', () {
    test('appends room to active floor', () {
      final room = _room('r1');
      final plan = _planWith();
      final result = AddRoomCommand(room).execute(plan);
      expect(result.activeFloor.rooms, hasLength(1));
      expect(result.activeFloor.rooms.first.id, 'r1');
    });

    test('does not mutate existing rooms', () {
      final existing = _room('r1');
      final newRoom = _room('r2');
      final plan = _planWith(rooms: [existing]);
      final result = AddRoomCommand(newRoom).execute(plan);
      expect(result.activeFloor.rooms, hasLength(2));
      expect(result.activeFloor.rooms.first.id, 'r1');
    });

    test('description contains room label', () {
      final cmd = AddRoomCommand(Room(label: 'Kitchen', bounds: const Rect2D(x: 0, y: 0, width: 500, height: 500)));
      expect(cmd.description, contains('Kitchen'));
    });
  });

  // ── DeleteRoomCommand ──────────────────────────────────────────────────────

  group('DeleteRoomCommand', () {
    test('removes the room by id', () {
      final plan = _planWith(rooms: [_room('r1'), _room('r2')]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.rooms, hasLength(1));
      expect(result.activeFloor.rooms.first.id, 'r2');
    });

    test('no-op when id not found', () {
      final plan = _planWith(rooms: [_room('r1')]);
      final result = const DeleteRoomCommand(roomId: 'nonexistent').execute(plan);
      expect(result.activeFloor.rooms, hasLength(1));
    });

    test('cascades: removes doors whose wallId starts with roomId_', () {
      // External wall ID format: "${roomId}_${side}_${from}_${to}"
      final door = _door('d1', wallId: 'r1_top_0_1000');
      final plan = _planWith(rooms: [_room('r1')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, isEmpty);
    });

    test('cascades: removes doors whose wallId contains _roomId_', () {
      // Internal wall ID format: "${sortedA}_${sortedB}_${side}"
      // If r1 is "B" in the sorted pair (aaa < r1), wallId = "aaa_r1_right"
      final door = _door('d1', wallId: 'aaa_r1_right');
      final plan = _planWith(rooms: [_room('r1'), _room('aaa')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, isEmpty);
    });

    test('keeps doors belonging to other rooms', () {
      final door = _door('d1', wallId: 'r2_top_0_1000');
      final plan = _planWith(rooms: [_room('r1'), _room('r2')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
    });
  });

  // ── RenameRoomCommand ──────────────────────────────────────────────────────

  group('RenameRoomCommand', () {
    test('renames the target room', () {
      final plan = _planWith(rooms: [_room('r1')]);
      final result = const RenameRoomCommand(roomId: 'r1', newLabel: 'Bedroom').execute(plan);
      expect(result.activeFloor.rooms.first.label, 'Bedroom');
    });

    test('does not rename other rooms', () {
      final r1 = Room(id: 'r1', label: 'Living', bounds: const Rect2D(x: 0, y: 0, width: 1000, height: 1000));
      final r2 = Room(id: 'r2', label: 'Kitchen', bounds: const Rect2D(x: 1000, y: 0, width: 1000, height: 1000));
      final plan = _planWith(rooms: [r1, r2]);
      final result = const RenameRoomCommand(roomId: 'r1', newLabel: 'Bedroom').execute(plan);
      expect(result.activeFloor.rooms[1].label, 'Kitchen');
    });

    test('description contains new label', () {
      final cmd = const RenameRoomCommand(roomId: 'r1', newLabel: 'Bathroom');
      expect(cmd.description, contains('Bathroom'));
    });
  });

  // ── MoveRoomCommand ────────────────────────────────────────────────────────

  group('MoveRoomCommand', () {
    test('updates bounds of target room', () {
      final plan = _planWith(rooms: [_room('r1')]);
      const newBounds = Rect2D(x: 500, y: 500, width: 1000, height: 1000);
      final result = const MoveRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      expect(result.activeFloor.rooms.first.bounds, equals(newBounds));
    });

    test('does not affect other rooms', () {
      final r1 = _room('r1', x: 0);
      final r2 = _room('r2', x: 2000);
      final plan = _planWith(rooms: [r1, r2]);
      const newBounds = Rect2D(x: 500, y: 500, width: 1000, height: 1000);
      final result = const MoveRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      expect(result.activeFloor.rooms[1].bounds.x, 2000);
    });
  });

  // ── ResizeRoomCommand ──────────────────────────────────────────────────────

  group('ResizeRoomCommand', () {
    test('updates bounds of target room', () {
      final plan = _planWith(rooms: [_room('r1')]);
      final newBounds = const Rect2D(x: 0, y: 0, width: 2000, height: 1500);
      final result = ResizeRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      expect(result.activeFloor.rooms.first.bounds, equals(newBounds));
    });

    test('width-only change preserves y, height, and x', () {
      final original = _room('r1', x: 100, y: 200, w: 1000, h: 800);
      final plan = _planWith(rooms: [original]);
      final newBounds = original.bounds.copyWith(width: 1500);
      final result = ResizeRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      final updated = result.activeFloor.rooms.first.bounds;
      expect(updated.width, closeTo(1500, 0.01));
      expect(updated.height, closeTo(800, 0.01));
      expect(updated.x, closeTo(100, 0.01));
      expect(updated.y, closeTo(200, 0.01));
    });

    test('height-only change preserves x, width, and y', () {
      final original = _room('r1', x: 50, y: 75, w: 3000, h: 2000);
      final plan = _planWith(rooms: [original]);
      final newBounds = original.bounds.copyWith(height: 2500);
      final result = ResizeRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      final updated = result.activeFloor.rooms.first.bounds;
      expect(updated.height, closeTo(2500, 0.01));
      expect(updated.width, closeTo(3000, 0.01));
      expect(updated.x, closeTo(50, 0.01));
      expect(updated.y, closeTo(75, 0.01));
    });

    test('does not affect other rooms', () {
      final r1 = _room('r1', w: 1000, h: 1000);
      final r2 = _room('r2', x: 2000, w: 800, h: 600);
      final plan = _planWith(rooms: [r1, r2]);
      final newBounds = r1.bounds.copyWith(width: 1500);
      final result = ResizeRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      expect(result.activeFloor.rooms[1].bounds.width, closeTo(800, 0.01));
    });

    test('area after resize equals new width × height', () {
      final plan = _planWith(rooms: [_room('r1', w: 1000, h: 1000)]);
      final newBounds = const Rect2D(x: 0, y: 0, width: 3000, height: 2000);
      final result = ResizeRoomCommand(roomId: 'r1', newBounds: newBounds).execute(plan);
      expect(result.activeFloor.rooms.first.bounds.area, closeTo(6_000_000, 0.01));
    });
  });

  // ── AddDoorCommand ─────────────────────────────────────────────────────────

  group('AddDoorCommand', () {
    test('appends door to active floor', () {
      final door = _door('d1', wallId: 'r1_top_0_1000');
      final plan = _planWith();
      final result = AddDoorCommand(door).execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
      expect(result.activeFloor.doors.first.id, 'd1');
    });

    test('does not mutate existing doors', () {
      final d1 = _door('d1', wallId: 'r1_top_0_1000');
      final d2 = _door('d2', wallId: 'r1_bottom_0_1000');
      final plan = _planWith(doors: [d1]);
      final result = AddDoorCommand(d2).execute(plan);
      expect(result.activeFloor.doors, hasLength(2));
    });
  });

  // ── DeleteDoorCommand ──────────────────────────────────────────────────────

  group('DeleteDoorCommand', () {
    test('removes door by id', () {
      final d1 = _door('d1', wallId: 'r1_top_0_1000');
      final d2 = _door('d2', wallId: 'r1_bottom_0_1000');
      final plan = _planWith(doors: [d1, d2]);
      final result = const DeleteDoorCommand(doorId: 'd1').execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
      expect(result.activeFloor.doors.first.id, 'd2');
    });

    test('no-op when door id not found', () {
      final d1 = _door('d1', wallId: 'r1_top_0_1000');
      final plan = _planWith(doors: [d1]);
      final result = const DeleteDoorCommand(doorId: 'nope').execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
    });
  });

  // ── MoveDoorCommand ────────────────────────────────────────────────────────

  group('MoveDoorCommand', () {
    test('updates positionAlongWall', () {
      final door = _door('d1', wallId: 'wall-a', pos: 0.3);
      final plan = _planWith(doors: [door]);
      final result = const MoveDoorCommand(
        doorId: 'd1',
        wallId: 'wall-a',
        newPosition: 0.7,
      ).execute(plan);
      expect(result.activeFloor.doors.first.positionAlongWall, closeTo(0.7, 1e-10));
      // wallId is unchanged
      expect(result.activeFloor.doors.first.wallId, 'wall-a');
    });

  });

  // ── UpdateDoorCommand ──────────────────────────────────────────────────────

  group('UpdateDoorCommand', () {
    test('updates swing and hinge', () {
      final door = Door(
        id: 'd1',
        wallId: 'wall-a',
        positionAlongWall: 0.5,
        swing: DoorSwing.left,
        hinge: DoorHinge.top,
        widthMm: 900,
      );
      final plan = _planWith(doors: [door]);
      final result = const UpdateDoorCommand(
        doorId: 'd1',
        swing: DoorSwing.right,
        hinge: DoorHinge.bottom,
        widthMm: 800,
      ).execute(plan);
      final updated = result.activeFloor.doors.first;
      expect(updated.swing, DoorSwing.right);
      expect(updated.hinge, DoorHinge.bottom);
      expect(updated.widthMm, closeTo(800, 1e-10));
    });
  });

  // ── AddSoftBoundaryCommand ─────────────────────────────────────────────────

  group('AddSoftBoundaryCommand', () {
    test('appends zone to active floor', () {
      final zone = _zone('z1');
      final plan = _planWith();
      final result = AddSoftBoundaryCommand(zone).execute(plan);
      expect(result.activeFloor.softBoundaries, hasLength(1));
      expect(result.activeFloor.softBoundaries.first.id, 'z1');
    });

    test('preserves existing zones', () {
      final z1 = _zone('z1');
      final z2 = _zone('z2');
      final plan = _planWith(zones: [z1]);
      final result = AddSoftBoundaryCommand(z2).execute(plan);
      expect(result.activeFloor.softBoundaries, hasLength(2));
      expect(result.activeFloor.softBoundaries.first.id, 'z1');
    });

    test('preserves label and points', () {
      final zone = _zone('z1',
          label: 'Kitchen',
          points: [
            const Point2D(0, 0),
            const Point2D(500, 0),
            const Point2D(500, 500),
          ]);
      final result = AddSoftBoundaryCommand(zone).execute(_planWith());
      final stored = result.activeFloor.softBoundaries.first;
      expect(stored.label, 'Kitchen');
      expect(stored.points, hasLength(3));
    });
  });

  // ── DeleteSoftBoundaryCommand ──────────────────────────────────────────────

  group('DeleteSoftBoundaryCommand', () {
    test('removes zone by id', () {
      final plan = _planWith(zones: [_zone('z1'), _zone('z2')]);
      final result =
          const DeleteSoftBoundaryCommand(boundaryId: 'z1').execute(plan);
      expect(result.activeFloor.softBoundaries, hasLength(1));
      expect(result.activeFloor.softBoundaries.first.id, 'z2');
    });

    test('no-op when id not found', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result =
          const DeleteSoftBoundaryCommand(boundaryId: 'nope').execute(plan);
      expect(result.activeFloor.softBoundaries, hasLength(1));
    });
  });

  // ── MoveZoneCommand ────────────────────────────────────────────────────────

  group('MoveZoneCommand', () {
    test('translates all vertices by delta', () {
      final zone = _zone('z1', points: [
        const Point2D(0, 0),
        const Point2D(1000, 500),
      ]);
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneCommand(
        boundaryId: 'z1',
        delta: Point2D(200, 100),
      ).execute(plan);
      final pts = result.activeFloor.softBoundaries.first.points;
      expect(pts[0].x, closeTo(200, 1e-10));
      expect(pts[0].y, closeTo(100, 1e-10));
      expect(pts[1].x, closeTo(1200, 1e-10));
      expect(pts[1].y, closeTo(600, 1e-10));
    });

    test('does not affect other zones', () {
      final z1 = _zone('z1',
          points: [const Point2D(0, 0), const Point2D(100, 0)]);
      final z2 = _zone('z2',
          points: [const Point2D(0, 0), const Point2D(200, 0)]);
      final plan = _planWith(zones: [z1, z2]);
      final result = const MoveZoneCommand(
        boundaryId: 'z1',
        delta: Point2D(50, 50),
      ).execute(plan);
      final z2pts = result.activeFloor.softBoundaries[1].points;
      expect(z2pts[0].x, closeTo(0, 1e-10));
      expect(z2pts[1].x, closeTo(200, 1e-10));
    });

    test('no-op when id not found', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result = const MoveZoneCommand(
        boundaryId: 'nope',
        delta: Point2D(100, 100),
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.points[0].x,
          closeTo(0, 1e-10));
    });
  });

  // ── MoveZoneVertexCommand ──────────────────────────────────────────────────

  group('MoveZoneVertexCommand', () {
    test('moves the specified vertex', () {
      final zone = _zone('z1', points: [
        const Point2D(0, 0),
        const Point2D(1000, 0),
        const Point2D(1000, 1000),
      ]);
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'z1',
        vertexIndex: 1,
        newPoint: Point2D(800, 200),
      ).execute(plan);
      final pts = result.activeFloor.softBoundaries.first.points;
      expect(pts[1].x, closeTo(800, 1e-10));
      expect(pts[1].y, closeTo(200, 1e-10));
    });

    test('other vertices are unchanged', () {
      final zone = _zone('z1', points: [
        const Point2D(0, 0),
        const Point2D(1000, 0),
        const Point2D(1000, 1000),
      ]);
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'z1',
        vertexIndex: 1,
        newPoint: Point2D(800, 200),
      ).execute(plan);
      final pts = result.activeFloor.softBoundaries.first.points;
      expect(pts[0].x, closeTo(0, 1e-10));
      expect(pts[2].x, closeTo(1000, 1e-10));
    });

    test('no-op when vertexIndex is out of bounds', () {
      final zone = _zone('z1');
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'z1',
        vertexIndex: 99,
        newPoint: Point2D(999, 999),
      ).execute(plan);
      // Points unchanged.
      expect(result.activeFloor.softBoundaries.first.points[0].x,
          closeTo(0, 1e-10));
    });

    test('closed polygon: moving vertex 0 also updates closing duplicate', () {
      // Closed polygon: first == last.
      final zone = _zone('z1', points: [
        const Point2D(0, 0),
        const Point2D(1000, 0),
        const Point2D(500, 800),
        const Point2D(0, 0), // closing duplicate
      ]);
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'z1',
        vertexIndex: 0,
        newPoint: Point2D(50, 50),
      ).execute(plan);
      final pts = result.activeFloor.softBoundaries.first.points;
      expect(pts.first.x, closeTo(50, 1e-10));
      expect(pts.last.x, closeTo(50, 1e-10));
    });

    test('closed polygon: moving last vertex also updates vertex 0', () {
      final zone = _zone('z1', points: [
        const Point2D(0, 0),
        const Point2D(1000, 0),
        const Point2D(500, 800),
        const Point2D(0, 0), // closing duplicate
      ]);
      final plan = _planWith(zones: [zone]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'z1',
        vertexIndex: 3,
        newPoint: Point2D(50, 50),
      ).execute(plan);
      final pts = result.activeFloor.softBoundaries.first.points;
      expect(pts[0].x, closeTo(50, 1e-10));
      expect(pts[3].x, closeTo(50, 1e-10));
    });

    test('no-op when zone id not found', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result = const MoveZoneVertexCommand(
        boundaryId: 'nope',
        vertexIndex: 0,
        newPoint: Point2D(999, 999),
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.points[0].x,
          closeTo(0, 1e-10));
    });
  });

  // ── UpdateSoftBoundaryCommand ──────────────────────────────────────────────

  group('UpdateSoftBoundaryCommand', () {
    test('updates label', () {
      final plan = _planWith(zones: [_zone('z1', label: 'Old')]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        label: 'New',
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.label, 'New');
    });

    test('updates styleOverride', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        styleOverride: SoftBoundaryStyle.dotted,
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.styleOverride,
          SoftBoundaryStyle.dotted);
    });

    test('clearStyleOverride removes the override', () {
      final zone = SoftBoundary(
        id: 'z1',
        points: [const Point2D(0, 0), const Point2D(100, 0)],
        styleOverride: SoftBoundaryStyle.dotted,
      );
      final plan = _planWith(zones: [zone]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        clearStyleOverride: true,
      ).execute(plan);
      expect(
          result.activeFloor.softBoundaries.first.styleOverride, isNull);
    });

    test('updates colorOverride', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        colorOverride: '#FF0000',
      ).execute(plan);
      expect(
          result.activeFloor.softBoundaries.first.colorOverride, '#FF0000');
    });

    test('clearColorOverride removes the override', () {
      final zone = SoftBoundary(
        id: 'z1',
        points: [const Point2D(0, 0), const Point2D(100, 0)],
        colorOverride: '#FF0000',
      );
      final plan = _planWith(zones: [zone]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        clearColorOverride: true,
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.colorOverride, isNull);
    });

    test('updates fillStyleOverride', () {
      final plan = _planWith(zones: [_zone('z1')]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        fillStyleOverride: ZoneFillStyle.solid,
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.fillStyleOverride,
          ZoneFillStyle.solid);
    });

    test('clearFillStyleOverride removes the override', () {
      final zone = SoftBoundary(
        id: 'z1',
        points: [const Point2D(0, 0), const Point2D(100, 0)],
        fillStyleOverride: ZoneFillStyle.solid,
      );
      final plan = _planWith(zones: [zone]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        clearFillStyleOverride: true,
      ).execute(plan);
      expect(
          result.activeFloor.softBoundaries.first.fillStyleOverride, isNull);
    });

    test('no-op when id not found', () {
      final plan = _planWith(zones: [_zone('z1', label: 'Original')]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'nope',
        label: 'Changed',
      ).execute(plan);
      expect(result.activeFloor.softBoundaries.first.label, 'Original');
    });

    test('unspecified fields are unchanged', () {
      final zone = SoftBoundary(
        id: 'z1',
        label: 'Keep',
        points: [const Point2D(0, 0), const Point2D(100, 0)],
        colorOverride: '#AABBCC',
      );
      final plan = _planWith(zones: [zone]);
      final result = const UpdateSoftBoundaryCommand(
        boundaryId: 'z1',
        label: 'Changed',
      ).execute(plan);
      final updated = result.activeFloor.softBoundaries.first;
      expect(updated.label, 'Changed');
      expect(updated.colorOverride, '#AABBCC'); // untouched
    });
  });

  // ── AddWindowCommand ───────────────────────────────────────────────────────

  group('AddWindowCommand', () {
    test('appends window to active floor', () {
      final win = _window('w1', wallId: 'r1_top_0_2000');
      final plan = _planWith();
      final result = AddWindowCommand(win).execute(plan);
      expect(result.activeFloor.windows, hasLength(1));
      expect(result.activeFloor.windows.first.id, 'w1');
    });

    test('preserves existing windows', () {
      final w1 = _window('w1', wallId: 'r1_top_0_2000');
      final w2 = _window('w2', wallId: 'r1_bottom_0_2000');
      final plan = _planWith(windows: [w1]);
      final result = AddWindowCommand(w2).execute(plan);
      expect(result.activeFloor.windows, hasLength(2));
      expect(result.activeFloor.windows.first.id, 'w1');
    });

    test('preserves roomIds', () {
      final win = FloorWindow(
        id: 'w1',
        wallId: 'r1_top_0_2000',
        positionAlongWall: 0.5,
        widthMm: 1200,
        roomIds: ['r1'],
      );
      final result = AddWindowCommand(win).execute(_planWith());
      expect(result.activeFloor.windows.first.roomIds, ['r1']);
    });
  });

  // ── DeleteWindowCommand ────────────────────────────────────────────────────

  group('DeleteWindowCommand', () {
    test('removes window by id', () {
      final w1 = _window('w1', wallId: 'r1_top_0_2000');
      final w2 = _window('w2', wallId: 'r1_bottom_0_2000');
      final plan = _planWith(windows: [w1, w2]);
      final result = const DeleteWindowCommand(windowId: 'w1').execute(plan);
      expect(result.activeFloor.windows, hasLength(1));
      expect(result.activeFloor.windows.first.id, 'w2');
    });

    test('no-op when id not found', () {
      final plan = _planWith(windows: [_window('w1', wallId: 'r1_top_0_2000')]);
      final result =
          const DeleteWindowCommand(windowId: 'nope').execute(plan);
      expect(result.activeFloor.windows, hasLength(1));
    });
  });

  // ── UpdateWindowCommand ────────────────────────────────────────────────────

  group('UpdateWindowCommand', () {
    test('updates widthMm', () {
      final win = _window('w1', wallId: 'wall-a');
      final plan = _planWith(windows: [win]);
      final result = const UpdateWindowCommand(
        windowId: 'w1',
        widthMm: 900,
      ).execute(plan);
      expect(result.activeFloor.windows.first.widthMm, closeTo(900, 1e-10));
    });

    test('updates positionAlongWall', () {
      final win = _window('w1', wallId: 'wall-a', pos: 0.3);
      final plan = _planWith(windows: [win]);
      final result = const UpdateWindowCommand(
        windowId: 'w1',
        positionAlongWall: 0.8,
      ).execute(plan);
      expect(result.activeFloor.windows.first.positionAlongWall,
          closeTo(0.8, 1e-10));
    });

    test('updates wallId', () {
      final win = _window('w1', wallId: 'wall-a');
      final plan = _planWith(windows: [win]);
      final result = const UpdateWindowCommand(
        windowId: 'w1',
        wallId: 'wall-b',
      ).execute(plan);
      expect(result.activeFloor.windows.first.wallId, 'wall-b');
    });

    test('unspecified fields are unchanged', () {
      final win = _window('w1', wallId: 'wall-a', pos: 0.4);
      final plan = _planWith(windows: [win]);
      final result = const UpdateWindowCommand(
        windowId: 'w1',
        widthMm: 900,
      ).execute(plan);
      final updated = result.activeFloor.windows.first;
      expect(updated.positionAlongWall, closeTo(0.4, 1e-10)); // untouched
      expect(updated.wallId, 'wall-a'); // untouched
    });

    test('no-op when id not found', () {
      final win = _window('w1', wallId: 'wall-a');
      final plan = _planWith(windows: [win]);
      final result = const UpdateWindowCommand(
        windowId: 'nope',
        widthMm: 900,
      ).execute(plan);
      expect(result.activeFloor.windows.first.widthMm,
          closeTo(1200, 1e-10)); // unchanged
    });
  });

  // ── DeleteRoomsCommand ─────────────────────────────────────────────────────

  group('DeleteRoomsCommand', () {
    test('removes all specified rooms', () {
      final plan = _planWith(rooms: [_room('r1'), _room('r2'), _room('r3')]);
      final result =
          const DeleteRoomsCommand(roomIds: {'r1', 'r3'}).execute(plan);
      expect(result.activeFloor.rooms, hasLength(1));
      expect(result.activeFloor.rooms.first.id, 'r2');
    });

    test('rooms not in the set are unchanged', () {
      final plan = _planWith(rooms: [_room('r1'), _room('r2')]);
      final result =
          const DeleteRoomsCommand(roomIds: {'r1'}).execute(plan);
      expect(result.activeFloor.rooms.single.id, 'r2');
    });

    test('cascades: removes doors belonging to any deleted room', () {
      final d1 = _door('d1', wallId: 'r1_top_0_1000');
      final d2 = _door('d2', wallId: 'r2_top_0_1000');
      final plan = _planWith(
        rooms: [_room('r1'), _room('r2'), _room('r3')],
        doors: [d1, d2],
      );
      final result =
          const DeleteRoomsCommand(roomIds: {'r1', 'r2'}).execute(plan);
      expect(result.activeFloor.doors, isEmpty);
    });

    test('cascades: keeps doors that belong to surviving rooms', () {
      final d1 = _door('d1', wallId: 'r1_top_0_1000');
      final d2 = _door('d2', wallId: 'r2_top_0_1000');
      final plan = _planWith(
        rooms: [_room('r1'), _room('r2')],
        doors: [d1, d2],
      );
      final result =
          const DeleteRoomsCommand(roomIds: {'r1'}).execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
      expect(result.activeFloor.doors.first.id, 'd2');
    });

    test('description pluralises correctly for one room', () {
      final cmd = const DeleteRoomsCommand(roomIds: {'r1'});
      expect(cmd.description, contains('1 room'));
      expect(cmd.description, isNot(contains('rooms')));
    });

    test('description pluralises correctly for multiple rooms', () {
      final cmd = const DeleteRoomsCommand(roomIds: {'r1', 'r2'});
      expect(cmd.description, contains('2 rooms'));
    });
  });

  // ── MoveRoomsCommand ───────────────────────────────────────────────────────

  group('MoveRoomsCommand', () {
    test('moves all rooms present in the map', () {
      final plan = _planWith(rooms: [_room('r1'), _room('r2')]);
      final nb1 = const Rect2D(x: 100, y: 200, width: 1000, height: 1000);
      final nb2 = const Rect2D(x: 300, y: 400, width: 1000, height: 1000);
      final result = MoveRoomsCommand(
        newBoundsById: {'r1': nb1, 'r2': nb2},
      ).execute(plan);
      expect(result.activeFloor.rooms[0].bounds, equals(nb1));
      expect(result.activeFloor.rooms[1].bounds, equals(nb2));
    });

    test('rooms not in the map are unchanged', () {
      final plan = _planWith(rooms: [_room('r1', x: 0), _room('r2', x: 5000)]);
      final nb1 = const Rect2D(x: 100, y: 0, width: 1000, height: 1000);
      final result = MoveRoomsCommand(
        newBoundsById: {'r1': nb1},
      ).execute(plan);
      expect(result.activeFloor.rooms[1].bounds.x, closeTo(5000, 1e-10));
    });

    test('description pluralises correctly for one room', () {
      final cmd = MoveRoomsCommand(
        newBoundsById: {'r1': const Rect2D(x: 0, y: 0, width: 1000, height: 1000)},
      );
      expect(cmd.description, contains('1 room'));
      expect(cmd.description, isNot(contains('rooms')));
    });

    test('description pluralises correctly for multiple rooms', () {
      final cmd = MoveRoomsCommand(newBoundsById: {
        'r1': const Rect2D(x: 0, y: 0, width: 1000, height: 1000),
        'r2': const Rect2D(x: 0, y: 0, width: 1000, height: 1000),
      });
      expect(cmd.description, contains('2 rooms'));
    });
  });

  // ── DeleteOverlapWallCommand ───────────────────────────────────────────────

  group('DeleteOverlapWallCommand', () {
    test('adds a DeletedOverlapRef to the floor', () {
      final plan = _planWith();
      final result = const DeleteOverlapWallCommand(
        ownerRoomId: 'r1',
        otherRoomId: 'r2',
        side: RoomSide.right,
      ).execute(plan);
      expect(result.activeFloor.deletedOverlapRefs, hasLength(1));
      final ref = result.activeFloor.deletedOverlapRefs.first;
      expect(ref.ownerRoomId, 'r1');
      expect(ref.otherRoomId, 'r2');
      expect(ref.side, RoomSide.right);
    });

    test('is idempotent: duplicate ref is not added', () {
      final plan = _planWith();
      final cmd = const DeleteOverlapWallCommand(
        ownerRoomId: 'r1',
        otherRoomId: 'r2',
        side: RoomSide.right,
      );
      final once = cmd.execute(plan);
      final twice = cmd.execute(once);
      expect(twice.activeFloor.deletedOverlapRefs, hasLength(1));
    });

    test('preserves existing refs', () {
      final existing = const DeletedOverlapRef(
        ownerRoomId: 'r1',
        otherRoomId: 'r2',
        side: RoomSide.top,
      );
      final plan = FloorPlan(
        floors: [Floor(deletedOverlapRefs: [existing])],
      );
      final result = const DeleteOverlapWallCommand(
        ownerRoomId: 'r3',
        otherRoomId: 'r4',
        side: RoomSide.left,
      ).execute(plan);
      expect(result.activeFloor.deletedOverlapRefs, hasLength(2));
    });
  });

  // ── DeleteRoomCommand — roomIds fast-path (T4) ─────────────────────────────

  group('DeleteRoomCommand — roomIds fast-path', () {
    test('removes door whose roomIds contains the deleted room id', () {
      // roomIds populated → fast-path used, wallId is irrelevant.
      final door = Door(
        id: 'd1',
        wallId: 'some_unrelated_wall_id',
        positionAlongWall: 0.5,
        widthMm: 900,
        roomIds: ['r1'],
      );
      final plan = _planWith(rooms: [_room('r1')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, isEmpty);
    });

    test('keeps door whose roomIds does not contain the deleted room id', () {
      final door = Door(
        id: 'd1',
        wallId: 'r2_top_0_1000',
        positionAlongWall: 0.5,
        widthMm: 900,
        roomIds: ['r2'],
      );
      final plan =
          _planWith(rooms: [_room('r1'), _room('r2')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, hasLength(1));
    });

    test('removes window whose roomIds contains the deleted room id', () {
      final win = FloorWindow(
        id: 'w1',
        wallId: 'some_unrelated_wall_id',
        positionAlongWall: 0.5,
        widthMm: 1200,
        roomIds: ['r1'],
      );
      final plan = _planWith(rooms: [_room('r1')], windows: [win]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.windows, isEmpty);
    });

    test('keeps window whose roomIds does not contain the deleted room id', () {
      final win = FloorWindow(
        id: 'w1',
        wallId: 'r2_top_0_1000',
        positionAlongWall: 0.5,
        widthMm: 1200,
        roomIds: ['r2'],
      );
      final plan =
          _planWith(rooms: [_room('r1'), _room('r2')], windows: [win]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.windows, hasLength(1));
    });

    test('fast-path takes precedence: non-matching wallId is ignored when roomIds is set', () {
      // wallId does NOT match r1 via string matching, but roomIds does.
      // The fast-path should still remove the door.
      final door = Door(
        id: 'd1',
        wallId: 'aaa_bbb_right', // would NOT be matched by Wall.idBelongsToRoom for r1
        positionAlongWall: 0.5,
        widthMm: 900,
        roomIds: ['r1'],
      );
      final plan = _planWith(rooms: [_room('r1')], doors: [door]);
      final result = const DeleteRoomCommand(roomId: 'r1').execute(plan);
      expect(result.activeFloor.doors, isEmpty);
    });
  });
}
