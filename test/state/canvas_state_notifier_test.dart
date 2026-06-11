import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/state/canvas_state_provider.dart';
import 'package:floorytime/utils/constants.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';

CanvasStateNotifier _notifier() => CanvasStateNotifier();

void main() {
  group('CanvasStateNotifier – zoom clamping (T8)', () {
    test('initial zoom equals defaultZoom', () {
      final n = _notifier();
      expect(n.state.zoom, AppConstants.defaultZoom);
    });

    test('default zoom is within [minZoom, maxZoom]', () {
      expect(AppConstants.defaultZoom,
          inInclusiveRange(AppConstants.minZoom, AppConstants.maxZoom));
    });

    group('zoom()', () {
      test('zooming in beyond maxZoom is clamped to maxZoom', () {
        final n = _notifier();
        // Apply a huge zoom-in factor to exceed the ceiling.
        n.zoom(10000.0, Offset.zero);
        expect(n.state.zoom, AppConstants.maxZoom);
      });

      test('zooming out beyond minZoom is clamped to minZoom', () {
        final n = _notifier();
        n.zoom(0.00001, Offset.zero);
        expect(n.state.zoom, AppConstants.minZoom);
      });

      test('zooming within bounds preserves the computed value', () {
        final n = _notifier();
        // Start at defaultZoom (0.5); factor 2.0 → 1.0, well within bounds.
        n.zoom(2.0, Offset.zero);
        expect(n.state.zoom, closeTo(AppConstants.defaultZoom * 2.0, 1e-9));
      });

      test('zoom at maxZoom stays at maxZoom when zooming in further', () {
        final n = _notifier();
        n.zoom(10000.0, Offset.zero); // hit ceiling
        n.zoom(2.0, Offset.zero);     // try to go higher
        expect(n.state.zoom, AppConstants.maxZoom);
      });

      test('zoom at minZoom stays at minZoom when zooming out further', () {
        final n = _notifier();
        n.zoom(0.00001, Offset.zero); // hit floor
        n.zoom(0.5, Offset.zero);     // try to go lower
        expect(n.state.zoom, AppConstants.minZoom);
      });
    });

    group('setPanAndZoom()', () {
      test('zoom above maxZoom is clamped', () {
        final n = _notifier();
        n.setPanAndZoom(AppConstants.maxZoom * 10, Offset.zero);
        expect(n.state.zoom, AppConstants.maxZoom);
      });

      test('zoom below minZoom is clamped', () {
        final n = _notifier();
        n.setPanAndZoom(AppConstants.minZoom / 10, Offset.zero);
        expect(n.state.zoom, AppConstants.minZoom);
      });

      test('zoom exactly at maxZoom is accepted unchanged', () {
        final n = _notifier();
        n.setPanAndZoom(AppConstants.maxZoom, Offset.zero);
        expect(n.state.zoom, AppConstants.maxZoom);
      });

      test('zoom exactly at minZoom is accepted unchanged', () {
        final n = _notifier();
        n.setPanAndZoom(AppConstants.minZoom, Offset.zero);
        expect(n.state.zoom, AppConstants.minZoom);
      });

      test('pan offset is preserved when zoom is clamped', () {
        final n = _notifier();
        const pan = Offset(123, 456);
        n.setPanAndZoom(AppConstants.maxZoom * 10, pan);
        expect(n.state.panOffset, pan);
      });
    });

    group('fitToScreen()', () {
      const canvas = Size(800, 600);

      test('tiny room on huge canvas: zoom is capped at maxZoom', () {
        final n = _notifier();
        // Smallest valid room; the canvas is 800×600 px so zoomX = (800-160)/300
        // ≈ 2.13, which exceeds maxZoom (5.0) only for a sufficiently tiny room
        // relative to canvas. Use a 1-px canvas instead to force the cap.
        final room = Room(
          label: 'Tiny',
          bounds: const Rect2D(x: 0, y: 0, width: AppConstants.minRoomSizeMm, height: AppConstants.minRoomSizeMm),
        );
        // Use a very large canvas so the unclamped zoom would be huge.
        const bigCanvas = Size(800000, 600000);
        n.fitToScreen([room], bigCanvas);
        expect(n.state.zoom, AppConstants.maxZoom);
      });

      test('empty room list resets zoom to defaultZoom', () {
        final n = _notifier();
        n.zoom(3.0, Offset.zero); // move away from default
        n.fitToScreen([], canvas);
        expect(n.state.zoom, AppConstants.defaultZoom);
      });

      test('empty room list resets pan to zero', () {
        final n = _notifier();
        n.pan(const Offset(500, 300));
        n.fitToScreen([], canvas);
        expect(n.state.panOffset, Offset.zero);
      });

      test('large room on small canvas: zoom is clamped at minZoom', () {
        final n = _notifier();
        // Largest valid room (100 m × 100 m). On an 800×600 canvas the
        // unclamped zoom would be (800-160)/100000 ≈ 0.0064, below minZoom.
        final room = Room(
          label: 'Huge',
          bounds: const Rect2D(x: 0, y: 0, width: AppConstants.maxRoomSizeMm, height: AppConstants.maxRoomSizeMm),
        );
        n.fitToScreen([room], canvas);
        expect(n.state.zoom, AppConstants.minZoom);
      });

      test('resulting zoom is always within [minZoom, maxZoom]', () {
        final n = _notifier();
        final room = Room(
          label: 'Room',
          bounds: const Rect2D(x: 0, y: 0, width: 4000, height: 3000),
        );
        n.fitToScreen([room], canvas);
        expect(n.state.zoom,
            inInclusiveRange(AppConstants.minZoom, AppConstants.maxZoom));
      });
    });
  });
}
