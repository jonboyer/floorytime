import 'package:uuid/uuid.dart';
import 'door.dart';
import 'floor_window.dart';
import 'opening.dart';
import 'room.dart';
import 'soft_boundary.dart';
import 'wall.dart';

/// One storey of a floor plan.
///
/// [walls] are NOT stored here — they are derived at runtime by [WallGenerator].
/// Deleted internal walls are recorded in [deletedWallRefs] so the generator
/// can exclude them.
class Floor {
  final String id;
  final String label;

  /// Elevation above datum in mm (used by multi-storey in Phase 2).
  final double levelMm;

  final List<Room> rooms;

  /// Internal walls the user has deleted (joined rooms).
  final List<DeletedWallRef> deletedWallRefs;

  /// Overlapping wall segments the user has deleted.
  final List<DeletedOverlapRef> deletedOverlapRefs;

  /// Doors placed on walls. Matched to runtime [Wall] via [Door.wallId].
  final List<Door> doors;

  /// Windows placed on external walls. Matched via [FloorWindow.wallId].
  final List<FloorWindow> windows;

  final List<SoftBoundary> softBoundaries;

  Floor({
    String? id,
    this.label = 'Ground Floor',
    this.levelMm = 0,
    List<Room>? rooms,
    List<DeletedWallRef>? deletedWallRefs,
    List<DeletedOverlapRef>? deletedOverlapRefs,
    List<Door>? doors,
    List<FloorWindow>? windows,
    List<SoftBoundary>? softBoundaries,
  })  : id = id ?? const Uuid().v4(),
        rooms = rooms ?? const [],
        deletedWallRefs = deletedWallRefs ?? const [],
        deletedOverlapRefs = deletedOverlapRefs ?? const [],
        doors = doors ?? const [],
        windows = windows ?? const [],
        softBoundaries = softBoundaries ?? const [];

  factory Floor.fromJson(Map<String, dynamic> json) {
    final rooms = (json['rooms'] as List<dynamic>)
        .map((e) => Room.fromJson(e as Map<String, dynamic>))
        .toList();

    var doors = (json['doors'] as List<dynamic>?)
            ?.map((e) => Door.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const <Door>[];

    var windows = (json['windows'] as List<dynamic>?)
            ?.map((e) => FloorWindow.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const <FloorWindow>[];

    // Migration: populate roomIds on openings from files predating the A3 fix.
    final roomIdSet = rooms.map((r) => r.id).toSet();
    doors = _migrateRoomIds(doors, roomIdSet,
        (d, ids) => d.copyWith(roomIds: ids)) as List<Door>;
    windows = _migrateRoomIds(windows, roomIdSet,
        (w, ids) => w.copyWith(roomIds: ids)) as List<FloorWindow>;

    return Floor(
      id: json['id'] as String,
      label: json['label'] as String? ?? 'Ground Floor',
      levelMm: (json['levelMm'] as num?)?.toDouble() ?? 0,
      rooms: rooms,
      deletedWallRefs: (json['deletedWallRefs'] as List<dynamic>?)
              ?.map((e) => DeletedWallRef.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      deletedOverlapRefs: (json['deletedOverlapRefs'] as List<dynamic>?)
              ?.map((e) =>
                  DeletedOverlapRef.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      doors: doors,
      windows: windows,
      softBoundaries: (json['softBoundaries'] as List<dynamic>?)
              ?.map((e) => SoftBoundary.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }

  /// Fills empty [Opening.roomIds] by matching each opening's wall ID against
  /// [allRoomIds]. Returns the list unchanged if no migration was needed.
  static List<T> _migrateRoomIds<T extends Opening>(
    List<T> openings,
    Set<String> allRoomIds,
    T Function(T, List<String>) withRoomIds,
  ) {
    var changed = false;
    final result = openings.map((o) {
      if (o.roomIds.isNotEmpty) return o;
      final ids = allRoomIds
          .where((rid) => Wall.idBelongsToRoom(o.wallId, rid))
          .toList();
      if (ids.isEmpty) return o;
      changed = true;
      return withRoomIds(o, ids);
    }).toList();
    return changed ? result : openings;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'levelMm': levelMm,
        'rooms': rooms.map((r) => r.toJson()).toList(),
        'deletedWallRefs':
            deletedWallRefs.map((d) => d.toJson()).toList(),
        'deletedOverlapRefs':
            deletedOverlapRefs.map((d) => d.toJson()).toList(),
        'doors': doors.map((d) => d.toJson()).toList(),
        'windows': windows.map((w) => w.toJson()).toList(),
        'softBoundaries':
            softBoundaries.map((s) => s.toJson()).toList(),
      };

  Floor copyWith({
    String? label,
    double? levelMm,
    List<Room>? rooms,
    List<DeletedWallRef>? deletedWallRefs,
    List<DeletedOverlapRef>? deletedOverlapRefs,
    List<Door>? doors,
    List<FloorWindow>? windows,
    List<SoftBoundary>? softBoundaries,
  }) =>
      Floor(
        id: id,
        label: label ?? this.label,
        levelMm: levelMm ?? this.levelMm,
        rooms: rooms ?? this.rooms,
        deletedWallRefs: deletedWallRefs ?? this.deletedWallRefs,
        deletedOverlapRefs: deletedOverlapRefs ?? this.deletedOverlapRefs,
        doors: doors ?? this.doors,
        windows: windows ?? this.windows,
        softBoundaries: softBoundaries ?? this.softBoundaries,
      );

  /// All openings (doors then windows) on this floor.
  List<Opening> get openings => [...doors, ...windows];

  @override
  String toString() => 'Floor($id, "$label", ${rooms.length} rooms)';
}
