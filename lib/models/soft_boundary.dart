import 'package:uuid/uuid.dart';
import 'geometry.dart';
import 'enums.dart';
import 'identifiable.dart';

/// A logical boundary drawn inside a merged room shape.
/// Visually separates areas (e.g. kitchen vs dining) without a physical wall.
class SoftBoundary implements Identifiable {
  @override
  final String id;

  /// Display name shown in the properties panel.
  final String label;

  /// Polyline defining the boundary. Minimum 2 points.
  final List<Point2D> points;

  /// Per-boundary style override. Null = use global config.
  final SoftBoundaryStyle? styleOverride;

  /// Per-boundary colour override (hex string). Null = use global config.
  final String? colorOverride;

  /// Fill style for the interior polygon. Null = no fill.
  final ZoneFillStyle? fillStyleOverride;

  SoftBoundary({
    String? id,
    this.label = 'Zone',
    required this.points,
    this.styleOverride,
    this.colorOverride,
    this.fillStyleOverride,
  })  : id = id ?? const Uuid().v4(),
        assert(points.length >= 2,
            'SoftBoundary requires at least 2 points, got ${points.length}');

  factory SoftBoundary.fromJson(Map<String, dynamic> json) => SoftBoundary(
        id: json['id'] as String,
        label: (json['label'] as String?) ?? 'Zone',
        points: (json['points'] as List<dynamic>)
            .map((e) => Point2D.fromJson(e as Map<String, dynamic>))
            .toList(),
        styleOverride: json['styleOverride'] != null
            ? SoftBoundaryStyle.values.byName(json['styleOverride'] as String)
            : null,
        colorOverride: json['colorOverride'] as String?,
        fillStyleOverride: json['fillStyleOverride'] != null
            ? ZoneFillStyle.values.byName(json['fillStyleOverride'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'points': points.map((p) => p.toJson()).toList(),
        if (styleOverride != null) 'styleOverride': styleOverride!.name,
        if (colorOverride != null) 'colorOverride': colorOverride,
        if (fillStyleOverride != null) 'fillStyleOverride': fillStyleOverride!.name,
      };

  SoftBoundary copyWith({
    String? label,
    List<Point2D>? points,
    SoftBoundaryStyle? styleOverride,
    String? colorOverride,
    ZoneFillStyle? fillStyleOverride,
    bool clearStyleOverride = false,
    bool clearColorOverride = false,
    bool clearFillStyleOverride = false,
  }) =>
      SoftBoundary(
        id: id,
        label: label ?? this.label,
        points: points ?? this.points,
        styleOverride:
            clearStyleOverride ? null : (styleOverride ?? this.styleOverride),
        colorOverride:
            clearColorOverride ? null : (colorOverride ?? this.colorOverride),
        fillStyleOverride: clearFillStyleOverride
            ? null
            : (fillStyleOverride ?? this.fillStyleOverride),
      );

  @override
  String toString() => 'SoftBoundary($id, ${points.length} points)';
}
