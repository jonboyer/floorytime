import 'command.dart';
import '../models/geometry.dart';
import '../utils/list_extensions.dart';

/// Moves all vertices of a soft boundary by [delta] (mm).
class MoveZoneCommand extends FloorCommand {
  final String boundaryId;
  final Point2D delta;

  const MoveZoneCommand({required this.boundaryId, required this.delta});

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.softBoundaries.indexById(boundaryId);
    if (idx == -1) return floor;
    final b = floor.softBoundaries[idx];
    final moved = b.copyWith(
      points: b.points
          .map((p) => Point2D(p.x + delta.x, p.y + delta.y))
          .toList(),
    );
    return floor.copyWith(
      softBoundaries: List.of(floor.softBoundaries)..[idx] = moved,
    );
  }

  @override
  String get description => 'Move zone';
}
