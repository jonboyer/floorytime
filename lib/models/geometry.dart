import 'dart:math';
import '../utils/constants.dart';

/// An immutable 2D point. All values are in millimetres.
class Point2D {
  final double x;
  final double y;

  const Point2D(this.x, this.y);

  factory Point2D.fromJson(Map<String, dynamic> json) =>
      Point2D((json['x'] as num).toDouble(), (json['y'] as num).toDouble());

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  Point2D operator +(Point2D other) => Point2D(x + other.x, y + other.y);
  Point2D operator -(Point2D other) => Point2D(x - other.x, y - other.y);
  Point2D operator *(double scale) => Point2D(x * scale, y * scale);

  double distanceTo(Point2D other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return sqrt(dx * dx + dy * dy);
  }

  /// Geometric proximity check with an [epsilon] tolerance.
  /// Use this for geometric comparisons; `==` uses exact equality for
  /// data-integrity purposes (consistent with [hashCode]).
  bool closeTo(Point2D other,
          [double epsilon = AppConstants.degenerateEpsilonMm]) =>
      (x - other.x).abs() <= epsilon && (y - other.y).abs() <= epsilon;

  @override
  bool operator ==(Object other) =>
      other is Point2D && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Point2D($x, $y)';
}

/// An immutable axis-aligned rectangle. All values are in millimetres.
class Rect2D {
  final double x;
  final double y;
  final double width;
  final double height;

  const Rect2D({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  double get right => x + width;
  double get bottom => y + height;
  Point2D get topLeft => Point2D(x, y);
  Point2D get topRight => Point2D(right, y);
  Point2D get bottomLeft => Point2D(x, bottom);
  Point2D get bottomRight => Point2D(right, bottom);
  Point2D get center => Point2D(x + width / 2, y + height / 2);
  double get area => width * height;

  /// Returns true when [point] is inside or on the boundary of this rect.
  /// Boundaries are inclusive so a point on a shared edge is "in" both rects —
  /// intentional: it lets walls sit exactly on room edges without gaps.
  bool contains(Point2D point) =>
      point.x >= x && point.x <= right && point.y >= y && point.y <= bottom;

  bool overlaps(Rect2D other) =>
      x < other.right &&
      right > other.x &&
      y < other.bottom &&
      bottom > other.y;

  factory Rect2D.fromJson(Map<String, dynamic> json) => Rect2D(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'width': width,
        'height': height,
      };

  Rect2D copyWith({double? x, double? y, double? width, double? height}) =>
      Rect2D(
        x: x ?? this.x,
        y: y ?? this.y,
        width: width ?? this.width,
        height: height ?? this.height,
      );

  @override
  bool operator ==(Object other) =>
      other is Rect2D &&
      x == other.x &&
      y == other.y &&
      width == other.width &&
      height == other.height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() => 'Rect2D($x, $y, ${width}w x ${height}h)';
}

/// A line segment between two points. Runtime-only — not serialised.
class Segment {
  final Point2D start;
  final Point2D end;

  const Segment(this.start, this.end);

  double get length => start.distanceTo(end);

  Point2D get midpoint =>
      Point2D((start.x + end.x) / 2, (start.y + end.y) / 2);

  bool get isHorizontal =>
      (start.y - end.y).abs() <= AppConstants.degenerateEpsilonMm;
  bool get isVertical =>
      (start.x - end.x).abs() <= AppConstants.degenerateEpsilonMm;

  @override
  String toString() => 'Segment($start → $end)';
}
