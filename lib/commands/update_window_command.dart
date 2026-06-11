import 'command.dart';
import '../utils/list_extensions.dart';

/// Updates one or more properties of a window in place.
///
/// All fields other than [windowId] are optional — null means "no change".
class UpdateWindowCommand extends FloorCommand {
  final String windowId;
  final double? widthMm;
  final double? positionAlongWall;
  final String? wallId;

  const UpdateWindowCommand({
    required this.windowId,
    this.widthMm,
    this.positionAlongWall,
    this.wallId,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.windows.indexById(windowId);
    if (idx == -1) return floor;
    final updated = floor.windows[idx].copyWith(
      widthMm: widthMm,
      positionAlongWall: positionAlongWall,
      wallId: wallId,
    );
    return floor.copyWith(windows: List.of(floor.windows)..[idx] = updated);
  }

  @override
  String get description => 'Update window';
}
