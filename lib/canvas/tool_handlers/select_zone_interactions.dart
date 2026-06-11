part of 'select_handler.dart';

// ─── Zone interaction builders ────────────────────────────────────────────────

/// Returns a [_MovingZoneVertex] or [_MovingZone] state if the pointer landed
/// on a vertex handle or the body of the currently selected zone, or null if
/// not applicable.
_Interaction? _buildZoneInteraction(
  PointerDownEvent event,
  Point2D mm,
  CanvasState cs,
  ToolContext ctx,
) {
  if (cs.selection case SoftBoundarySelection(:final boundaryId)) {
    final sel = ctx.boundaries.byId(boundaryId);
    if (sel != null) {
      final vIdx = HitTester.zoneVertexAtPoint(mm, sel, cs.zoom);
      if (vIdx >= 0) {
        return _MovingZoneVertex(
          anchorScreen: event.localPosition,
          mmAnchor: mm,
          boundaryId: boundaryId,
          pointsAtStart: List.of(sel.points),
          vertexIndex: vIdx,
        );
      }
      if (HitTester.softBoundaryAtPoint(mm, [sel], cs.zoom) != null) {
        return _MovingZone(
          anchorScreen: event.localPosition,
          mmAnchor: mm,
          boundaryId: boundaryId,
          pointsAtStart: List.of(sel.points),
        );
      }
    }
  }
  return null;
}

// ─── Zone commit helpers ──────────────────────────────────────────────────────

void _commitMoveZone(_MovingZone ia, ToolCanvas canvas) {
  canvas.execute(MoveZoneCommand(
    boundaryId: ia.boundaryId,
    delta: Point2D(
      ia.mmCurrent.x - ia.mmAnchor.x,
      ia.mmCurrent.y - ia.mmAnchor.y,
    ),
  ));
}

void _commitMoveZoneVertex(_MovingZoneVertex ia, ToolCanvas canvas) {
  canvas.execute(MoveZoneVertexCommand(
    boundaryId: ia.boundaryId,
    vertexIndex: ia.vertexIndex,
    newPoint: ia.mmCurrent,
  ));
}

// ─── Zone overlay computations ────────────────────────────────────────────────

/// Returns live ghost polygon vertices during a zone body-move or vertex drag.
/// Returns null when no zone interaction is active.
List<Point2D>? _computeZoneGhostPoints(_Interaction ia) {
  if (ia case final _MovingZone m when m.didMove) {
    final dx = m.mmCurrent.x - m.mmAnchor.x;
    final dy = m.mmCurrent.y - m.mmAnchor.y;
    return m.pointsAtStart.map((p) => Point2D(p.x + dx, p.y + dy)).toList();
  }
  if (ia case final _MovingZoneVertex v) {
    final pts = List<Point2D>.of(v.pointsAtStart);
    pts[v.vertexIndex] = v.mmCurrent;
    // Keep closing duplicate in sync.
    if (pts.length > 1 && v.pointsAtStart.first == v.pointsAtStart.last) {
      if (v.vertexIndex == 0) pts[pts.length - 1] = v.mmCurrent;
      if (v.vertexIndex == pts.length - 1) pts[0] = v.mmCurrent;
    }
    return pts;
  }
  return null;
}
