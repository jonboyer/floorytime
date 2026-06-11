import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:math';

import '../../commands/delete_door_command.dart';
import '../../commands/delete_room_command.dart';
import '../../commands/delete_rooms_command.dart';
import '../../commands/delete_soft_boundary_command.dart';
import '../../commands/delete_overlap_wall_command.dart';
import '../../commands/delete_wall_command.dart';
import '../../commands/delete_window_command.dart';
import '../../commands/move_door_command.dart';
import '../../commands/move_room_command.dart';
import '../../commands/move_rooms_command.dart';
import '../../commands/move_window_command.dart';
import '../../commands/move_zone_command.dart';
import '../../commands/move_zone_vertex_command.dart';
import '../../commands/rename_room_command.dart';
import '../../commands/update_window_command.dart';
import '../../commands/resize_room_command.dart';
import '../../config/app_config.dart';
import '../../models/geometry.dart';
import '../../models/room.dart';
import '../../models/wall.dart';
import '../../state/canvas_state_provider.dart';
import '../../utils/constants.dart';
import '../../utils/geometry_utils.dart';
import '../../utils/list_extensions.dart';
import '../hit_tester.dart';
import '../snap_engine.dart';
import '../tool_context.dart';
import '../tool_handler.dart';

part 'select_interactions.dart';
part 'select_room_interactions.dart';
part 'select_door_window_interactions.dart';
part 'select_zone_interactions.dart';

// ─── Handler ──────────────────────────────────────────────────────────────────

/// Handles the Select tool: hit-testing, room move/resize, door/window move,
/// hover highlighting, and Delete key deletion.
class SelectHandler extends ToolHandler {
  // ── Interaction state ──────────────────────────────────────────────────────

  _Interaction _ia = const _Idle();

  // Double-click rename tracking (persists across interactions).
  DateTime? _lastTapTime;
  String? _lastTapRoomId;

  // Snap alignment lines — recomputed in ghostRect / additionalGhostRects.
  List<Segment> _snapLines = const [];

  // ── ToolHandler lifecycle ──────────────────────────────────────────────────

  @override
  void activate(ToolCanvas canvas) => _reset();

  @override
  void deactivate(ToolCanvas canvas) => _reset();

  void _reset() {
    _ia = const _Idle();
    _lastTapTime = null;
    _lastTapRoomId = null;
    _snapLines = const [];
  }

  // ── Pointer down ───────────────────────────────────────────────────────────

  @override
  void onPointerDown(
    PointerDownEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    final cs = canvas.canvasState;

    // Priority order: room resize > group move > zone vertex/body >
    //                 window resize > general hit-test dispatch.
    // Room resize handles are checked inside hitTest via selectedRoom.
    final groupMove = _buildGroupMove(event, mm, cs, context);
    if (groupMove != null) { canvas.refresh(() => _ia = groupMove); return; }

    final zoneIa = _buildZoneInteraction(event, mm, cs, context);
    if (zoneIa != null) { canvas.refresh(() => _ia = zoneIa); return; }

    final winResize = _buildWindowResize(event, mm, cs, context);
    if (winResize != null) { canvas.refresh(() => _ia = winResize); return; }

    final selectedRoom = cs.selection is RoomSelection
        ? context.rooms.byId((cs.selection as RoomSelection).roomId)
        : null;
    final hit = HitTester.hitTest(
        mm, context.rooms, context.walls, context.boundaries, cs.zoom,
        selectedRoom: selectedRoom);
    _dispatchHit(hit, event, mm, canvas, context);
  }

