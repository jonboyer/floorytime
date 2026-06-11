import 'package:uuid/uuid.dart';
import 'floor.dart';
import 'sun_sim_settings.dart';
import '../config/app_config.dart';

/// The root document object. This is what gets serialised to a save file.
///
/// The [floors] array is always present (even for single-storey plans) so the
/// schema does not need to change when multi-storey support is added.
class FloorPlan {
  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime modifiedAt;

  /// Incremented whenever the JSON schema changes, to enable migrations.
  final int schemaVersion;

  /// Document-level config overrides. Merged with app defaults at runtime.
  final AppConfig config;

  final List<Floor> floors;
  final int activeFloorIndex;
  final SunSimSettings sunSimSettings;

  FloorPlan({
    String? id,
    this.name = 'Untitled Plan',
    DateTime? createdAt,
    DateTime? modifiedAt,
    this.schemaVersion = 1,
    AppConfig? config,
    List<Floor>? floors,
    this.activeFloorIndex = 0,
    SunSimSettings? sunSimSettings,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now(),
        modifiedAt = modifiedAt ?? DateTime.now(),
        config = config ?? const AppConfig(),
        floors = floors ?? [Floor()],
        sunSimSettings = sunSimSettings ?? const SunSimSettings();

  /// Convenience accessor for the currently active floor.
  Floor get activeFloor {
    assert(
      activeFloorIndex >= 0 && activeFloorIndex < floors.length,
      'activeFloorIndex $activeFloorIndex is out of range for ${floors.length} floor(s)',
    );
    return floors[activeFloorIndex.clamp(0, floors.length - 1)];
  }

  factory FloorPlan.fromJson(Map<String, dynamic> json) => FloorPlan(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Untitled Plan',
        createdAt: DateTime.parse(json['createdAt'] as String),
        modifiedAt: DateTime.parse(json['modifiedAt'] as String),
        schemaVersion: json['schemaVersion'] as int? ?? 1,
        config: json['config'] != null
            ? AppConfig.fromJson(json['config'] as Map<String, dynamic>)
            : const AppConfig(),
        floors: (json['floors'] as List<dynamic>)
            .map((e) => Floor.fromJson(e as Map<String, dynamic>))
            .toList(),
        activeFloorIndex: json['activeFloorIndex'] as int? ?? 0,
        sunSimSettings: json['sunSimSettings'] != null
            ? SunSimSettings.fromJson(
                json['sunSimSettings'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'modifiedAt': modifiedAt.toIso8601String(),
        'schemaVersion': schemaVersion,
        'config': config.toJson(),
        'floors': floors.map((f) => f.toJson()).toList(),
        'activeFloorIndex': activeFloorIndex,
        'sunSimSettings': sunSimSettings.toJson(),
      };

  FloorPlan copyWith({
    String? name,
    DateTime? modifiedAt,
    AppConfig? config,
    List<Floor>? floors,
    int? activeFloorIndex,
    SunSimSettings? sunSimSettings,
  }) =>
      FloorPlan(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        modifiedAt: modifiedAt ?? DateTime.now(),
        schemaVersion: schemaVersion,
        config: config ?? this.config,
        floors: floors ?? this.floors,
        activeFloorIndex: activeFloorIndex ?? this.activeFloorIndex,
        sunSimSettings: sunSimSettings ?? this.sunSimSettings,
      );

  @override
  String toString() =>
      'FloorPlan($id, "$name", ${floors.length} floor(s))';
}
