import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../commands/add_room_command.dart';
import '../../config/app_config.dart';
import '../../models/geometry.dart';
import '../../models/room.dart';
import '../../state/canvas_state_provider.dart';
import '../../utils/constants.dart';
import '../../utils/geometry_utils.dart';
import '../snap_engine.dart';
import '../tool_context.dart';
import '../tool_handler.dart';

/// Handles the Draw Room tool: rubber-band rect drawing.
class DrawRoomHandler extends ToolHandler {
  Point2D? _mmAnchor;
  Point2D? _mmCurrent;
  Offset? _screenAnchor; // used to check drag threshold (§4.2)
  bool _aboveThreshold = false;
  List<Segment> _snapLines = const [];

  @override
  void activate(ToolCanvas canvas) {
    _mmAnchor = null;
    _mmCurrent = null;
    _screenAnchor = null;
    _aboveThreshold = false;
    _snapLines = const [];
  }

  @override
  void deactivate(ToolCanvas canvas) {
    _mmAnchor = null;
    _mmCurrent = null;
    _screenAnchor = null;
    _aboveThreshold = false;
    _snapLines = const [];
  }

  @override
  void onPointerDown(
    PointerDownEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final mm = canvas.toMm(event.localPosition);
    final snapped = SnapEngine.snapPoint(mm, mm, context.rooms, context.config);
    canvas.refresh(() {
      _mmAnchor = snapped;
      _mmCurrent = snapped;
      _screenAnchor = event.localPosition;
      _aboveThreshold = false;
    });
  }

  @override
  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (_mmAnchor == null) return;
    // §4.2 — suppress ghost until the drag clears the misclick threshold.
    if (!_aboveThreshold &&
        _screenAnchor != null &&
        (event.localPosition - _screenAnchor!).distance >
            AppConstants.dragThresholdPx) {
      _aboveThreshold = true;
    }
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() {
      var (snapped, lines) = SnapEngine.snapPointWithLines(mm, _mmAnchor!, context.rooms, context.config);
      // §4.1 — Shift held: constrain to square by matching the longer axis.
      if (HardwareKeyboard.instance.isShiftPressed) {
        final dx = (snapped.x - _mmAnchor!.x).abs();
        final dy = (snapped.y - _mmAnchor!.y).abs();
        final size = dx > dy ? dx : dy;
        snapped = Point2D(
          _mmAnchor!.x + (snapped.x >= _mmAnchor!.x ? size : -size),
          _mmAnchor!.y + (snapped.y >= _mmAnchor!.y ? size : -size),
        );
        lines = const []; // square-constrained corner isn't a true snap
      }
      _mmCurrent = snapped;
      _snapLines = lines;
    });
  }

  @override
  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    final anchor = _mmAnchor;
    final current = _mmCurrent;
    if (anchor != null && current != null) {
      final rect = GeometryUtils.rectFromPoints(anchor, current);
      if (rect.width >= AppConstants.minRoomSizeMm &&
          rect.height >= AppConstants.minRoomSizeMm) {
        canvas.execute(
          AddRoomCommand(Room(label: context.config.defaultRoomLabel, bounds: rect)),
        );
      }
    }
    canvas.refresh(() {
      _mmAnchor = null;
      _mmCurrent = null;
      _snapLines = const [];
    });
  }

  @override
  MouseCursor cursor(CanvasState cs) => SystemMouseCursors.precise;

  @override
  List<Segment> get snapLines => _snapLines;

  @override
  Rect2D? ghostRect(List<Room> rooms, AppConfig config) {
    // §4.2 — don't show the ghost until the drag exceeds the misclick threshold.
    if (!_aboveThreshold) return null;
    final anchor = _mmAnchor;
    final current = _mmCurrent;
    if (anchor == null || current == null) return null;
    return GeometryUtils.rectFromPoints(anchor, current);
  }
}
