part of 'select_handler.dart';

// ─── Door / window interaction builders ──────────────────────────────────────

/// Returns a [_ResizingWindow] state if the pointer landed on a resize handle
/// of the currently selected window, or null if not applicable.
_ResizingWindow? _buildWindowResize(
  PointerDownEvent event,
  Point2D mm,
  CanvasState cs,
  ToolContext ctx,
) {
  if (cs.selection case WindowSelection(:final windowId)) {
    for (final wall in ctx.walls) {
      for (final window in wall.windows) {
        if (window.id != windowId) continue;
        final handleIdx = HitTester.windowResizeHandleAtPoint(
            mm, window, wall.segment, cs.zoom);
        if (handleIdx != null) {
          return _ResizingWindow(
            anchorScreen: event.localPosition,
            mmAnchor: mm,
            windowId: windowId,
            wall: wall,
            widthMmAtStart: window.widthMm,
            centerPosAtStart: window.positionAlongWall,
            handleIndex: handleIdx,
          );
        }
      }
    }
  }
  return null;
}

// ─── Door / window commit helpers ────────────────────────────────────────────

void _commitMoveDoor(_MovingDoor ia, ToolCanvas canvas) {
  canvas.execute(MoveDoorCommand(
    doorId: ia.doorId,
    wallId: ia.wall.id,
    newPosition: _clampedPosition(ia.mmCurrent, ia.wall, ia.widthMm),
  ));
}

void _commitMoveWindow(_MovingWindow ia, ToolCanvas canvas) {
  canvas.execute(MoveWindowCommand(
    windowId: ia.windowId,
    wallId: ia.wall.id,
    newPosition: _clampedPosition(ia.mmCurrent, ia.wall, ia.widthMm),
  ));
}

void _commitResizeWindow(_ResizingWindow ia, ToolCanvas canvas) {
  final result = _resizeWindowResult(ia);
  if (result == null) return;
  canvas.execute(UpdateWindowCommand(
    windowId: ia.windowId,
    widthMm: result.$1,
    positionAlongWall: result.$2,
    wallId: ia.wall.id,
  ));
}

// ─── Door / window overlay computations ──────────────────────────────────────

/// Computes (newWidthMm, newCenterT) for the current window-resize drag,
/// or null if the result would be degenerate / below the minimum size.
(double, double)? _resizeWindowResult(_ResizingWindow ia) {
  final basis = GeometryUtils.wallBasis(ia.wall.segment);
  if (basis == null) return null;
  final wallLen = basis.length;

  // Project cursor onto wall (unclamped t).
  final draggedT =
      GeometryUtils.projectOntoSegment(ia.mmCurrent, ia.wall.segment);

  // Fixed endpoint in t-space (the handle that is NOT being dragged).
  final hw = ia.widthMmAtStart / 2 / wallLen;
  final fixedT = ia.handleIndex == 0
      ? ia.centerPosAtStart + hw // dragging start → end is fixed
      : ia.centerPosAtStart - hw; // dragging end → start is fixed

  final newStartT = min(draggedT, fixedT);
  final newEndT = max(draggedT, fixedT);

  const minWidthMm = 100.0;
  final newWidthMm = (newEndT - newStartT) * wallLen;
  if (newWidthMm < minWidthMm) return null;
  // Guard: window wider than wall would invert the clamp bounds → crash.
  if (newWidthMm >= wallLen) return null;

  final newCenterT = (newStartT + newEndT) / 2;
  // Clamp so the window stays entirely within the wall.
  final clampedT = newCenterT.clamp(
      newWidthMm / 2 / wallLen, 1.0 - newWidthMm / 2 / wallLen);

  return (newWidthMm, clampedT);
}

double _clampedPosition(Point2D mm, Wall wall, double widthMm) =>
    GeometryUtils.clampOpeningPosition(mm, wall.segment, widthMm);
