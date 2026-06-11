import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/models/geometry.dart';

void main() {
  group('Point2D', () {
    test('constructor stores x and y', () {
      const p = Point2D(3.0, 4.0);
      expect(p.x, 3.0);
      expect(p.y, 4.0);
    });

    test('addition', () {
      const a = Point2D(1.0, 2.0);
      const b = Point2D(3.0, 4.0);
      final result = a + b;
      expect(result.x, 4.0);
      expect(result.y, 6.0);
    });

    test('subtraction', () {
      const a = Point2D(5.0, 7.0);
      const b = Point2D(2.0, 3.0);
      final result = a - b;
      expect(result.x, 3.0);
      expect(result.y, 4.0);
    });

    test('scaling', () {
      const p = Point2D(3.0, 4.0);
      final result = p * 2.0;
      expect(result.x, 6.0);
      expect(result.y, 8.0);
    });

    test('distanceTo – 3-4-5 triangle', () {
      const a = Point2D(0.0, 0.0);
      const b = Point2D(3.0, 4.0);
      expect(a.distanceTo(b), closeTo(5.0, 1e-10));
    });

    test('distanceTo self is zero', () {
      const p = Point2D(7.0, 3.0);
      expect(p.distanceTo(p), 0.0);
    });

    test('closeTo within epsilon returns true', () {
      const a = Point2D(0.0, 0.0);
      const b = Point2D(0.005, 0.005);
      expect(a.closeTo(b), isTrue);
    });

    test('closeTo beyond epsilon returns false', () {
      const a = Point2D(0.0, 0.0);
      const b = Point2D(0.02, 0.0);
      expect(a.closeTo(b), isFalse);
    });

    test('closeTo with custom epsilon', () {
      const a = Point2D(0.0, 0.0);
      const b = Point2D(0.5, 0.5);
      expect(a.closeTo(b, 1.0), isTrue);
      expect(a.closeTo(b, 0.3), isFalse);
    });

    test('equality is exact', () {
      expect(const Point2D(1.0, 2.0), equals(const Point2D(1.0, 2.0)));
      expect(const Point2D(1.0, 2.0), isNot(equals(const Point2D(1.0, 2.1))));
    });

    test('hashCode matches equality', () {
      const a = Point2D(1.0, 2.0);
      const b = Point2D(1.0, 2.0);
      expect(a.hashCode, b.hashCode);
    });

    test('fromJson / toJson round-trip', () {
      const p = Point2D(12.5, -3.0);
      final json = p.toJson();
      final restored = Point2D.fromJson(json);
      expect(restored, equals(p));
    });
  });

  group('Rect2D', () {
    const r = Rect2D(x: 10.0, y: 20.0, width: 100.0, height: 50.0);

    test('computed edges', () {
      expect(r.right, 110.0);
      expect(r.bottom, 70.0);
    });

    test('corner points', () {
      expect(r.topLeft, equals(const Point2D(10.0, 20.0)));
      expect(r.topRight, equals(const Point2D(110.0, 20.0)));
      expect(r.bottomLeft, equals(const Point2D(10.0, 70.0)));
      expect(r.bottomRight, equals(const Point2D(110.0, 70.0)));
    });

    test('center', () {
      expect(r.center, equals(const Point2D(60.0, 45.0)));
    });

    test('area', () {
      expect(r.area, 5000.0);
    });

    test('contains – interior point', () {
      expect(r.contains(const Point2D(50.0, 40.0)), isTrue);
    });

    test('contains – corner point', () {
      expect(r.contains(const Point2D(10.0, 20.0)), isTrue);
      expect(r.contains(const Point2D(110.0, 70.0)), isTrue);
    });

    test('contains – exterior point', () {
      expect(r.contains(const Point2D(5.0, 40.0)), isFalse);
      expect(r.contains(const Point2D(50.0, 80.0)), isFalse);
    });

    test('overlaps – overlapping rects', () {
      const other = Rect2D(x: 50.0, y: 40.0, width: 100.0, height: 50.0);
      expect(r.overlaps(other), isTrue);
    });

    test('overlaps – touching edge (not overlapping)', () {
      // Right edge of r == left edge of other
      const other = Rect2D(x: 110.0, y: 20.0, width: 50.0, height: 50.0);
      expect(r.overlaps(other), isFalse);
    });

    test('overlaps – disjoint rects', () {
      const other = Rect2D(x: 200.0, y: 200.0, width: 50.0, height: 50.0);
      expect(r.overlaps(other), isFalse);
    });

    test('copyWith replaces fields', () {
      final copy = r.copyWith(width: 200.0, y: 0.0);
      expect(copy.x, 10.0);
      expect(copy.y, 0.0);
      expect(copy.width, 200.0);
      expect(copy.height, 50.0);
    });

    test('equality and hashCode', () {
      const same = Rect2D(x: 10.0, y: 20.0, width: 100.0, height: 50.0);
      expect(r, equals(same));
      expect(r.hashCode, same.hashCode);
    });

    test('fromJson / toJson round-trip', () {
      final json = r.toJson();
      final restored = Rect2D.fromJson(json);
      expect(restored, equals(r));
    });
  });

  group('Segment', () {
    const seg = Segment(Point2D(0.0, 0.0), Point2D(3.0, 4.0));

    test('length', () {
      expect(seg.length, closeTo(5.0, 1e-10));
    });

    test('midpoint', () {
      expect(seg.midpoint, equals(const Point2D(1.5, 2.0)));
    });

    test('isHorizontal true', () {
      const h = Segment(Point2D(0.0, 5.0), Point2D(10.0, 5.0));
      expect(h.isHorizontal, isTrue);
    });

    test('isHorizontal false', () {
      expect(seg.isHorizontal, isFalse);
    });

    test('isVertical true', () {
      const v = Segment(Point2D(5.0, 0.0), Point2D(5.0, 10.0));
      expect(v.isVertical, isTrue);
    });

    test('isVertical false', () {
      expect(seg.isVertical, isFalse);
    });

    test('zero-length segment has length 0', () {
      const z = Segment(Point2D(2.0, 3.0), Point2D(2.0, 3.0));
      expect(z.length, 0.0);
    });
  });
}
