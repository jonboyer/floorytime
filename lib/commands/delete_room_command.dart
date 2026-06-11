import 'command.dart';
import '../models/opening.dart';

class DeleteRoomCommand extends FloorCommand {
  final String roomId;

  const DeleteRoomCommand({required this.roomId});

  @override
  Floor modifyFloor(Floor floor) {
    return floor.copyWith(
      rooms: floor.rooms.where((r) => r.id != roomId).toList(),
      doors: floor.doors.where((d) => !d.belongsToRoom(roomId)).toList(),
      windows: floor.windows.where((w) => !w.belongsToRoom(roomId)).toList(),
      deletedWallRefs: floor.deletedWallRefs
          .where((ref) => ref.roomIdA != roomId && ref.roomIdB != roomId)
          .toList(),
      deletedOverlapRefs: floor.deletedOverlapRefs
          .where(
              (ref) => ref.ownerRoomId != roomId && ref.otherRoomId != roomId)
          .toList(),
    );
  }

  @override
  String get description => 'Delete room';
}
