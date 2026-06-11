import 'command.dart';
import '../utils/list_extensions.dart';

class MoveDoorCommand extends FloorCommand {
  final String doorId;

  /// The wall the door was dragged to (kept in sync so position recovery works).
  final String wallId;

  /// New normalised position along [wallId]'s segment (0.0 – 1.0).
  final double newPosition;

  const MoveDoorCommand({
    required this.doorId,
    required this.wallId,
    required this.newPosition,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.doors.indexById(doorId);
    if (idx == -1) return floor;
    final updated =
        floor.doors[idx].copyWith(wallId: wallId, positionAlongWall: newPosition);
    return floor.copyWith(doors: List.of(floor.doors)..[idx] = updated);
  }

  @override
  String get description => 'Move door';
}