  // Dispatches a general hit-test result to the appropriate interaction start.
  void _dispatchHit(
    HitTestResult? hit,
    PointerDownEvent event,
    Point2D mm,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    _lastTapTime = null;
    _lastTapRoomId = null;
    switch (hit) {
      case HitResizeHandle(:final room, :final handle):
        canvas.refresh(() => _ia = _Resizing(
              anchorScreen: event.localPosition,
              mmAnchor: mm,
              roomId: room.id,
              boundsAtStart: room.bounds,
              handle: handle,
            ));

      case HitDoor(:final door, :final wall):
        canvas.select(DoorSelection(door.id));
        canvas.refresh(() {
          _ia = _MovingDoor(
            anchorScreen: event.localPosition,
            mmAnchor: mm,
            doorId: door.id,
            wall: wall,
            widthMm: door.widthMm,
          );
        });

      case HitWindow(:final window, :final wall):
        canvas.select(WindowSelection(window.id));
        canvas.refresh(() {
          _ia = _MovingWindow(
            anchorScreen: event.localPosition,
            mmAnchor: mm,
            windowId: window.id,
            wall: wall,
            widthMm: window.widthMm,
          );
        });

      case HitWall(:final wall):
        canvas.select(WallSelection(wall.id));

      case HitSoftBoundary(:final boundary):
        canvas.select(SoftBoundarySelection(boundary.id));
        canvas.refresh(() {
          _ia = _MovingZone(
            anchorScreen: event.localPosition,
            mmAnchor: mm,
            boundaryId: boundary.id,
            pointsAtStart: List.of(boundary.points),
          );
        });

      case HitRoom(:final room):
        _handleRoomHit(room, event, mm, canvas);
        return; // _handleRoomHit manages _lastTap* fields itself

      case null:
        canvas.select(null);
        canvas.refresh(() => _ia = _MarqueeSelecting(mmAnchor: mm));
    }
  }

  // Handles a pointer-down that landed on a room: shift-toggle, double-click
  // rename, and single-click move start.
  void _handleRoomHit(
    Room room,
    PointerDownEvent event,
    Point2D mm,
    ToolCanvas canvas,
  ) {
    final cs = canvas.canvasState;

    // Shift+click: toggle this room in/out of the multi-selection.
    if (HardwareKeyboard.instance.isShiftPressed) {
      final existing = cs.selection;
      final Set<String> current = switch (existing) {
        RoomSelection(:final roomId) => {roomId},
        MultiRoomSelection(:final roomIds) => Set.of(roomIds),
        _ => {},
      };
      if (current.contains(room.id)) {
        current.remove(room.id);
      } else {
        current.add(room.id);
      }
      if (current.isEmpty) {
        canvas.select(null);
      } else if (current.length == 1) {
        canvas.select(RoomSelection(current.first));
      } else {
        canvas.select(MultiRoomSelection(current));
      }
      _lastTapTime = null;
      _lastTapRoomId = null;
      return;
    }

    canvas.select(RoomSelection(room.id));

    final now = DateTime.now();
    if (_lastTapRoomId == room.id &&
        _lastTapTime != null &&
        now.difference(_lastTapTime!) < const Duration(milliseconds: 350)) {
      _showRenameDialog(room, canvas);
      _lastTapTime = null;
      _lastTapRoomId = null;
      return;
    }
    _lastTapTime = now;
    _lastTapRoomId = room.id;

    canvas.refresh(() {
      _ia = _MovingRoom(
        anchorScreen: event.localPosition,
        mmAnchor: mm,
        roomId: room.id,
        boundsAtStart: room.bounds,
      );
    });
  }

  // ── Pointer move ───────────────────────────────────────────────────────────

