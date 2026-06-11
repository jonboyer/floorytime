import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:floorytime/canvas/sun_hours_painter.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

Room _room(String id) =>
    Room(id: id, label: id, bounds: Rect2D(x: 0, y: 0, width: 3000, height: 4000));

final _rooms = [_room('r1'), _room('r2')];
final _hours = {'r1': 3.5, 'r2': 1.0};

SunHoursPainter _make({
  List<Room>? rooms,
  Map<String, double>? sunHours,
  double zoom = 1.0,
  Offset panOffset = Offset.zero,
  bool isDark = false,
}) =>
    SunHoursPainter(
      rooms: rooms ?? _rooms,
      sunHours: sunHours ?? _hours,
      zoom: zoom,
      panOffset: panOffset,
      isDark: isDark,
    );

/// True when [next] decides it needs to repaint given [prev] was the last frame.
bool _repaints(SunHoursPainter prev, SunHoursPainter next) =>
    next.shouldRepaint(prev);

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('SunHoursPainter.shouldRepaint – baseline', () {
    test('no repaint when all fields are unchanged', () {
      expect(_repaints(_make(), _make()), isFalse);
    });

    test('no repaint when sunHours is the exact same instance', () {
      expect(_repaints(_make(sunHours: _hours), _make(sunHours: _hours)), isFalse);
    });

    test('no repaint when rooms is the exact same instance', () {
      expect(_repaints(_make(rooms: _rooms), _make(rooms: _rooms)), isFalse);
    });
  });

  group('SunHoursPainter.shouldRepaint – cheap scalar fields trigger repaint', () {
    test('repaints when zoom changes', () {
      expect(_repaints(_make(zoom: 1.0), _make(zoom: 2.0)), isTrue);
    });

    test('repaints when panOffset changes', () {
      expect(
        _repaints(_make(panOffset: Offset.zero), _make(panOffset: const Offset(100, 0))),
        isTrue,
      );
    });

    test('repaints when isDark changes', () {
      expect(_repaints(_make(isDark: false), _make(isDark: true)), isTrue);
    });
  });

  group('SunHoursPainter.shouldRepaint – sunHours content equality (P1 fix)', () {
    // Core P1 regression test: before the fix, !identical() fired first and
    // returned true for any new Map instance, even with identical content.
    // After the fix, mapEquals detects identical content and suppresses the repaint.
    test('no repaint when sunHours is a different instance with same content', () {
      final a = {'r1': 3.5, 'r2': 1.0};
      final b = {'r1': 3.5, 'r2': 1.0}; // equal content, distinct object
      expect(identical(a, b), isFalse); // confirm they really are distinct
      expect(_repaints(_make(sunHours: a), _make(sunHours: b)), isFalse);
    });

    test('no repaint when both sunHours maps are empty', () {
      expect(_repaints(_make(sunHours: {}), _make(sunHours: {})), isFalse);
    });

    test('repaints when a room\'s hours change', () {
      expect(
        _repaints(_make(sunHours: {'r1': 3.5}), _make(sunHours: {'r1': 4.0})),
        isTrue,
      );
    });

    test('repaints when sunHours gains an entry', () {
      expect(
        _repaints(
          _make(sunHours: {'r1': 3.5}),
          _make(sunHours: {'r1': 3.5, 'r2': 1.0}),
        ),
        isTrue,
      );
    });

    test('repaints when sunHours loses an entry', () {
      expect(
        _repaints(
          _make(sunHours: {'r1': 3.5, 'r2': 1.0}),
          _make(sunHours: {'r1': 3.5}),
        ),
        isTrue,
      );
    });

    test('repaints when sunHours goes from non-empty to empty', () {
      expect(_repaints(_make(sunHours: {'r1': 3.5}), _make(sunHours: {})), isTrue);
    });

    test('repaints when sunHours goes from empty to non-empty', () {
      expect(_repaints(_make(sunHours: {}), _make(sunHours: {'r1': 3.5})), isTrue);
    });
  });

  group('SunHoursPainter.shouldRepaint – cheap checks evaluated before map comparison', () {
    // If a cheap field (zoom) differs, repaint must be triggered regardless of
    // sunHours content.  This also validates the ordering: cheap checks run
    // first and short-circuit the (more expensive) mapEquals call.
    test('repaints on zoom change even when sunHours instances are identical', () {
      expect(
        _repaints(_make(zoom: 1.0, sunHours: _hours), _make(zoom: 2.0, sunHours: _hours)),
        isTrue,
      );
    });

    test('repaints on panOffset change even when sunHours instances are identical', () {
      expect(
        _repaints(
          _make(panOffset: Offset.zero, sunHours: _hours),
          _make(panOffset: const Offset(50, 50), sunHours: _hours),
        ),
        isTrue,
      );
    });
  });

  group('SunHoursPainter.shouldRepaint – rooms list', () {
    test('repaints when rooms is a different instance', () {
      final a = [_room('r1')];
      final b = [_room('r1')]; // different instance
      expect(_repaints(_make(rooms: a), _make(rooms: b)), isTrue);
    });

    test('repaints when rooms gains a room', () {
      final a = [_room('r1')];
      final b = [_room('r1'), _room('r2')];
      expect(_repaints(_make(rooms: a), _make(rooms: b)), isTrue);
    });
  });
}
