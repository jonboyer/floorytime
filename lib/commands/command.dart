import '../models/floor.dart';
import '../models/floor_plan.dart';
import '../models/room.dart';

// Re-exported so FloorCommand subclasses see Floor and Room without extra imports.
export '../models/floor.dart';
export '../models/room.dart';

/// A reversible operation on a [FloorPlan].
///
/// Commands are pure: [execute] takes the current state and returns a new
/// state without mutating anything. Undo is handled by the [CommandHistory]
/// storing a snapshot of the state before [execute] was called.
abstract class Command {
  const Command();

  /// Apply this command to [current] and return the new state.
  FloorPlan execute(FloorPlan current);

  /// Human-readable description (e.g. for an undo history panel).
  String get description;

  /// Replaces the active floor in [plan] with [newFloor].
  /// Shared by all commands that mutate a single floor.
  static FloorPlan replaceActiveFloor(FloorPlan plan, Floor newFloor) {
    final floors = List.of(plan.floors);
    floors[plan.activeFloorIndex] = newFloor;
    return plan.copyWith(floors: floors);
  }
}

/// Base class for commands that mutate only the active [Floor].
///
/// Subclasses implement [modifyFloor] instead of [execute]. The base class
/// retrieves the active floor, passes it to [modifyFloor], and re-inserts the
/// result — keeping all multi-floor plumbing in one place.
///
/// Return [floor] unchanged to produce a no-op (a history snapshot is still
/// recorded, matching the existing behaviour of plain [Command]).
abstract class FloorCommand extends Command {
  const FloorCommand();

  /// Apply this command to [floor] and return the modified floor.
  Floor modifyFloor(Floor floor);

  @override
  FloorPlan execute(FloorPlan current) =>
      Command.replaceActiveFloor(current, modifyFloor(current.activeFloor));

  /// Applies [update] to the room with [id] in [floor], leaving all other
  /// rooms unchanged.  Returns [floor] unmodified if no room with [id] exists.
  static Floor updateRoom(
    Floor floor,
    String id,
    Room Function(Room) update,
  ) =>
      floor.copyWith(
        rooms: floor.rooms.map((r) => r.id == id ? update(r) : r).toList(),
      );
}