  @override
  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() {
      switch (_ia) {
        case final _MovingRoom ia:       ia.updateDrag(mm, event.localPosition);
        case final _MovingDoor ia:       ia.updateDrag(mm, event.localPosition);
        case final _MovingWindow ia:     ia.updateDrag(mm, event.localPosition);
        case final _MovingRooms ia:      ia.updateDrag(mm, event.localPosition);
        case final _MovingZone ia:       ia.updateDrag(mm, event.localPosition);
        case final _Resizing ia:         ia.mmCurrent = mm;
        case final _ResizingWindow ia:   ia.mmCurrent = mm;
        case final _MovingZoneVertex ia: ia.mmCurrent = mm;
        case final _MarqueeSelecting ia: ia.mmCurrent = mm;
        case _Idle(): break;
      }
    });
  }

  // ── Pointer up ─────────────────────────────────────────────────────────────

  @override
  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final rooms = context.rooms;
    final config = context.config;
    switch (_ia) {
      case final _MovingRoom ia:
        if (ia.didMove) _commitMove(ia, rooms, config, canvas);
      case final _Resizing ia:
        _commitResize(ia, config, canvas);
      case final _MovingDoor ia:
        if (ia.didMove) _commitMoveDoor(ia, canvas);
      case final _MovingWindow ia:
        if (ia.didMove) _commitMoveWindow(ia, canvas);
      case final _ResizingWindow ia:
        _commitResizeWindow(ia, canvas);
      case final _MovingRooms ia:
        if (ia.didMove) _commitMoveRooms(ia, rooms, config, canvas);
      case final _MarqueeSelecting ia:
        _commitMarquee(ia, rooms, canvas);
      case final _MovingZone ia:
        if (ia.didMove) _commitMoveZone(ia, canvas);
      case final _MovingZoneVertex ia:
        _commitMoveZoneVertex(ia, canvas);
      case _Idle():
        break;
    }
    canvas.refresh(_reset);
  }

  // ── Key events ─────────────────────────────────────────────────────────────

  @override
  bool onKeyEvent(
    KeyEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.delete &&
        event.logicalKey != LogicalKeyboardKey.backspace) {
      return false;
    }

    final walls = context.walls;
    final cs = canvas.canvasState;
    switch (cs.selection) {
      case MultiRoomSelection(:final roomIds):
        canvas.execute(DeleteRoomsCommand(roomIds: roomIds));
        canvas.select(null);
        return true;

      case DoorSelection(:final doorId):
        canvas.execute(DeleteDoorCommand(doorId: doorId));
        canvas.select(null);
        return true;

      case WindowSelection(:final windowId):
        canvas.execute(DeleteWindowCommand(windowId: windowId));
        canvas.select(null);
        return true;

      case SoftBoundarySelection(:final boundaryId):
        canvas.execute(DeleteSoftBoundaryCommand(boundaryId: boundaryId));
        canvas.select(null);
        return true;

      case WallSelection(:final wallId):
        final wall = walls.byId(wallId);
        if (wall != null) {
          if (wall.isInternal &&
              wall.roomIds.length == 2 &&
              wall.edgeSide != null) {
            // True shared-edge internal wall → create open passage.
            canvas.execute(DeleteWallCommand(
              roomIdA: wall.roomIds[0],
              roomIdB: wall.roomIds[1],
              edgeSide: wall.edgeSide!,
            ));
          } else if (wall.isOverlapping && wall.roomIds.length == 2) {
            // Overlapping wall → suppress the overlapping segment.
            final side = Wall.parseSideFromExternalId(wall.id);
            if (side != null) {
              canvas.execute(DeleteOverlapWallCommand(
                ownerRoomId: wall.roomIds[0],
                otherRoomId: wall.roomIds[1],
                side: side,
              ));
            }
          }
          canvas.select(null);
        }
        return true;

      case RoomSelection(:final roomId):
        canvas.execute(DeleteRoomCommand(roomId: roomId));
        canvas.select(null);
        return true;

      case null:
        return false;
    }
  }

  // ── Hover ──────────────────────────────────────────────────────────────────

  @override
  void onHover(
    PointerHoverEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    final cs = canvas.canvasState;
    final hit = HitTester.hitTest(
        mm, context.rooms, context.walls, context.boundaries, cs.zoom);
    final hov = switch (hit) {
      HitDoor(:final door) => DoorSelection(door.id),
      HitWindow(:final window) => WindowSelection(window.id),
      HitWall(:final wall) => WallSelection(wall.id),
      HitSoftBoundary(:final boundary) => SoftBoundarySelection(boundary.id),
      HitRoom(:final room) => RoomSelection(room.id),
      HitResizeHandle(:final room) => RoomSelection(room.id),
      null => null,
    };
    canvas.hover(hov);
  }

  // ── Cursor ─────────────────────────────────────────────────────────────────

  @override
  MouseCursor cursor(CanvasState cs) {
    if (_ia case final _Resizing ia) return HitTester.cursorForHandle(ia.handle);
    if (_ia case final _ResizingWindow ia) {
      return ia.wall.segment.isVertical
          ? SystemMouseCursors.resizeUpDown
          : SystemMouseCursors.resizeLeftRight;
    }
    if (_ia is _MovingRooms) return SystemMouseCursors.move;
    if (_ia is _MovingZone) return SystemMouseCursors.move;
    if (_ia is _MovingZoneVertex) return SystemMouseCursors.precise;
    // Show move cursor when hovering any room that's part of the multi-selection.
    if (cs.selection case MultiRoomSelection(:final roomIds)) {
      if (cs.hover case RoomSelection(:final roomId) when roomIds.contains(roomId)) {
        return SystemMouseCursors.move;
      }
    }
    if (cs.hover case DoorSelection()) return SystemMouseCursors.move;
    if (cs.hover case WindowSelection()) return SystemMouseCursors.move;
    if (cs.hover case WallSelection()) return SystemMouseCursors.click;
    if (cs.hover case SoftBoundarySelection()) return SystemMouseCursors.move;
    if (cs.hover case RoomSelection()) return SystemMouseCursors.move;
    return SystemMouseCursors.basic;
  }

  // ── Overlay ────────────────────────────────────────────────────────────────

  @override
  Rect2D? ghostRect(List<Room> rooms, AppConfig config) {
    final (rect, lines) = _computeRoomGhostRect(_ia, rooms, config);
    _snapLines = lines;
    return rect;
  }

  @override
  List<Segment> get snapLines => _snapLines;

  @override
  bool get isMovingGhost =>
      switch (_ia) { final _MovingRoom ia => ia.didMove, _ => false };

  @override
  bool get showHandles =>
      _ia is _Idle ||
      _ia is _MovingDoor ||
      _ia is _MovingWindow ||
      _ia is _ResizingWindow;

  @override
  List<Rect2D> additionalGhostRects(List<Room> rooms, AppConfig config) {
    final (rects, lines) = _computeAdditionalGhostRects(_ia, rooms, config);
    _snapLines = lines;
    return rects;
  }

  @override
  Set<String> get ghostRoomIds {
    if (_ia case final _MovingRooms ia when ia.didMove) return ia.roomIds;
    // Single-room move is handled via isMovingGhost / ghostRoomId on ToolHandler.
    return const {};
  }

  @override
  Rect2D? get marqueeRect {
    if (_ia case final _MarqueeSelecting ia) {
      return GeometryUtils.rectFromPoints(ia.mmAnchor, ia.mmCurrent);
    }
    return null;
  }

  @override
  List<Point2D>? get zoneGhostPoints => _computeZoneGhostPoints(_ia);

  @override
  Wall? get ghostDoorWall => switch (_ia) {
        final _MovingDoor ia when ia.didMove => ia.wall,
        _ => null,
      };

  @override
  double? ghostDoorPosition(AppConfig config) {
    if (_ia case final _MovingDoor ia when ia.didMove) {
      return _clampedPosition(ia.mmCurrent, ia.wall, ia.widthMm);
    }
    return null;
  }

  @override
  double? get ghostDoorWidthOverride =>
      switch (_ia) { final _MovingDoor ia => ia.widthMm, _ => null };

  @override
  Wall? get ghostWindowWall => switch (_ia) {
        final _MovingWindow ia when ia.didMove => ia.wall,
        final _ResizingWindow ia => ia.wall,
        _ => null,
      };

  @override
  double? ghostWindowPosition(AppConfig config) {
    if (_ia case final _MovingWindow ia when ia.didMove) {
      return _clampedPosition(ia.mmCurrent, ia.wall, ia.widthMm);
    }
    if (_ia case final _ResizingWindow ia) {
      final result = _resizeWindowResult(ia);
      return result?.$2;
    }
    return null;
  }

  @override
  double? get ghostWindowWidthOverride => switch (_ia) {
        final _MovingWindow ia => ia.widthMm,
        final _ResizingWindow ia => _resizeWindowResult(ia)?.$1,
        _ => null,
      };

  @override
  String? get ghostWindowId => switch (_ia) {
        final _MovingWindow ia when ia.didMove => ia.windowId,
        final _ResizingWindow ia => ia.windowId,
        _ => null,
      };
}
