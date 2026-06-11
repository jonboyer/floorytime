import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../models/geometry.dart';
import '../../models/room.dart';
import '../../models/wall.dart';
import '../../state/canvas_state_provider.dart';
import '../../utils/geometry_utils.dart';
import '../tool_context.dart';
import '../tool_handler.dart';

/// Base class for [PlaceDoorHandler] and [PlaceWindowHandler].
///
/// Both tools share the same lifecycle (clear ghost on activate/deactivate),
/// no-op move/up events, and a hover implementation that finds the nearest
/// wall and computes a clamped ghost position.  Subclasses provide:
///   • [nearestWall] — which walls are valid targets (all vs. external only).
///   • [openingWidthMm] — the default width used for ghost-position clamping.
///   • [onPointerDown] — the command to execute when the user clicks.
///   • [onGhostUpdated] — optional hook to update extra ghost state (e.g. swing).
abstract class PlaceOpeningHandler extends ToolHandler {
  Wall? _ghostWall;
  double? _ghostPosition;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void activate(ToolCanvas canvas) => _clearGhost();

  @override
  void deactivate(ToolCanvas canvas) => _clearGhost();

  void _clearGhost() {
    _ghostWall = null;
    _ghostPosition = null;
  }

  // ── No-op events ──────────────────────────────────────────────────────────

  @override
  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {}

  @override
  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {}

  // ── Hover — shared implementation ─────────────────────────────────────────

  /// Returns the nearest valid placement wall at [mm], or null.
  Wall? nearestWall(Point2D mm, List<Wall> walls, double zoom);

  /// The default opening width from [config] (used for ghost-position clamping).
  double openingWidthMm(AppConfig config);

  @override
  void onHover(
    PointerHoverEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    final wall = nearestWall(mm, context.walls, canvas.canvasState.zoom);
    final pos = wall != null
        ? GeometryUtils.clampOpeningPosition(
            mm, wall.segment, openingWidthMm(context.config))
        : null;
    canvas.refresh(() {
      _ghostWall = wall;
      _ghostPosition = pos;
      onGhostUpdated(wall, mm, context.rooms, context.config);
    });
  }

  /// Called inside [canvas.refresh] after [_ghostWall] and [_ghostPosition]
  /// are updated.  Override to set additional ghost fields (e.g. inferred swing
  /// for doors).  Default: no-op.
  void onGhostUpdated(
      Wall? wall, Point2D mm, List<Room> rooms, AppConfig config) {}

  // ── Ghost state accessors (for subclass overlay overrides) ───────────────

  /// The wall currently under the cursor, or null.
  Wall? get ghostWall => _ghostWall;

  /// The clamped position along [ghostWall], or null.
  double? get ghostPosition => _ghostPosition;

  // ── Cursor / highlight ────────────────────────────────────────────────────

  @override
  MouseCursor cursor(CanvasState cs) =>
      _ghostWall != null ? SystemMouseCursors.click : SystemMouseCursors.precise;

  @override
  String? get highlightedWallId => _ghostWall?.id;

  // ── Helper ────────────────────────────────────────────────────────────────

  /// Projects [mm] onto [wall]'s segment and clamps so the opening of
  /// [widthMm] stays fully within the wall.
  double clampedPosition(Point2D mm, Wall wall, double widthMm) =>
      GeometryUtils.clampOpeningPosition(mm, wall.segment, widthMm);
}
