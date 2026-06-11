import '../config/app_config.dart';
import '../models/room.dart';
import '../models/soft_boundary.dart';
import '../models/wall.dart';

/// Bundles the floor-plan entities and configuration that [ToolHandler] event
/// methods receive on every pointer / keyboard event.
///
/// Adding a new entity type to the data model becomes a single field addition
/// here rather than a signature change across all 5 event methods × N handlers.
class ToolContext {
  final List<Room> rooms;
  final List<Wall> walls;
  final List<SoftBoundary> boundaries;
  final AppConfig config;

  const ToolContext({
    required this.rooms,
    required this.walls,
    required this.boundaries,
    required this.config,
  });
}
