import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/commands/add_room_command.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/config/config_provider.dart';
import 'package:floorytime/models/floor_plan.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/state/derived_floor_provider.dart';
import 'package:floorytime/state/floor_plan_provider.dart';

/// Creates a container with a fixed AppConfig so tests don't need rootBundle.
ProviderContainer _container({FloorPlan? initialPlan}) {
  final container = ProviderContainer(overrides: [
    configProvider.overrideWithValue(const AppConfig()),
  ]);
  if (initialPlan != null) {
    container.read(floorPlanProvider.notifier).load(initialPlan);
  }
  return container;
}

Room _room(String id, {required double w, required double h}) =>
    Room(id: id, label: 'Room', bounds: Rect2D(x: 0, y: 0, width: w, height: h));

void main() {
  group('derivedFloorProvider – empty plan', () {
    test('totalFloorAreaMm2 is 0', () {
      final container = _container();
      addTearDown(container.dispose);
      expect(container.read(derivedFloorProvider).totalFloorAreaMm2, 0.0);
    });

    test('roomAreas is empty', () {
      final container = _container();
      addTearDown(container.dispose);
      expect(container.read(derivedFloorProvider).roomAreas, isEmpty);
    });

    test('walls is empty', () {
      final container = _container();
      addTearDown(container.dispose);
      expect(container.read(derivedFloorProvider).walls, isEmpty);
    });
  });

  group('derivedFloorProvider – with rooms', () {
    test('totalFloorAreaMm2 equals sum of room areas', () {
      // Room A: 2000 × 3000 = 6_000_000 mm²
      // Room B: 1000 × 1500 = 1_500_000 mm²
      // Total:                 7_500_000 mm²
      final plan = FloorPlan(floors: [
        Floor(rooms: [
          _room('a', w: 2000, h: 3000),
          _room('b', w: 1000, h: 1500),
        ]),
      ]);
      final container = _container(initialPlan: plan);
      addTearDown(container.dispose);
      expect(
        container.read(derivedFloorProvider).totalFloorAreaMm2,
        closeTo(7_500_000, 0.01),
      );
    });

    test('roomAreas keyed by room id', () {
      final plan = FloorPlan(floors: [
        Floor(rooms: [
          _room('r1', w: 2000, h: 1000),
          _room('r2', w: 500, h: 500),
        ]),
      ]);
      final container = _container(initialPlan: plan);
      addTearDown(container.dispose);
      final areas = container.read(derivedFloorProvider).roomAreas;
      expect(areas['r1'], closeTo(2_000_000, 0.01));
      expect(areas['r2'], closeTo(250_000, 0.01));
    });

    test('updates when a room is added via command', () {
      final container = _container();
      addTearDown(container.dispose);
      expect(container.read(derivedFloorProvider).totalFloorAreaMm2, 0.0);

      container
          .read(floorPlanProvider.notifier)
          .execute(AddRoomCommand(_room('r1', w: 1000, h: 1000)));

      expect(
        container.read(derivedFloorProvider).totalFloorAreaMm2,
        closeTo(1_000_000, 0.01),
      );
    });

    test('area per room equals bounds.width × bounds.height', () {
      final room = _room('r1', w: 3500, h: 2800);
      final plan = FloorPlan(floors: [Floor(rooms: [room])]);
      final container = _container(initialPlan: plan);
      addTearDown(container.dispose);
      final areas = container.read(derivedFloorProvider).roomAreas;
      expect(areas['r1'], closeTo(3500 * 2800, 0.01));
    });
  });

  group('derivedFloorProvider – area in m²', () {
    test('1000×1000 mm room = 1.0 m²', () {
      final plan = FloorPlan(floors: [
        Floor(rooms: [_room('r1', w: 1000, h: 1000)]),
      ]);
      final container = _container(initialPlan: plan);
      addTearDown(container.dispose);
      final mm2 = container.read(derivedFloorProvider).totalFloorAreaMm2;
      expect(mm2 / 1e6, closeTo(1.0, 1e-10));
    });

    test('5000×4000 mm room = 20.0 m²', () {
      final plan = FloorPlan(floors: [
        Floor(rooms: [_room('r1', w: 5000, h: 4000)]),
      ]);
      final container = _container(initialPlan: plan);
      addTearDown(container.dispose);
      final mm2 = container.read(derivedFloorProvider).totalFloorAreaMm2;
      expect(mm2 / 1e6, closeTo(20.0, 1e-10));
    });
  });
}
