import 'package:flutter/gestures.dart';

import '../../commands/add_window_command.dart';
import '../../config/app_config.dart';
import '../../models/floor_window.dart';
import '../../models/geometry.dart';
import '../../models/wall.dart';
import '../hit_tester.dart';
import '../tool_context.dart';
import '../tool_handler.dart';
import 'place_opening_handler.dart';

/// Handles the Place Window tool: hover ghost + click to place on external walls.
class PlaceWindowHandler extends PlaceOpeningHandler {
  // ── PlaceOpeningHandler contract ──────────────────────────────────────────

  @override
  Wall? nearestWall(Point2D mm, List<Wall> walls, double zoom) =>
      HitTester.nearestExternalWallAtPoint(mm, walls, zoom);

  @override
  double openingWidthMm(AppConfig config) => config.windowWidthMm;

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
      canvas.execute(AddWindowCommand(
        FloorWindow(
          wallId: wall.id,
          positionAlongWall: clampedPosition(mm, wall, context.config.windowWidthMm),
          widthMm: context.config.windowWidthMm,
          roomIds: wall.roomIds,
        ),
      ));
    }
  }

  // ── Overlay ───────────────────────────────────────────────────────────────

  @override
  Wall? get ghostWindowWall => ghostWall;

  @override
  double? ghostWindowPosition(AppConfig config) => ghostPosition;
}
