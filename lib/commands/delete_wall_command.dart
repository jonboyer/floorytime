import 'command.dart';
import '../models/enums.dart';
import '../models/wall.dart';

/// Removes an internal wall by adding a [DeletedWallRef] to the active floor.
///
/// [roomIdA] and [roomIdB] must be in canonical order (smaller ID first),
/// as produced by [WallGenerator]. [edgeSide] is the side of [roomIdA].
class DeleteWallCommand extends FloorCommand {
  final String roomIdA;
  final String roomIdB;
  final RoomSide edgeSide;

  const DeleteWallCommand({
    required this.roomIdA,
    required this.roomIdB,
    required this.edgeSide,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final ref = DeletedWallRef(
      roomIdA: roomIdA,
      roomIdB: roomIdB,
      edgeSide: edgeSide,
    );
    if (floor.deletedWallRefs.contains(ref)) return floor;

    // Also remove any doors/windows that were placed on this (now-deleted) wall.
    final wallId = Wall.internalId(roomIdA, roomIdB, edgeSide);
    return floor.copyWith(
      deletedWallRefs: [...floor.deletedWallRefs, ref],
      doors: floor.doors.where((d) => d.wallId != wallId).toList(),
      windows: floor.windows.where((w) => w.wallId != wallId).toList(),
    );
  }

  @override
  String get description => 'Delete internal wall';
}
