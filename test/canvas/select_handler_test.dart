import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/canvas/tool_context.dart';
import 'package:floorytime/canvas/tool_handlers/select_handler.dart';
import 'package:floorytime/canvas/tool_handler.dart';
import 'package:floorytime/commands/command.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/soft_boundary.dart';
import 'package:floorytime/models/wall.dart';
import 'package:floorytime/state/canvas_state_provider.dart';

// ── Fake ToolCanvas ────────────────────────────────────────────────────────────

class _FakeCanvas implements ToolCanvas {
  final CanvasState _state;
  bool contextAccessed = false;

  _FakeCanvas({CanvasState? state}) : _state = state ?? const CanvasState();

  @override
  BuildContext get context {
    contextAccessed = true;
    // Return a real context via a throw so tests can detect the access without
    // needing a widget tree. Tests that must not open a dialog assert
    // contextAccessed == false.
    throw Exception('context accessed unexpectedly (rename dialog triggered)');
  }

  @override
  bool get mounted => true;

  @override
  CanvasState get canvasState => _state;

  @override
  void refresh(void Function() fn) => fn();

  @override
  Point2D toMm(Offset screenPos) => Point2D(screenPos.dx, screenPos.dy);

  @override
  void execute(Command command) {}

  @override
  void select(Selection? selection) {}

  @override
  void hover(Selection? hover) {}
}

// ── Helpers ────────────────────────────────────────────────────────────────────

Room _room(String id, {double x = 0, double y = 0, double w = 1000, double h = 1000}) =>
    Room(id: id, label: 'Room-$id', bounds: Rect2D(x: x, y: y, width: w, height: h));

/// Fake pointer-down event with left button at the given position.
PointerDownEvent _downAt(Offset pos) => PointerDownEvent(
      position: pos,
      buttons: kPrimaryMouseButton,
    );

const _cfg = AppConfig();
const List<Wall> _noWalls = [];
const List<SoftBoundary> _noBoundaries = [];

ToolContext _ctx(List<Room> rooms) => ToolContext(
      rooms: rooms,
      walls: _noWalls,
      boundaries: _noBoundaries,
      config: _cfg,
    );

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  // HardwareKeyboard.instance is accessed inside SelectHandler.onPointerDown
  // (shift-click detection), so the Flutter binding must be initialised first.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SelectHandler – double-click rename reset on deactivate', () {
    test('deactivate clears tap state so next click does NOT trigger rename',
        () {
      final handler = SelectHandler();
      final canvas = _FakeCanvas();
      final room = _room('r1');

      handler.activate(canvas);

      // First click — registers tap.
      handler.onPointerDown(
        _downAt(const Offset(500, 500)),
        canvas,
        _ctx([room]),
      );

      // Switch tools and back — must clear the pending tap.
      handler.deactivate(canvas);
      handler.activate(canvas);

      // Click the same room again within 350 ms. Without the fix this would
      // fire the rename dialog; with the fix it should be treated as a first
      // click and context should never be accessed.
      expect(
        () => handler.onPointerDown(
          _downAt(const Offset(500, 500)),
          canvas,
          _ctx([room]),
        ),
        returnsNormally,
      );
      expect(canvas.contextAccessed, isFalse);
    });

    test('deactivate also clears tap state set before deactivate', () {
      final handler = SelectHandler();
      final canvas = _FakeCanvas();
      final room = _room('r1');

      handler.activate(canvas);

      // Two clicks before any deactivate — second click triggers rename.
      handler.onPointerDown(
        _downAt(const Offset(500, 500)),
        canvas,
        _ctx([room]),
      );

      handler.deactivate(canvas);

      // After deactivate, clicking once more should not trigger rename even
      // though it's "within 350 ms" of the original first click.
      handler.activate(canvas);
      expect(
        () => handler.onPointerDown(
          _downAt(const Offset(500, 500)),
          canvas,
          _ctx([room]),
        ),
        returnsNormally,
      );
      expect(canvas.contextAccessed, isFalse);
    });

    test('clicking a different room resets tap state', () {
      final handler = SelectHandler();
      final canvas = _FakeCanvas();
      final r1 = _room('r1', x: 0, y: 0, w: 1000, h: 1000);
      final r2 = _room('r2', x: 2000, y: 0, w: 1000, h: 1000);

      handler.activate(canvas);

      // Click r1 then r2 — no rename should fire on r2.
      handler.onPointerDown(
        _downAt(const Offset(500, 500)),
        canvas,
        _ctx([r1, r2]),
      );

      expect(
        () => handler.onPointerDown(
          _downAt(const Offset(2500, 500)),
          canvas,
          _ctx([r1, r2]),
        ),
        returnsNormally,
      );
      expect(canvas.contextAccessed, isFalse);
    });
  });
}
