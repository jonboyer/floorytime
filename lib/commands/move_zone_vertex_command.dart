import 'command.dart';
import '../models/geometry.dart';
import '../utils/list_extensions.dart';

/// Moves a single vertex of a soft boundary to [newPoint] (mm).
///
/// For closed polygons the first and last points are the same object; when
/// [vertexIndex] is 0 or the closing duplicate index, both ends are updated
/// so the polygon stays closed.
class MoveZoneVertexCommand extends FloorCommand {
  final String boundaryId;
  final int vertexIndex;
  final Point2D newPoint;

  const MoveZoneVertexCommand({
    required this.boundaryId,
    required this.vertexIndex,
    required this.newPoint,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.softBoundaries.indexById(boundaryId);
    if (idx == -1) return floor;
    final b = floor.softBoundaries[idx];
    final pts = List<Point2D>.of(b.points);
    if (vertexIndex < 0 || vertexIndex >= pts.length) return floor;
    pts[vertexIndex] = newPoint;

    // Keep closing duplicate in sync.
    // Check closure on the *original* boundary so that dragging vertex 0
    // (which already mutated pts[0] above) is detected correctly.
    final isClosed = b.points.length > 1 && b.points.first == b.points.last;
    if (isClosed) {
      if (vertexIndex == 0) pts[pts.length - 1] = newPoint;
      if (vertexIndex == pts.length - 1) pts[0] = newPoint;
    }

    return floor.copyWith(
      softBoundaries: List.of(floor.softBoundaries)..[idx] = b.copyWith(points: pts),
    );
  }

  @override
  String get description => 'Move zone vertex';
}
