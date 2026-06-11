import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../commands/command.dart';
import '../config/app_config.dart';
import '../models/enums.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../models/wall.dart';
import '../state/canvas_state_provider.dart';
import 'tool_context.dart';

// ─── ToolCanvas ───────────────────────────────────────────────────────────────

/// Minimal surface the canvas exposes to [ToolHandler] implementations.
/// Handlers interact exclusively through this interface, keeping them
/// fully decoupled from Riverpod and the widget tree.
abstract interface class ToolCanvas {
  /// The [BuildContext] of the canvas widget (for dialogs, etc.).
  BuildContext get context;

  /// Whether the canvas widget is still in the tree.
  /// Always check this after an `await` before calling [execute].
  bool get mounted;

  /// Current canvas state (zoom, pan, selection, hover).
  CanvasState get canvasState;

  /// Schedules a widget rebuild (wraps Flutter's `setState`).
  void refresh(void Function() fn);

  /// Converts a screen-space [Offset] to mm-space using the current zoom/pan.
  Point2D toMm(Offset screenPos);

  /// Executes [command] through the undo/redo stack.
  void execute(Command command);

  /// Sets the current selection (pass null to clear).
  void select(Selection? selection);

  /// Sets the current hover highlight (pass null to clear).
  void hover(Selection? hover);
}

// ─── ToolHandler ──────────────────────────────────────────────────────────────

/// Per-tool encapsulation of pointer events, keyboard input, cursor shape,
/// and overlay data.  The [FloorPlanCanvas] delegates all tool-specific logic
/// to the active [ToolHandler] instance.
abstract class ToolHandler {
  // ── Lifecycle ──────────────────────────────────────────────────────────────

  /// Called when this tool becomes the active tool (e.g. to reset transient
  /// state left from a previous activation).
  void activate(ToolCanvas canvas) {}

  /// Called just before switching away from this tool.
  void deactivate(ToolCanvas canvas) {}

  // ── Events ─────────────────────────────────────────────────────────────────

  void onPointerDown(
    PointerDownEvent event,
    ToolCanvas canvas,
    ToolContext context,
  );

  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  );

  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  );

  /// Called when the mouse moves without any button pressed.
  /// Default: do nothing.
  void onHover(
    PointerHoverEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {}

  /// Returns true if the event was consumed (prevents canvas fallback handling).
  bool onKeyEvent(
    KeyEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) =>
      false;

  // ── Cursor ─────────────────────────────────────────────────────────────────

  MouseCursor cursor(CanvasState cs);

  // ── Overlay data ───────────────────────────────────────────────────────────

  Rect2D? ghostRect(List<Room> rooms, AppConfig config) => null;

  /// Ghost rects for all rooms in a group-move (empty when not group-moving).
  List<Rect2D> additionalGhostRects(List<Room> rooms, AppConfig config) =>
      const [];

  /// IDs of rooms currently being moved/hidden so the painter can suppress them.
  Set<String> get ghostRoomIds => const {};

  /// Rubber-band selection rect in mm-space, or null.
  Rect2D? get marqueeRect => null;

  bool get isMovingGhost => false;
  bool get showHandles => true;
  Wall? get ghostDoorWall => null;

  /// Current ghost position along [ghostDoorWall] (0–1), or null.
  /// [config] is required to clamp the position by door width.
  double? ghostDoorPosition(AppConfig config) => null;

  /// Override the door width used for the ghost (null = use config default).
  double? get ghostDoorWidthOverride => null;

  /// Which way the ghost door arc opens.  [PlaceDoorHandler] infers this from
  /// the wall's owning room so the swing always opens into the room.
  DoorSwing get ghostDoorSwing => DoorSwing.left;

  Wall? get ghostWindowWall => null;

  /// Current ghost position along [ghostWindowWall] (0–1), or null.
  double? ghostWindowPosition(AppConfig config) => null;

  /// Override the window width used for the ghost (null = use config default).
  double? get ghostWindowWidthOverride => null;

  /// ID of the window currently being dragged/resized (null = show all).
  /// The FloorPlanPainter suppresses drawing this window so the ghost
  /// in the OverlayPainter is not drawn on top of the original.
  String? get ghostWindowId => null;

  List<Point2D> get boundaryInProgress => const [];
  Point2D? get boundaryGhostEnd => null;

  /// Alignment guide lines in mm-space to show during snapped drags.
  List<Segment> get snapLines => const [];

  /// Live ghost vertices for a zone being moved or vertex-dragged.
  /// Null when no zone drag is in progress.
  List<Point2D>? get zoneGhostPoints => null;

  // ── Measurement tool overlay data ─────────────────────────────────────────

  /// First point of a measurement in mm-space (null when not measuring).
  Point2D? get measureStart => null;

  /// Locked second point of a measurement (null until the user clicks it).
  Point2D? get measureEnd => null;

  /// Current cursor position while the user is dragging toward the second point.
  Point2D? get measureGhost => null;

  /// ID of a wall that should be highlighted to indicate it is a valid
  /// placement target for the current tool (Door / Window).  Null = no highlight.
  String? get highlightedWallId => null;
}
