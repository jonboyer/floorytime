import 'command.dart';
import '../models/soft_boundary.dart';

class AddSoftBoundaryCommand extends FloorCommand {
  final SoftBoundary boundary;

  AddSoftBoundaryCommand(this.boundary);

  @override
  Floor modifyFloor(Floor floor) => floor.copyWith(
        softBoundaries: [...floor.softBoundaries, boundary],
      );

  @override
  String get description => 'Add zone';
}
