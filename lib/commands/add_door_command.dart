import 'command.dart';
import '../models/door.dart';

class AddDoorCommand extends FloorCommand {
  final Door door;

  AddDoorCommand(this.door);

  @override
  Floor modifyFloor(Floor floor) =>
      floor.copyWith(doors: [...floor.doors, door]);

  @override
  String get description => 'Add door';
}
