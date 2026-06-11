import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../canvas/wall_generator.dart';
import '../config/config_provider.dart';
import '../models/floor.dart';
import '../models/wall.dart';
import 'floor_plan_provider.dart';

/// Runtime-computed data derived from the active [Floor].
///
/// Recomputed whenever the active floor or wall-thickness config changes.
class DerivedFloorState {
  final Floor floor;
  final List<Wall> walls;

  /// Area (mm²) keyed by room ID. Computed as bounds.width × bounds.height.
  final Map<String, double> roomAreas;

  /// Sum of all room areas (mm²).
  final double totalFloorAreaMm2;

  const DerivedFloorState({
    required this.floor,
    required this.walls,
    required this.roomAreas,
    required this.totalFloorAreaMm2,
  });
}

final derivedFloorProvider = Provider<DerivedFloorState>((ref) {
  final floor = ref.watch(floorPlanProvider.select((p) => p.activeFloor));
  // Only the two thickness values affect wall geometry — watch them selectively
  // so that changes to grid size, snap tolerance, etc. do not re-derive walls.
  final internalMm = ref.watch(configProvider.select((c) => c.internalWallThicknessMm));
  final externalMm = ref.watch(configProvider.select((c) => c.externalWallThicknessMm));
  final walls = WallGenerator.generate(floor, internalMm, externalMm);

  final roomAreas = {
    for (final room in floor.rooms) room.id: room.bounds.area,
  };
  final totalFloorAreaMm2 = roomAreas.values.fold(0.0, (a, b) => a + b);

  return DerivedFloorState(
    floor: floor,
    walls: walls,
    roomAreas: roomAreas,
    totalFloorAreaMm2: totalFloorAreaMm2,
  );
});
