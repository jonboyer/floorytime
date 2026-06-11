import 'geometry.dart';
import 'enums.dart';
import 'door.dart';
import 'floor_window.dart';
import 'identifiable.dart';
import 'opening.dart';

/// Records that a particular internal wall has been deleted by the user.
/// Persisted on [Floor] so that [WallGenerator] can exclude it.
class DeletedWallRef {
  /// The room whose edge was on the [edgeSide] side.
  final String roomIdA;

  /// The room on the other side of the wall.
  final String roomIdB;

  /// Which side of [roomIdA] the shared edge was on.
  final RoomSide edgeSide;

  const DeletedWallRef({
    required this.roomIdA,
    required this.roomIdB,
    required this.edgeSide,
  });

  factory DeletedWallRef.fromJson(Map<String, dynamic> json) => DeletedWallRef(
        roomIdA: json['roomIdA'] as String,
        roomIdB: json['roomIdB'] as String,
        edgeSide: RoomSide.fromJson(json['edgeSide'] as String),
      );

  Map<String, dynamic> toJson() => {
        'roomIdA': roomIdA,
        'roomIdB': roomIdB,
        'edgeSide': edgeSide.name,
      };

  @override
  bool operator ==(Object other) =>
      other is DeletedWallRef &&
      roomIdA == other.roomIdA &&
      roomIdB == other.roomIdB &&
      edgeSide == other.edgeSide;

  @override
  int get hashCode => Object.hash(roomIdA, roomIdB, edgeSide);

  @override
  String toString() =>
      'DeletedWallRef($roomIdA / $roomIdB @ ${edgeSide.name})';
}

/// Records that the user has deleted an overlapping wall segment — the portion
/// of [ownerRoomId]'s [side] that passes through [otherRoomId].
///
/// Persisted on [Floor] so [WallGenerator] can skip emitting that segment.
/// Stale refs (rooms separated or deleted) are harmless.
class DeletedOverlapRef {
  final String ownerRoomId;
  final String otherRoomId;
  final RoomSide side;

  const DeletedOverlapRef({
    required this.ownerRoomId,
    required this.otherRoomId,
    required this.side,
  });

  factory DeletedOverlapRef.fromJson(Map<String, dynamic> json) =>
      DeletedOverlapRef(
        ownerRoomId: json['ownerRoomId'] as String,
        otherRoomId: json['otherRoomId'] as String,
        side: RoomSide.fromJson(json['side'] as String),
      );

  Map<String, dynamic> toJson() => {
        'ownerRoomId': ownerRoomId,
        'otherRoomId': otherRoomId,
        'side': side.name,
      };

  @override
  bool operator ==(Object other) =>
      other is DeletedOverlapRef &&
      ownerRoomId == other.ownerRoomId &&
      otherRoomId == other.otherRoomId &&
      side == other.side;

  @override
  int get hashCode => Object.hash(ownerRoomId, otherRoomId, side);
}

/// A derived (runtime-only) wall. Never serialised.
///
/// Walls are computed by [WallGenerator] from the current [Floor] state.
/// [doors] and [windows] are populated by matching persisted Door/FloorWindow
/// objects against their [wallId] deterministic ID.
class Wall implements Identifiable {
  @override
  final String id;
  final WallType type;
  final Segment segment;
  final double thickness;
  final List<String> roomIds;
  final List<Door> doors;
  final List<FloorWindow> windows;

  /// For internal walls only: the side of [roomIds[0]] that faces this wall.
  /// Used to construct a [DeletedWallRef] when the user deletes the wall.
  final RoomSide? edgeSide;

  /// True when this is an external wall whose segment passes through the
  /// interior of another room (overlapping rooms).  The wall keeps
  /// [WallType.external] so door/window attachment logic is unchanged, but
  /// it is rendered with internal-wall styling (thinner, lighter colour).
  final bool isOverlapping;

  const Wall({
    required this.id,
    required this.type,
    required this.segment,
    required this.thickness,
    required this.roomIds,
    this.doors = const [],
    this.windows = const [],
    this.edgeSide,
    this.isOverlapping = false,
  });

  /// All openings (doors then windows) on this wall.
  List<Opening> get openings => [...doors, ...windows];

  bool get isInternal => type == WallType.internal;
  bool get isExternal => type == WallType.external;

  /// True for both true internal walls and overlapping external walls.
  /// Use this wherever a visual or behavioural distinction is needed.
  bool get rendersAsInternal => isInternal || isOverlapping;

  /// Deterministic ID for an internal wall.
  /// IDs are sorted so (A,B) and (B,A) produce the same string.
  static String internalId(String roomIdA, String roomIdB, RoomSide sideOfA) {
    final sorted = [roomIdA, roomIdB]..sort();
    return '${sorted[0]}_${sorted[1]}_${sideOfA.name}';
  }

  /// Parses the [RoomSide] from an external wall ID of the form
  /// `"${roomId}_${side}_${from}_${to}"`.  Returns null for internal wall IDs.
  static RoomSide? parseSideFromExternalId(String wallId) {
    final parts = wallId.split('_');
    if (parts.length != 4) return null;
    return RoomSide.values.where((s) => s.name == parts[1]).firstOrNull;
  }

  /// Returns true if [wallId] belongs to [roomId] based on the wall ID
  /// naming convention used by [WallGenerator].
  ///
  /// - External walls are `"${roomId}_${side}"` → starts with `"${roomId}_"`.
  /// - Internal walls are `"${sorted[0]}_${sorted[1]}_${side}"`.
  ///   The room can be the first or second segment; `_${roomId}_` catches the
  ///   second position (the trailing `_side` guarantees a closing `_`).
  ///
  /// Centralising this logic here keeps [DeleteRoomCommand] and any future
  /// callers decoupled from the raw ID format.
  static bool idBelongsToRoom(String wallId, String roomId) =>
      wallId.startsWith('${roomId}_') || wallId.contains('_${roomId}_');

  @override
  String toString() => 'Wall($id, $type)';
}
