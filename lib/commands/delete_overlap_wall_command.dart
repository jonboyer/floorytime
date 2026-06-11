import 'command.dart';
import '../models/enums.dart';
import '../models/wall.dart';

/// Removes the overlapping-wall segment between [ownerRoomId]'s [side] and
/// [otherRoomId] by recording a [DeletedOverlapRef] on the active floor.
///
/// [WallGenerator] will skip emitting that segment on subsequent rebuilds.
/// The deletion survives undo/redo via the normal snapshot mechanism.
class DeleteOverlapWallCommand extends FloorCommand {
  final String ownerRoomId;
  final String otherRoomId;
  final RoomSide side;

  const DeleteOverlapWallCommand({
    required this.ownerRoomId,
    required this.otherRoomId,
    required this.side,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final ref = DeletedOverlapRef(
      ownerRoomId: ownerRoomId,
      otherRoomId: otherRoomId,
      side: side,
    );
    if (floor.deletedOverlapRefs.contains(ref)) return floor;
    return floor.copyWith(
      deletedOverlapRefs: [...floor.deletedOverlapRefs, ref],
    );
  }

  @override
  String get description => 'Delete overlapping wall';
}
