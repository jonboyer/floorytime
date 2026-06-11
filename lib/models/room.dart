import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:uuid/uuid.dart';
import 'geometry.dart';
import 'identifiable.dart';
import '../utils/constants.dart';

/// A rectangular floor space on the plan.
class Room implements Identifiable {
  @override
  final String id;
  final String label;
  final Rect2D bounds;

  /// Offset from the room centre for label placement. (0, 0) = centred.
  final Point2D labelOffset;
  final bool isLabelVisible;

  /// Optional hex colour string (e.g. '#E8D5B7'). Null = use default palette tint.
  final String? colorOverride;

  Room({
    String? id,
    required this.label,
    required this.bounds,
    Point2D? labelOffset,
    this.isLabelVisible = true,
    this.colorOverride,
  })  : id = id ?? const Uuid().v4(),
        labelOffset = labelOffset ?? const Point2D(0, 0),
        assert(bounds.width >= AppConstants.minRoomSizeMm,
            'Room width ${bounds.width} mm is below minimum ${AppConstants.minRoomSizeMm} mm'),
        assert(bounds.height >= AppConstants.minRoomSizeMm,
            'Room height ${bounds.height} mm is below minimum ${AppConstants.minRoomSizeMm} mm'),
        assert(bounds.width <= AppConstants.maxRoomSizeMm,
            'Room width ${bounds.width} mm exceeds maximum ${AppConstants.maxRoomSizeMm} mm'),
        assert(bounds.height <= AppConstants.maxRoomSizeMm,
            'Room height ${bounds.height} mm exceeds maximum ${AppConstants.maxRoomSizeMm} mm');

  factory Room.fromJson(Map<String, dynamic> json) {
    final b = json['bounds'] as Map<String, dynamic>;
    final id = json['id'] as String;

    final rawW = (b['width'] as num).toDouble();
    final rawH = (b['height'] as num).toDouble();
    final clampedW =
        rawW.clamp(AppConstants.minRoomSizeMm, AppConstants.maxRoomSizeMm);
    final clampedH =
        rawH.clamp(AppConstants.minRoomSizeMm, AppConstants.maxRoomSizeMm);

    if (kDebugMode && (clampedW != rawW || clampedH != rawH)) {
      debugPrint(
        'Room.fromJson: room $id bounds clamped on load '
        '(width $rawW→$clampedW mm, height $rawH→$clampedH mm). '
        'File may have been written with different constraints.',
      );
    }

    return Room(
      id: id,
      label: json['label'] as String,
      bounds: Rect2D(
        x: (b['x'] as num).toDouble(),
        y: (b['y'] as num).toDouble(),
        width: clampedW,
        height: clampedH,
      ),
      labelOffset: json['labelOffset'] != null
          ? Point2D.fromJson(json['labelOffset'] as Map<String, dynamic>)
          : const Point2D(0, 0),
      isLabelVisible: json['isLabelVisible'] as bool? ?? true,
      colorOverride: json['colorOverride'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'bounds': bounds.toJson(),
        'labelOffset': labelOffset.toJson(),
        'isLabelVisible': isLabelVisible,
        if (colorOverride != null) 'colorOverride': colorOverride,
      };

  Room copyWith({
    String? label,
    Rect2D? bounds,
    Point2D? labelOffset,
    bool? isLabelVisible,
    String? colorOverride,
    bool clearColorOverride = false,
  }) =>
      Room(
        id: id,
        label: label ?? this.label,
        bounds: bounds ?? this.bounds,
        labelOffset: labelOffset ?? this.labelOffset,
        isLabelVisible: isLabelVisible ?? this.isLabelVisible,
        colorOverride: clearColorOverride ? null : (colorOverride ?? this.colorOverride),
      );

  @override
  String toString() => 'Room($id, "$label", $bounds)';
}
