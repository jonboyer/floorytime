import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/utils/geometry_utils.dart';

void main() {
  group('GeometryUtils.pointToSegmentDistance', () {
    test('point projects onto middle of horizontal segment', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(10.0, 0.0));
      const p = Point2D(5.0, 3.0);
      expect(
        GeometryUtils.pointToSegmentDistance(p, seg),
        closeTo(3.0, 1e-10),
      );
    });

    test('point is before start – clamped to start', () {
      const seg = Segment(Point2D(5.0, 0.0), Point2D(10.0, 0.0));
      const p = Point2D(0.0, 0.0);
      expect(
        GeometryUtils.pointToSegmentDistance(p, seg),
        closeTo(5.0, 1e-10),
      );
    });

    test('point is beyond end – clamped to end', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(10.0, 0.0));
      const p = Point2D(15.0, 0.0);
      expect(
        GeometryUtils.pointToSegmentDistance(p, seg),
        closeTo(5.0, 1e-10),
      );
    });

    test('degenerate (zero-length) segment returns distance to start', () {
      const seg = Segment(Point2D(3.0, 4.0), Point2D(3.0, 4.0));
      const p = Point2D(0.0, 0.0);
      expect(
        GeometryUtils.pointToSegmentDistance(p, seg),
        closeTo(5.0, 1e-10),
      );
    });

    test('point on segment has zero distance', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(10.0, 0.0));
      const p = Point2D(7.0, 0.0);
      expect(GeometryUtils.pointToSegmentDistance(p, seg), closeTo(0.0, 1e-10));
    });
  });

  group('GeometryUtils.projectOntoSegment', () {
    const seg = Segment(Point2D(0.0, 0.0), Point2D(10.0, 0.0));

    test('start point gives t=0', () {
      expect(GeometryUtils.projectOntoSegment(const Point2D(0.0, 0.0), seg), closeTo(0.0, 1e-10));
    });

    test('end point gives t=1', () {
      expect(GeometryUtils.projectOntoSegment(const Point2D(10.0, 0.0), seg), closeTo(1.0, 1e-10));
    });

    test('midpoint gives t=0.5', () {
      expect(GeometryUtils.projectOntoSegment(const Point2D(5.0, 3.0), seg), closeTo(0.5, 1e-10));
    });

    test('unclamped: beyond end gives t>1', () {
      expect(GeometryUtils.projectOntoSegment(const Point2D(15.0, 0.0), seg), closeTo(1.5, 1e-10));
    });

    test('degenerate segment returns 0', () {
      const degen = Segment(Point2D(5.0, 5.0), Point2D(5.0, 5.0));
      expect(GeometryUtils.projectOntoSegment(const Point2D(10.0, 10.0), degen), 0.0);
    });
  });

  group('GeometryUtils.wallBasis', () {
    test('horizontal rightward segment', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(10.0, 0.0));
      final basis = GeometryUtils.wallBasis(seg)!;
      expect(basis.length, closeTo(10.0, 1e-10));
      expect(basis.wdx, closeTo(1.0, 1e-10));
      expect(basis.wdy, closeTo(0.0, 1e-10));
      // Perpendicular: CCW 90° of (1,0) = (0,1)... wait, pdx = -wdy, pdy = wdx
      // so pdx = 0, pdy = 1
      expect(basis.pdx, closeTo(0.0, 1e-10));
      expect(basis.pdy, closeTo(1.0, 1e-10));
    });

    test('vertical downward segment', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(0.0, 10.0));
      final basis = GeometryUtils.wallBasis(seg)!;
      expect(basis.length, closeTo(10.0, 1e-10));
      expect(basis.wdx, closeTo(0.0, 1e-10));
      expect(basis.wdy, closeTo(1.0, 1e-10));
      // pdx = -wdy = -1, pdy = wdx = 0
      expect(basis.pdx, closeTo(-1.0, 1e-10));
      expect(basis.pdy, closeTo(0.0, 1e-10));
    });

    test('degenerate segment returns null', () {
      const seg = Segment(Point2D(5.0, 5.0), Point2D(5.0, 5.0));
      expect(GeometryUtils.wallBasis(seg), isNull);
    });

    test('unit vectors are normalized', () {
      const seg = Segment(Point2D(0.0, 0.0), Point2D(3.0, 4.0));
      final basis = GeometryUtils.wallBasis(seg)!;
      final wLen = basis.wdx * basis.wdx + basis.wdy * basis.wdy;
      final pLen = basis.pdx * basis.pdx + basis.pdy * basis.pdy;
      expect(wLen, closeTo(1.0, 1e-10));
      expect(pLen, closeTo(1.0, 1e-10));
    });

    test('pointAt – start (t=0) returns segment start', () {
      const seg = Segment(Point2D(5.0, 5.0), Point2D(15.0, 5.0));
      final basis = GeometryUtils.wallBasis(seg)!;
      final pt = basis.pointAt(seg, 0.0);
      expect(pt.x, closeTo(5.0, 1e-10));
      expect(pt.y, closeTo(5.0, 1e-10));
    });

    test('pointAt – end (t=1) returns segment end', () {
      const seg = Segment(Point2D(5.0, 5.0), Point2D(15.0, 5.0));
      final basis = GeometryUtils.wallBasis(seg)!;
      final pt = basis.pointAt(seg, 1.0);
      expect(pt.x, closeTo(15.0, 1e-10));
      expect(pt.y, closeTo(5.0, 1e-10));
    });
  });

  group('GeometryUtils.clampOpeningPosition', () {
    const wallSeg = Segment(Point2D(0.0, 0.0), Point2D(1000.0, 0.0)); // 1000 mm wall

    test('centred point returns 0.5', () {
      const p = Point2D(500.0, 0.0);
      expect(
        GeometryUtils.clampOpeningPosition(p, wallSeg, 200.0),
        closeTo(0.5, 1e-10),
      );
    });

    test('near-start point is clamped away from edge', () {
      const p = Point2D(10.0, 0.0); // projected t ≈ 0.01
      final t = GeometryUtils.clampOpeningPosition(p, wallSeg, 200.0);
      // half width = 100mm; clamp min = 100/1000 = 0.1
      expect(t, closeTo(0.1, 1e-10));
    });

    test('near-end point is clamped away from edge', () {
      const p = Point2D(990.0, 0.0); // projected t ≈ 0.99
      final t = GeometryUtils.clampOpeningPosition(p, wallSeg, 200.0);
      // clamp max = 1 - 100/1000 = 0.9
      expect(t, closeTo(0.9, 1e-10));
    });

    test('opening wider than wall returns 0.5', () {
      expect(
        GeometryUtils.clampOpeningPosition(
            const Point2D(500.0, 0.0), wallSeg, 1500.0),
        0.5,
      );
    });

    test('degenerate wall returns 0.5', () {
      const degen = Segment(Point2D(5.0, 5.0), Point2D(5.0, 5.0));
      expect(
        GeometryUtils.clampOpeningPosition(
            const Point2D(5.0, 5.0), degen, 100.0),
        0.5,
      );
    });
  });

  group('GeometryUtils.overlap1D', () {
    test('overlapping intervals', () {
      expect(GeometryUtils.overlap1D(0.0, 10.0, 5.0, 15.0), closeTo(5.0, 1e-10));
    });

    test('touching intervals have 0 overlap', () {
      expect(GeometryUtils.overlap1D(0.0, 5.0, 5.0, 10.0), 0.0);
    });

    test('fully contained interval', () {
      expect(GeometryUtils.overlap1D(0.0, 10.0, 2.0, 8.0), closeTo(6.0, 1e-10));
    });

    test('disjoint intervals return 0', () {
      expect(GeometryUtils.overlap1D(0.0, 5.0, 6.0, 10.0), 0.0);
    });
  });

  group('GeometryUtils.rectFromPoints', () {
    test('normal order (a is top-left)', () {
      const a = Point2D(0.0, 0.0);
      const b = Point2D(10.0, 20.0);
      final r = GeometryUtils.rectFromPoints(a, b);
      expect(r.x, 0.0);
      expect(r.y, 0.0);
      expect(r.width, 10.0);
      expect(r.height, 20.0);
    });

    test('reversed order (b is top-left)', () {
      const a = Point2D(10.0, 20.0);
      const b = Point2D(0.0, 0.0);
      final r = GeometryUtils.rectFromPoints(a, b);
      expect(r.x, 0.0);
      expect(r.y, 0.0);
      expect(r.width, 10.0);
      expect(r.height, 20.0);
    });

    test('arbitrary corners produce correct rect', () {
      const a = Point2D(30.0, 10.0);
      const b = Point2D(10.0, 40.0);
      final r = GeometryUtils.rectFromPoints(a, b);
      expect(r.x, 10.0);
      expect(r.y, 10.0);
      expect(r.width, 20.0);
      expect(r.height, 30.0);
    });
  });
}
