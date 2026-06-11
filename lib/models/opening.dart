import 'identifiable.dart';
import 'wall.dart';

/// Abstract base for wall openings — entities placed on a wall at a normalised
/// position along its length.
///
/// Concrete subtypes: [Door], [FloorWindow].
///
/// The shared interface lets code that iterates all openings on a wall (e.g.
/// [WallGenerator], [DeleteRoomCommand]) work without knowing the subtype.
/// Subtype-specific rendering and hit-testing still pattern-match on the
/// concrete type — this base carries only the placement contract.
///
/// ## `roomIds` contract
///
/// Every opening tracks which room(s) own its wall via [roomIds]:
/// - **External wall opening**: one entry — the room whose perimeter the wall
///   belongs to.
/// - **Internal wall opening**: two entries — both rooms that share the wall.
/// - **Empty list**: legacy state only, for openings loaded from files written
///   before the `roomIds` field existed. Treat as "unknown"; use
///   [belongsToRoom] which falls back to wall-ID string matching automatically.
///
/// New code must never produce an opening with an empty [roomIds] list.
/// The one-time migration in [Floor.fromJson] populates missing IDs on load,
/// so empty lists are only ever transient during that migration pass.
abstract class Opening implements Identifiable {
  @override
  String get id;

  /// Deterministic wall ID this opening is placed on.
  String get wallId;

  /// Normalised position along the wall segment: 0.0 = start, 1.0 = end.
  double get positionAlongWall;

  /// Clear opening width in mm.
  double get widthMm;

  /// IDs of the room(s) whose wall this opening sits on.
  ///
  /// See the class-level `roomIds` contract for the full invariant.
  List<String> get roomIds;

  /// Returns true if this opening belongs to [roomId].
  ///
  /// Consults [roomIds] when populated; falls back to [Wall.idBelongsToRoom]
  /// for legacy openings whose [roomIds] list is empty.
  bool belongsToRoom(String roomId) => roomIds.isNotEmpty
      ? roomIds.contains(roomId)
      : Wall.idBelongsToRoom(wallId, roomId);

  /// Returns a copy of this opening with [positionAlongWall] replaced.
  /// Used by [WallGenerator] when re-expressing an absolute position as a
  /// fraction of a sub-segment after room resize.
  Opening copyWithPosition(double positionAlongWall);
}
