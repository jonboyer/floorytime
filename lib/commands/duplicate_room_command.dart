import 'package:uuid/uuid.dart';

import 'command.dart';
import '../models/room.dart';
import '../utils/list_extensions.dart';

/// Creates a copy of [sourceRoomId] with a new ID, the same label and
/// dimensions, and a fixed positional offset so it doesn't land exactly on
/// top of the original.
///
/// [newRoomId] is generated in the constructor (not inside [modifyFloor]) so
/// the caller can read it before execution and immediately select the new room.
class DuplicateRoomCommand extends FloorCommand {
  final String sourceRoomId;

  /// The ID that will be assigned to the duplicated room.
  final String newRoomId;

  /// How far (mm) to offset the duplicate along each axis.
  static const double _offsetMm = 400.0;

  DuplicateRoomCommand({required this.sourceRoomId})
      : newRoomId = const Uuid().v4();

  @override
  Floor modifyFloor(Floor floor) {
    final source = floor.rooms.byId(sourceRoomId);
    if (source == null) return floor;

    final newRoom = Room(
      id: newRoomId,
      label: source.label,
      bounds: source.bounds.copyWith(
        x: source.bounds.x + _offsetMm,
        y: source.bounds.y + _offsetMm,
      ),
    );
    return floor.copyWith(rooms: [...floor.rooms, newRoom]);
  }

  @override
  String get description => 'Duplicate room';
}
