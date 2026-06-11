/// Whether a wall borders another room (internal) or the outside (external).
enum WallType { internal, external }

/// Whether a door is a hinged swing door or a sliding door (ranch slider).
enum DoorType { hinged, sliding }

/// Which direction the door arc swings (hinged) or the panel parks (sliding).
enum DoorSwing { left, right }

/// Which side of the wall segment the hinge sits on (hinged doors only).
enum DoorHinge { top, bottom }

/// Visual style for soft boundary lines.
enum SoftBoundaryStyle { dashed, dotted, coloured, hatched }

/// Fill style for the interior of a closed zone polygon.
enum ZoneFillStyle { none, solid, hatched }

/// The currently active tool on the canvas.
enum ToolMode { select, drawRoom, placeDoor, placeWindow, drawSoftBoundary, measure }

/// The four sides of a room rectangle.
enum RoomSide {
  top,
  right,
  bottom,
  left;

  /// The side directly opposite this one.
  RoomSide get opposite => switch (this) {
        RoomSide.top => RoomSide.bottom,
        RoomSide.bottom => RoomSide.top,
        RoomSide.left => RoomSide.right,
        RoomSide.right => RoomSide.left,
      };

  /// Parses a JSON string produced by [name].
  /// Falls back to [RoomSide.top] for unrecognised values so that a
  /// corrupted or version-mismatched file doesn't crash on load.
  static RoomSide fromJson(String value) =>
      RoomSide.values.firstWhere(
        (s) => s.name == value,
        orElse: () => RoomSide.top,
      );
}
