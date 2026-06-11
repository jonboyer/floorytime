import 'command.dart';
import 'delete_room_command.dart';
import '../models/floor_plan.dart';

/// Deletes multiple rooms in a single undoable step, cascading the door,
/// window, and deleted-wall-ref cleanup that [DeleteRoomCommand] performs.
class DeleteRoomsCommand extends Command {
  final Set<String> roomIds;

  const DeleteRoomsCommand({required this.roomIds});

  @override
  FloorPlan execute(FloorPlan current) {
    var plan = current;
    for (final id in roomIds) {
      plan = DeleteRoomCommand(roomId: id).execute(plan);
    }
    return plan;
  }

  @override
  String get description =>
      'Delete ${roomIds.length} room${roomIds.length == 1 ? '' : 's'}';
}
