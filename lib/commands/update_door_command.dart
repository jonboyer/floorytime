import 'command.dart';
import '../models/enums.dart';
import '../utils/list_extensions.dart';

/// Updates one or more properties of a door in place.
/// Null fields are left unchanged.
class UpdateDoorCommand extends FloorCommand {
  final String doorId;
  final double? widthMm;
  final DoorType? type;
  final DoorSwing? swing;
  final DoorHinge? hinge;

  const UpdateDoorCommand({
    required this.doorId,
    this.widthMm,
    this.type,
    this.swing,
    this.hinge,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.doors.indexById(doorId);
    if (idx == -1) return floor;
    final updated = floor.doors[idx].copyWith(
      widthMm: widthMm,
      type: type,
      swing: swing,
      hinge: hinge,
    );
    return floor.copyWith(doors: List.of(floor.doors)..[idx] = updated);
  }

  @override
  String get description => 'Update door';
}
