import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/floor_plan.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/geometry.dart';

Room _room(String id) =>
    Room(id: id, label: id, bounds: const Rect2D(x: 0, y: 0, width: 500, height: 500));

void main() {
  group('FloorPlan.activeFloor – bounds check', () {
    test('returns floor 0 when activeFloorIndex is 0', () {
      final floor = Floor(rooms: [_room('r1')]);
      final plan = FloorPlan(floors: [floor], activeFloorIndex: 0);
      expect(plan.activeFloor.rooms.first.id, 'r1');
    });

    test('clamps out-of-range activeFloorIndex to last floor', () {
      final floorA = Floor(rooms: [_room('a')]);
      final floorB = Floor(rooms: [_room('b')]);
      // activeFloorIndex=5 with only 2 floors — must not throw.
      final plan = FloorPlan(floors: [floorA, floorB], activeFloorIndex: 5);
      expect(() => plan.activeFloor, returnsNormally);
      // Clamped to index 1 (last floor).
      expect(plan.activeFloor.rooms.first.id, 'b');
    });

    test('clamps negative activeFloorIndex to 0', () {
      final floor = Floor(rooms: [_room('x')]);
      final plan = FloorPlan(floors: [floor], activeFloorIndex: -3);
      expect(() => plan.activeFloor, returnsNormally);
      expect(plan.activeFloor.rooms.first.id, 'x');
    });

    test('fromJson with out-of-range activeFloorIndex does not crash', () {
      final json = {
        'id': 'plan-1',
        'name': 'Test',
        'createdAt': DateTime.now().toIso8601String(),
        'modifiedAt': DateTime.now().toIso8601String(),
        'schemaVersion': 1,
        'config': const <String, dynamic>{},
        'floors': [
          {
            'id': 'floor-1',
            'label': 'Ground Floor',
            'levelMm': 0.0,
            'rooms': <dynamic>[],
            'deletedWallRefs': <dynamic>[],
            'doors': <dynamic>[],
            'windows': <dynamic>[],
            'softBoundaries': <dynamic>[],
          }
        ],
        'activeFloorIndex': 99, // corrupted value
      };

      final plan = FloorPlan.fromJson(json);
      expect(() => plan.activeFloor, returnsNormally);
    });
  });
}
