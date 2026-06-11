import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../commands/add_soft_boundary_command.dart';
import '../../models/geometry.dart';
import '../../models/soft_boundary.dart';
import '../../state/canvas_state_provider.dart';
import '../snap_engine.dart';
import '../tool_context.dart';
import '../tool_handler.dart';

/// Handles the Draw Soft Boundary tool: click-to-add-points polyline,
/// Enter to commit, Escape to cancel.
class DrawBoundaryHandler extends ToolHandler {
  List<Point2D> _points = [];
  Point2D? _ghostEnd; // cursor position in mm
  bool _isDrawing = false;

  @override
  void activate(ToolCanvas canvas) => _reset(canvas);

  @override
  void deactivate(ToolCanvas canvas) => _reset(canvas);

  void _reset(ToolCanvas canvas) {
    canvas.refresh(() {
      _points = [];
      _ghostEnd = null;
      _isDrawing = false;
    });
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
      if (_isDrawing) {
        _points = [..._points, snapped];
      } else {
        _isDrawing = true;
        _points = [snapped];
      }
      _ghostEnd = snapped;
    });
  }

  @override
  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (!_isDrawing) return;
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() => _ghostEnd = mm);
  }

  @override
  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    // Boundary persists across clicks — do nothing on pointer up.
  }

  @override
  bool onKeyEvent(
    KeyEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (event is! KeyDownEvent) return false;

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (_isDrawing) {
        _commit(canvas);
        return true;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_isDrawing) {
        _reset(canvas);
        return true;
      }
    }

    return false;
  }

  @override
  void onHover(
    PointerHoverEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (!_isDrawing) return;
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() => _ghostEnd = mm);
  }

  void _commit(ToolCanvas canvas) {
    if (_points.length < 2) {
      _reset(canvas);
      return;
    }
    // Close the polygon by appending the first point if it isn't already there.
    final pts = List.of(_points);
    if (pts.length >= 3 && pts.last != pts.first) {
      pts.add(pts.first);
    }
    canvas.execute(AddSoftBoundaryCommand(SoftBoundary(points: pts)));
    _reset(canvas);
  }

  @override
  MouseCursor cursor(CanvasState cs) => SystemMouseCursors.precise;

  @override
  List<Point2D> get boundaryInProgress => _points;

  @override
  Point2D? get boundaryGhostEnd => _isDrawing ? _ghostEnd : null;
}
