import 'command.dart';
import '../models/geometry.dart';

/// Moves multiple rooms simultaneously. Each entry in [newBoundsById] maps a
/// room ID to its new bounding rect. Rooms not present in the map are unchanged.
class MoveRoomsCommand extends FloorCommand {
  final Map<String, Rect2D> newBoundsById;

  const MoveRoomsCommand({required this.newBoundsById});

  @override
  Floor modifyFloor(Floor floor) => floor.copyWith(
        rooms: floor.rooms.map((r) {
          final nb = newBoundsById[r.id];
          return nb != null ? r.copyWith(bounds: nb) : r;
        }).toList(),
      );

  @override
  String get description =>
      'Move ${newBoundsById.length} room${newBoundsById.length == 1 ? '' : 's'}';
}
