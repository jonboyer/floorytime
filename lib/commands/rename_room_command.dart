import 'command.dart';

class RenameRoomCommand extends FloorCommand {
  final String roomId;
  final String newLabel;

  const RenameRoomCommand({required this.roomId, required this.newLabel});

  @override
  Floor modifyFloor(Floor floor) =>
      FloorCommand.updateRoom(floor, roomId, (r) => r.copyWith(label: newLabel));

  @override
  String get description => 'Rename room to "$newLabel"';
}
