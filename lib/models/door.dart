import 'package:uuid/uuid.dart';
import 'enums.dart';
import 'opening.dart';
import '../utils/constants.dart';

/// A door placed on a wall. Stored on [Floor]; matched to a runtime [Wall]
/// via [wallId] at render time.
class Door extends Opening {
  @override
  final String id;

  /// Deterministic wall ID (see [Wall.internalId]).
  @override
  final String wallId;

  /// Normalised position along the wall segment: 0.0 = start, 1.0 = end.
  @override
  final double positionAlongWall;

  final DoorType type;
  final DoorSwing swing;
  final DoorHinge hinge;

  /// Door clear opening width in mm.
  @override
  final double widthMm;

  @override
  final List<String> roomIds;

  Door({
    String? id,
    required this.wallId,
    required this.positionAlongWall,
    this.type = DoorType.hinged,
    this.swing = DoorSwing.left,
    this.hinge = DoorHinge.top,
    required this.widthMm,
    this.roomIds = const [],
  })  : id = id ?? const Uuid().v4(),
        assert(positionAlongWall >= 0.0 && positionAlongWall <= 1.0,
            'Door positionAlongWall $positionAlongWall is outside [0, 1]'),
        assert(widthMm >= AppConstants.minOpeningWidthMm,
            'Door widthMm $widthMm is below minimum ${AppConstants.minOpeningWidthMm} mm');

  factory Door.fromJson(Map<String, dynamic> json) => Door(
        id: json['id'] as String,
        wallId: json['wallId'] as String,
        positionAlongWall:
            ((json['positionAlongWall'] as num).toDouble()).clamp(0.0, 1.0),
        type: json['type'] == 'sliding' ? DoorType.sliding : DoorType.hinged,
        swing: json['swing'] == 'right' ? DoorSwing.right : DoorSwing.left,
        hinge:
            json['hinge'] == 'bottom' ? DoorHinge.bottom : DoorHinge.top,
        widthMm: ((json['widthMm'] as num).toDouble())
            .clamp(AppConstants.minOpeningWidthMm, double.infinity),
        roomIds: (json['roomIds'] as List<dynamic>?)?.cast<String>() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'wallId': wallId,
        'positionAlongWall': positionAlongWall,
        'type': type.name,
        'swing': swing.name,
        'hinge': hinge.name,
        'widthMm': widthMm,
        'roomIds': roomIds,
      };

  Door copyWith({
    String? wallId,
    double? positionAlongWall,
    DoorType? type,
    DoorSwing? swing,
    DoorHinge? hinge,
    double? widthMm,
    List<String>? roomIds,
  }) =>
      Door(
        id: id,
        wallId: wallId ?? this.wallId,
        positionAlongWall: positionAlongWall ?? this.positionAlongWall,
        type: type ?? this.type,
        swing: swing ?? this.swing,
        hinge: hinge ?? this.hinge,
        widthMm: widthMm ?? this.widthMm,
        roomIds: roomIds ?? this.roomIds,
      );

  @override
  Door copyWithPosition(double positionAlongWall) =>
      copyWith(positionAlongWall: positionAlongWall);

  @override
  String toString() => 'Door($id @ $wallId, pos=$positionAlongWall)';
}
