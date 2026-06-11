import 'command.dart';
import '../models/geometry.dart';

class MoveRoomCommand extends FloorCommand {
  final String roomId;
  final Rect2D newBounds;

  const MoveRoomCommand({required this.roomId, required this.newBounds});

  @override
  Floor modifyFloor(Floor floor) =>
      FloorCommand.updateRoom(floor, roomId, (r) => r.copyWith(bounds: newBounds));

  @override
  String get description => 'Move room';
}
