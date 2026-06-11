import 'package:flutter/gestures.dart';

import '../../commands/add_door_command.dart';
import '../../config/app_config.dart';
import '../../models/door.dart';
import '../../models/enums.dart';
import '../../models/geometry.dart';
import '../../models/room.dart';
import '../../models/wall.dart';
import '../../utils/geometry_utils.dart';
import '../../utils/list_extensions.dart';
import '../hit_tester.dart';
import '../tool_context.dart';
import '../tool_handler.dart';
import 'place_opening_handler.dart';

/// Handles the Place Door tool: hover ghost + click to place.
class PlaceDoorHandler extends PlaceOpeningHandler {
  /// Swing inferred from the current ghost wall so the arc opens into the room.
  DoorSwing _inferredSwing = DoorSwing.left;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void activate(ToolCanvas canvas) {
    super.activate(canvas);
    _inferredSwing = DoorSwing.left;
  }

  @override
  void deactivate(ToolCanvas canvas) {
    super.deactivate(canvas);
    _inferredSwing = DoorSwing.left;
  }

  // ── PlaceOpeningHandler contract ──────────────────────────────────────────

  @override
  Wall? nearestWall(Point2D mm, List<Wall> walls, double zoom) =>
      HitTester.nearestWallAtPoint(mm, walls, zoom);

  @override
  double openingWidthMm(AppConfig config) => config.doorWidthMm;

  @override
  void onGhostUpdated(
      Wall? wall, Point2D mm, List<Room> rooms, AppConfig config) {
    _inferredSwing =
        wall != null ? _inferSwing(wall, rooms) : DoorSwing.left;
  }

  // ── Pointer down ──────────────────────────────────────────────────────────

  @override
  void onPointerDown(
    PointerDownEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    final wall = nearestWall(mm, context.walls, canvas.canvasState.zoom);
    if (wall != null) {
      canvas.execute(AddDoorCommand(
        Door(
          wallId: wall.id,
          positionAlongWall: clampedPosition(mm, wall, context.config.doorWidthMm),
          widthMm: context.config.doorWidthMm,
          swing: _inferSwing(wall, context.rooms),
          roomIds: wall.roomIds,
        ),
      ));
    }
  }

  // ── Overlay ───────────────────────────────────────────────────────────────

  @override
  Wall? get ghostDoorWall => ghostWall;

  @override
  double? ghostDoorPosition(AppConfig config) => ghostPosition;

  @override
  DoorSwing get ghostDoorSwing => _inferredSwing;

  // ── Swing inference ───────────────────────────────────────────────────────

  /// Infers the swing direction that makes the door open into the owning room.
  /// Falls back to [DoorSwing.left] if the wall has no room or is degenerate.
  static DoorSwing _inferSwing(Wall wall, List<Room> rooms) {
    if (wall.roomIds.isEmpty) return DoorSwing.left;
    final room = rooms.byId(wall.roomIds.first);
    if (room == null) return DoorSwing.left;
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return DoorSwing.left;
    final mid = wall.segment.midpoint;
    final toCenterX = room.bounds.center.x - mid.x;
    final toCenterY = room.bounds.center.y - mid.y;
    // +pdx/pdy (left-swing) points toward the room interior when dot > 0.
    final dot = toCenterX * basis.pdx + toCenterY * basis.pdy;
    return dot >= 0 ? DoorSwing.left : DoorSwing.right;
  }
}
