import 'command.dart';
import '../utils/list_extensions.dart';

class MoveWindowCommand extends FloorCommand {
  final String windowId;

  /// The wall the window was dragged to (kept in sync so position recovery works).
  final String wallId;

  /// New normalised position along [wallId]'s segment (0.0 – 1.0).
  final double newPosition;

  const MoveWindowCommand({
    required this.windowId,
    required this.wallId,
    required this.newPosition,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.windows.indexById(windowId);
    if (idx == -1) return floor;
    final updated = floor.windows[idx]
        .copyWith(wallId: wallId, positionAlongWall: newPosition);
    return floor.copyWith(windows: List.of(floor.windows)..[idx] = updated);
  }

  @override
  String get description => 'Move window';
}
