import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/geometry.dart';
import '../../state/canvas_state_provider.dart';
import '../tool_context.dart';
import '../tool_handler.dart';

/// Measurement tool — click two points to display the distance between them.
///
/// State machine:
///   idle      — no start point yet; click sets the start.
///   measuring — start set, awaiting second click; hover updates the ghost end.
///   locked    — both points set; measurement displayed until next click or Escape.
class MeasureHandler extends ToolHandler {
  Point2D? _startMm;
  Point2D? _endMm;
  Point2D? _ghostMm;

  @override
  Point2D? get measureStart => _startMm;

  @override
  Point2D? get measureEnd => _endMm;

  @override
  Point2D? get measureGhost => _ghostMm;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void activate(ToolCanvas canvas) {
    _startMm = null;
    _endMm = null;
    _ghostMm = null;
  }

  @override
  void deactivate(ToolCanvas canvas) {
    _startMm = null;
    _endMm = null;
    _ghostMm = null;
    canvas.refresh(() {});
  }

  // ── Events ─────────────────────────────────────────────────────────────────

  @override
  void onPointerDown(
    PointerDownEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (event.buttons != 1) return;
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() {
      if (_startMm == null || _endMm != null) {
        // Idle or locked → start a fresh measurement.
        _startMm = mm;
        _endMm = null;
        _ghostMm = mm;
      } else {
        // Second click → lock the measurement.
        _endMm = mm;
        _ghostMm = null;
      }
    });
  }

  @override
  void onPointerMove(
    PointerMoveEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (_startMm == null || _endMm != null) return;
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() => _ghostMm = mm);
  }

  @override
  void onPointerUp(
    PointerUpEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {}

  @override
  void onHover(
    PointerHoverEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (_startMm == null || _endMm != null) return;
    final mm = canvas.toMm(event.localPosition);
    canvas.refresh(() => _ghostMm = mm);
  }

  @override
  bool onKeyEvent(
    KeyEvent event,
    ToolCanvas canvas,
    ToolContext context,
  ) {
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      final wasActive = _startMm != null;
      canvas.refresh(() {
        _startMm = null;
        _endMm = null;
        _ghostMm = null;
      });
      // Only consume if a measurement was in progress so Escape while idle
      // still falls through to switching back to the select tool.
      return wasActive;
    }
    return false;
  }

  @override
  MouseCursor cursor(CanvasState cs) => SystemMouseCursors.precise;
}
