import 'command.dart';
import '../models/geometry.dart';

class ResizeRoomCommand extends FloorCommand {
  final String roomId;
  final Rect2D newBounds;

  const ResizeRoomCommand({required this.roomId, required this.newBounds});

  @override
  Floor modifyFloor(Floor floor) =>
      FloorCommand.updateRoom(floor, roomId, (r) => r.copyWith(bounds: newBounds));

  @override
  String get description => 'Resize room';
}
