/// Identifies which canvas entity is currently selected or hovered.
///
/// Used for both [CanvasState.selection] (the persistent user selection) and
/// [CanvasState.hover] (the transient highlight under the cursor).
/// A single sealed class covers both roles so the two fields share one type.
sealed class Selection {
  const Selection();
}

/// A room body is selected/hovered.
final class RoomSelection extends Selection {
  final String roomId;
  const RoomSelection(this.roomId);
}

/// An internal shared wall is selected/hovered.
final class WallSelection extends Selection {
  final String wallId;
  const WallSelection(this.wallId);
}

/// A door opening is selected/hovered.
final class DoorSelection extends Selection {
  final String doorId;
  const DoorSelection(this.doorId);
}

/// A window opening is selected/hovered.
final class WindowSelection extends Selection {
  final String windowId;
  const WindowSelection(this.windowId);
}

/// A soft boundary polyline is selected/hovered.
final class SoftBoundarySelection extends Selection {
  final String boundaryId;
  const SoftBoundarySelection(this.boundaryId);
}

/// Two or more rooms are selected together for group operations.
final class MultiRoomSelection extends Selection {
  final Set<String> roomIds;
  const MultiRoomSelection(this.roomIds);
}
