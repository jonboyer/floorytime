import 'command.dart';
import '../models/room.dart';

class AddRoomCommand extends FloorCommand {
  final Room room;

  AddRoomCommand(this.room);

  @override
  Floor modifyFloor(Floor floor) =>
      floor.copyWith(rooms: [...floor.rooms, room]);

  @override
  String get description => 'Add room "${room.label}"';
}
