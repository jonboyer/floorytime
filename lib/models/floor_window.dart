import 'package:uuid/uuid.dart';
import 'opening.dart';
import '../utils/constants.dart';

/// A Ranch Slider window placed on an external wall.
/// Stored on [Floor]; matched to a runtime [Wall] via [wallId] at render time.
///
/// Named [FloorWindow] to avoid clashing with [dart:ui.Window].
class FloorWindow extends Opening {
  @override
  final String id;

  /// Deterministic wall ID (must be an external wall).
  @override
  final String wallId;

  /// Normalised position along the wall segment: 0.0 = start, 1.0 = end.
  @override
  final double positionAlongWall;

  /// Clear opening width in mm (user-defined).
  @override
  final double widthMm;

  /// Frame height in mm (used for elevation drawings in Phase 2).
  final double heightMm;

  @override
  final List<String> roomIds;

  FloorWindow({
    String? id,
    required this.wallId,
    required this.positionAlongWall,
    required this.widthMm,
    this.heightMm = 1200,
    this.roomIds = const [],
  })  : id = id ?? const Uuid().v4(),
        assert(positionAlongWall >= 0.0 && positionAlongWall <= 1.0,
            'FloorWindow positionAlongWall $positionAlongWall is outside [0, 1]'),
        assert(widthMm >= AppConstants.minOpeningWidthMm,
            'FloorWindow widthMm $widthMm is below minimum ${AppConstants.minOpeningWidthMm} mm'),
        assert(heightMm > 0, 'FloorWindow heightMm $heightMm must be > 0');

  factory FloorWindow.fromJson(Map<String, dynamic> json) => FloorWindow(
        id: json['id'] as String,
        wallId: json['wallId'] as String,
        positionAlongWall:
            ((json['positionAlongWall'] as num).toDouble()).clamp(0.0, 1.0),
        widthMm: ((json['widthMm'] as num).toDouble())
            .clamp(AppConstants.minOpeningWidthMm, double.infinity),
        heightMm: ((json['heightMm'] as num?)?.toDouble() ?? 1200.0)
            .clamp(1.0, double.infinity),
        roomIds: (json['roomIds'] as List<dynamic>?)?.cast<String>() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'wallId': wallId,
        'positionAlongWall': positionAlongWall,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'roomIds': roomIds,
      };

  FloorWindow copyWith({
    String? wallId,
    double? positionAlongWall,
    double? widthMm,
    double? heightMm,
    List<String>? roomIds,
  }) =>
      FloorWindow(
        id: id,
        wallId: wallId ?? this.wallId,
        positionAlongWall: positionAlongWall ?? this.positionAlongWall,
        widthMm: widthMm ?? this.widthMm,
        heightMm: heightMm ?? this.heightMm,
        roomIds: roomIds ?? this.roomIds,
      );

  @override
  FloorWindow copyWithPosition(double positionAlongWall) =>
      copyWith(positionAlongWall: positionAlongWall);

  @override
  String toString() => 'FloorWindow($id @ $wallId, pos=$positionAlongWall)';
}
