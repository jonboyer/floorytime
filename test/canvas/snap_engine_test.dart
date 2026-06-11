import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/canvas/snap_engine.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';

const AppConfig _cfg = AppConfig(
  gridSizeMm: 100,
  snapToleranceMm: 150,
  alignmentToleranceMm: 200,
);

Room _room(String id, {required double x, required double y, required double w, required double h}) =>
    Room(id: id, label: 'Room', bounds: Rect2D(x: x, y: y, width: w, height: h));

void main() {
  group('SnapEngine.snapPoint – grid snapping', () {
    const anchor = Point2D(0.0, 0.0);

    test('already-on-grid point is unchanged', () {
      const p = Point2D(500.0, 300.0);
      final result = SnapEngine.snapPoint(p, anchor, [], _cfg);
      expect(result.x, closeTo(500.0, 0.01));
      expect(result.y, closeTo(300.0, 0.01));
    });

    test('off-grid point snaps to nearest grid cell', () {
      const p = Point2D(140.0, 260.0); // nearest 100-grid: (100, 300)
      final result = SnapEngine.snapPoint(p, anchor, [], _cfg);
      expect(result.x, closeTo(100.0, 0.01));
      expect(result.y, closeTo(300.0, 0.01));
    });

    test('rounds up when exactly halfway', () {
      const p = Point2D(150.0, 0.0); // 150 / 100 = 1.5 → rounds to 2 → 200
      final result = SnapEngine.snapPoint(p, anchor, [], _cfg);
      expect(result.x, closeTo(200.0, 0.01));
    });
  });

  group('SnapEngine.snapPoint – edge-to-edge snapping', () {
    final existingRoom = _room('r1', x: 1000, y: 0, w: 1000, h: 1000);
    const anchor = Point2D(0.0, 0.0);

    test('snaps x to left edge of nearby room within tolerance', () {
      // x=910 is within 150mm of room's left edge at 1000
      // y range [0,910] overlaps room y range [0,1000] ✓
      const p = Point2D(910.0, 800.0);
      final result = SnapEngine.snapPoint(p, anchor, [existingRoom], _cfg);
      expect(result.x, closeTo(1000.0, 0.01));
    });

    test('snaps x to right edge of nearby room within tolerance', () {
      // right edge at x=2000; point at x=1920
      const p = Point2D(1920.0, 500.0);
      final result = SnapEngine.snapPoint(p, anchor, [existingRoom], _cfg);
      expect(result.x, closeTo(2000.0, 0.01));
    });

    test('does not snap x when beyond tolerance', () {
      // x=700 is 300mm from left edge (1000) – beyond 150mm tolerance
      const p = Point2D(700.0, 500.0);
      final result = SnapEngine.snapPoint(p, anchor, [existingRoom], _cfg);
      expect(result.x, isNot(closeTo(1000.0, 0.01)));
    });

    test('snaps y to top edge of nearby room within tolerance', () {
      // room top at y=0; point at y=100 (100 < 150 tolerance)
      // x range [0,1500] overlaps room x range [1000,2000] ✓
      const p = Point2D(1500.0, 100.0);
      final result = SnapEngine.snapPoint(p, anchor, [existingRoom], _cfg);
      expect(result.y, closeTo(0.0, 0.01));
    });

    test('snaps y to bottom edge of nearby room within tolerance', () {
      // room bottom at y=1000; point at y=1100
      const p = Point2D(1500.0, 1100.0);
      final result = SnapEngine.snapPoint(p, anchor, [existingRoom], _cfg);
      expect(result.y, closeTo(1000.0, 0.01));
    });
  });

  group('SnapEngine.snapMoveRect – grid snapping', () {
    test('moves top-left corner to nearest grid point', () {
      // proposed top-left at (140, 260) → grid snaps to (100, 300)
      const proposed = Rect2D(x: 140, y: 260, width: 1000, height: 800);
      final result = SnapEngine.snapMoveRect(proposed, [], _cfg);
      expect(result.x, closeTo(100.0, 0.01));
      expect(result.y, closeTo(300.0, 0.01));
    });

    test('preserves width and height', () {
      const proposed = Rect2D(x: 140, y: 260, width: 1234, height: 567);
      final result = SnapEngine.snapMoveRect(proposed, [], _cfg);
      expect(result.width, closeTo(1234.0, 0.01));
      expect(result.height, closeTo(567.0, 0.01));
    });
  });

  group('SnapEngine.snapMoveRect – edge-to-edge snapping', () {
    final other = _room('r1', x: 0, y: 0, w: 1000, h: 1000);

    test('snaps left edge to other room right edge', () {
      // Proposed left at x=1080 (within 150 of other.right=1000)
      // Vertical overlap: both span y∈[0,1000] ✓
      const proposed = Rect2D(x: 1080, y: 0, width: 1000, height: 1000);
      final result = SnapEngine.snapMoveRect(proposed, [other], _cfg);
      expect(result.x, closeTo(1000.0, 0.01));
    });

    test('snaps right edge to other room left edge', () {
      // proposed x=-950 → grid snaps to -1000 → right edge = -1000+1000 = 0
      // |0 - other.left(0)| = 0 < 150 → snaps: x = 0 - 1000 = -1000
      const proposed = Rect2D(x: -950, y: 0, width: 1000, height: 1000);
      final result = SnapEngine.snapMoveRect(proposed, [other], _cfg);
      expect(result.x, closeTo(-1000.0, 0.01));
    });

    test('snaps top edge to other room bottom edge', () {
      // Proposed rect: y=1080 (within 150 of other.bottom=1000)
      const proposed = Rect2D(x: 0, y: 1080, width: 1000, height: 1000);
      final result = SnapEngine.snapMoveRect(proposed, [other], _cfg);
      expect(result.y, closeTo(1000.0, 0.01));
    });

    test('snaps bottom edge to other room top edge', () {
      // proposed y=-950 → grid snaps to -1000 → bottom = -1000+1000 = 0
      // |0 - other.top(0)| = 0 < 150 → snaps: y = 0 - 1000 = -1000
      const proposed = Rect2D(x: 0, y: -950, width: 1000, height: 1000);
      final result = SnapEngine.snapMoveRect(proposed, [other], _cfg);
      expect(result.y, closeTo(-1000.0, 0.01));
    });

    test('does not snap when beyond tolerance', () {
      // Proposed left at x=1300 (300mm from other.right=1000 – beyond 150mm)
      const proposed = Rect2D(x: 1300, y: 0, width: 1000, height: 1000);
      final result = SnapEngine.snapMoveRect(proposed, [other], _cfg);
      expect(result.x, isNot(closeTo(1000.0, 0.01)));
    });
  });
}
