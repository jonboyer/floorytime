import 'dart:async';
import 'dart:math' show log, pow;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/command.dart';
import '../commands/delete_room_command.dart';
import '../commands/duplicate_room_command.dart';
import '../commands/move_room_command.dart';
import '../commands/rename_room_command.dart';
import '../storage/storage_actions.dart';
import '../config/config_provider.dart';
import '../models/enums.dart';
import '../utils/constants.dart';
import '../utils/list_extensions.dart';
import '../models/floor_window.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../models/wall.dart';
import '../state/canvas_state_provider.dart';
import '../state/derived_floor_provider.dart';
import '../state/floor_plan_provider.dart';
import '../state/reference_layer_provider.dart';
import '../state/sun_hours_provider.dart';
import '../state/sun_sim_provider.dart';
import '../utils/solar_calculator.dart';
import '../theme/floorplan_colors.dart';
import 'canvas_layer.dart';
import 'floor_plan_painter.dart';
import 'hit_tester.dart';
import 'overlay_painter.dart';
import 'tool_context.dart';
import 'tool_handler.dart';
import 'tool_registry.dart';

// ─── Widget ──────────────────────────────────────────────────────────────────

class FloorPlanCanvas extends ConsumerStatefulWidget {
  const FloorPlanCanvas({super.key});

  @override
  ConsumerState<FloorPlanCanvas> createState() => _FloorPlanCanvasState();
}

class _FloorPlanCanvasState extends ConsumerState<FloorPlanCanvas>
    with SingleTickerProviderStateMixin
    implements ToolCanvas {
  static const _gridLayer = GridCanvasLayer();
  static const _sunlightLayer = SunlightCanvasLayer();
  static const _sunHoursLayer = SunHoursCanvasLayer();
  static const _sunDirectionLayer = SunDirectionCanvasLayer();
  static const _rulerLayer = RulerCanvasLayer();

  final FocusNode _focusNode = FocusNode();

  // §8.3 — pulse animation played once when the selection changes.
  late final AnimationController _pulseController;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..addListener(() => setState(() {}));

    // Reset Space-pan state if the canvas loses focus while Space is held
    // (e.g. Alt+Tab, OS dialog, toolbar click).  Without this the flag stays
    // true and the first subsequent left-click would pan instead of using the
    // active tool.
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus && _isSpacePanning) {
      setState(() {
        _isSpacePanning = false;
        _isPanning = false;
        _panAnchorScreen = null;
        _panOffsetAtAnchor = null;
      });
    }
  }

  // ── Snap indicator ─────────────────────────────────────────────────────────

  Timer? _snapTimer;

  /// Called after any handler event that may produce snap lines.
  /// Sets [snapActiveProvider] true for 400 ms when element-edge snap fires.
  void _notifySnapState() {
    if (_activeHandler.snapLines.isNotEmpty) {
      _snapTimer?.cancel();
      ref.read(snapActiveProvider.notifier).state = true;
      _snapTimer = Timer(const Duration(milliseconds: 400), () {
        if (mounted) ref.read(snapActiveProvider.notifier).state = false;
      });
    }
  }

  /// Builds a [ToolContext] from the current provider state.
  ToolContext _toolContext() {
    final derived = ref.read(derivedFloorProvider);
    final config = ref.read(configProvider);
    return ToolContext(
      rooms: derived.floor.rooms,
      walls: derived.walls,
      boundaries: derived.floor.softBoundaries,
      config: config,
    );
  }

  /// Cancels any pending snap timer and immediately clears the snap indicator.
  void _cancelSnap() {
    _snapTimer?.cancel();
    _snapTimer = null;
    ref.read(snapActiveProvider.notifier).state = false;
  }

  @override
  void dispose() {
    _snapTimer?.cancel(); // _cancelSnap() reads ref which is invalid during dispose
    _pulseController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ── Tool handlers ──────────────────────────────────────────────────────────

  ToolRegistry get _registry => ref.read(toolRegistryProvider);

  ToolHandler get _activeHandler =>
      _registry.handlerFor(ref.read(canvasStateProvider).currentTool);

  // ── Pan state ──────────────────────────────────────────────────────────────

  bool _isPanning = false;
  bool _isSpacePanning = false; // true while Space is held down
  Offset? _panAnchorScreen;
  Offset? _panOffsetAtAnchor;

  // ── Pinch-to-zoom state ────────────────────────────────────────────────────

  /// All currently active pointers, keyed by pointer ID.
  final _touches = <int, Offset>{};

  bool _isPinching = false;

  /// Captured at the moment the second finger touches down.
  double _pinchStartDistance = 0.0;
  double _pinchStartZoom = 1.0;
  Offset _pinchStartMidpoint = Offset.zero;
  Offset _pinchStartPanOffset = Offset.zero;

  // ── Reference layer drag state ─────────────────────────────────────────────

  bool _isDraggingRef = false;
  Offset? _refDragAnchorScreen;     // screen position where drag started
  double _refOffsetXAtDragStart = 0;
  double _refOffsetYAtDragStart = 0;

  // ── ToolCanvas implementation ──────────────────────────────────────────────

  @override
  CanvasState get canvasState => ref.read(canvasStateProvider);

  @override
  void refresh(void Function() fn) => setState(fn);

  @override
  Point2D toMm(Offset screenPos) {
    final cs = ref.read(canvasStateProvider);
    return Point2D(
      (screenPos.dx - cs.panOffset.dx) / cs.zoom,
      (screenPos.dy - cs.panOffset.dy) / cs.zoom,
    );
  }

  @override
  void execute(Command command) =>
      ref.read(floorPlanProvider.notifier).execute(command);

  @override
  void select(Selection? selection) =>
      ref.read(canvasStateProvider.notifier).select(selection);

  @override
  void hover(Selection? hover) =>
      ref.read(canvasStateProvider.notifier).hover(hover);

  // ── Double-click tracking ──────────────────────────────────────────────────

  DateTime? _lastTapTime;
  Offset? _lastTapPosition;

  // ── Pointer signal ─────────────────────────────────────────────────────────

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final factor = event.scrollDelta.dy < 0 ? 1.12 : (1.0 / 1.12);
      ref.read(canvasStateProvider.notifier).zoom(factor, event.localPosition);
    }
  }

  // ── Pointer down ───────────────────────────────────────────────────────────

  void _onPointerDown(PointerDownEvent event) {
    _focusNode.requestFocus();
    _touches[event.pointer] = event.localPosition;

    // Two or more simultaneous touch points → enter (or stay in) pinch mode.
    if (_touches.length >= 2) {
      if (!_isPinching) _startPinch();
      // Cancel any in-progress single-pointer pan.
      setState(() {
        _isPanning = false;
        _panAnchorScreen = null;
        _panOffsetAtAnchor = null;
      });
      return;
    }

    // Middle mouse or Space + left button → pan.
    if (event.buttons == 4 || (_isSpacePanning && event.buttons == 1)) {
      final cs = ref.read(canvasStateProvider);
      setState(() {
        _isPanning = true;
        _panAnchorScreen = event.localPosition;
        _panOffsetAtAnchor = cs.panOffset;
      });
      return;
    }
    // Forward left-click (1) and right-click (2) to the active tool handler.
    // All other buttons (e.g. back/forward) are ignored.
    if (event.buttons != 1 && event.buttons != 2) return;

    // Right-click in select mode → context menu.
    if (event.buttons == 2 && ref.read(canvasStateProvider).currentTool == ToolMode.select) {
      _showContextMenu(event.localPosition);
      return;
    }

    // Double-click in select mode → rename room.
    if (event.buttons == 1 && ref.read(canvasStateProvider).currentTool == ToolMode.select) {
      final now = DateTime.now();
      final isDouble = _lastTapTime != null &&
          now.difference(_lastTapTime!) < const Duration(milliseconds: 350) &&
          _lastTapPosition != null &&
          (_lastTapPosition! - event.localPosition).distance < 20;
      _lastTapTime = now;
      _lastTapPosition = event.localPosition;
      if (isDouble) {
        final cs = ref.read(canvasStateProvider);
        final derived = ref.read(derivedFloorProvider);
        final mmPos = _screenToMm(event.localPosition, cs);
        final hitRoom = HitTester.roomAtPoint(mmPos, derived.floor.rooms);
        if (hitRoom != null) {
          _renameRoomDialog(hitRoom.id, hitRoom.label);
          return;
        }
      }
    }

    // Calibration mode: left-click adds a calibration point.
    final refState = ref.read(referenceLayerProvider);
    if (refState.isCalibrating && event.buttons == 1) {
      final cs = ref.read(canvasStateProvider);
      final mmPos = _screenToMm(event.localPosition, cs);
      final pt = Offset(mmPos.x, mmPos.y);
      final second = ref.read(referenceLayerProvider.notifier).addCalibrationPoint(pt);
      if (second != null) {
        final p1 = ref.read(referenceLayerProvider).calibPoint1!;
        _showCalibrationDialog(p1, second);
      }
      return;
    }

    // Reference layer drag: left-click in select mode when over the ref image
    // and the layer is not locked.
    if (event.buttons == 1 &&
        ref.read(canvasStateProvider).currentTool == ToolMode.select) {
      final refLayer = ref.read(referenceLayerProvider).layer;
      if (refLayer != null && !refLayer.locked) {
        final cs = ref.read(canvasStateProvider);
        final mmPos = _screenToMm(event.localPosition, cs);
        final refRect = Rect.fromLTWH(
          refLayer.offsetX, refLayer.offsetY,
          refLayer.widthMm, refLayer.heightMm,
        );
        if (refRect.contains(Offset(mmPos.x, mmPos.y))) {
          // Only drag if there is no room underneath.
          final hitRoom = HitTester.roomAtPoint(
              mmPos, ref.read(derivedFloorProvider).floor.rooms);
          if (hitRoom == null) {
            setState(() {
              _isDraggingRef = true;
              _refDragAnchorScreen = event.localPosition;
              _refOffsetXAtDragStart = refLayer.offsetX;
              _refOffsetYAtDragStart = refLayer.offsetY;
            });
            return;
          }
        }
      }
    }

    _activeHandler.onPointerDown(event, this, _toolContext());
  }

  void _startPinch() {
    final pts = _touches.values.toList();
    final a = pts[0];
    final b = pts[1];
    final cs = ref.read(canvasStateProvider);
    _pinchStartDistance = (b - a).distance;
    _pinchStartMidpoint = (a + b) / 2;
    _pinchStartZoom = cs.zoom;
    _pinchStartPanOffset = cs.panOffset;
    _isPinching = true;
  }

  void _updatePinch() {
    final pts = _touches.values.toList();
    final a = pts[0];
    final b = pts[1];
    final currentDist = (b - a).distance;
    final currentMid = (a + b) / 2;

    if (_pinchStartDistance < 1.0) return;

    final newZoom = _pinchStartZoom * (currentDist / _pinchStartDistance);

    // Keep the world-space point that was under the initial pinch midpoint
    // anchored under the current midpoint as the user also pans.
    final worldMidX = (_pinchStartMidpoint.dx - _pinchStartPanOffset.dx) / _pinchStartZoom;
    final worldMidY = (_pinchStartMidpoint.dy - _pinchStartPanOffset.dy) / _pinchStartZoom;
    final newPan = Offset(
      currentMid.dx - worldMidX * newZoom,
      currentMid.dy - worldMidY * newZoom,
    );

    ref.read(canvasStateProvider.notifier).setPanAndZoom(newZoom, newPan);
  }

  // ── Pointer move ───────────────────────────────────────────────────────────

  void _onPointerMove(PointerMoveEvent event) {
    // Always update tracked position (needed for pinch distance calculation).
    if (_touches.containsKey(event.pointer)) {
      _touches[event.pointer] = event.localPosition;
    }

    if (_isPinching) {
      if (_touches.length >= 2) _updatePinch();
      return;
    }

    if (_isPanning && _panAnchorScreen != null && _panOffsetAtAnchor != null) {
      final delta = event.localPosition - _panAnchorScreen!;
      ref.read(canvasStateProvider.notifier).setPan(_panOffsetAtAnchor! + delta);
      return;
    }

    if (_isDraggingRef && _refDragAnchorScreen != null) {
      final cs = ref.read(canvasStateProvider);
      final delta = event.localPosition - _refDragAnchorScreen!;
      // Convert screen delta to mm delta.
      final dx = delta.dx / cs.zoom;
      final dy = delta.dy / cs.zoom;
      ref.read(referenceLayerProvider.notifier).setOffset(
        _refOffsetXAtDragStart + dx,
        _refOffsetYAtDragStart + dy,
      );
      return;
    }

    _activeHandler.onPointerMove(event, this, _toolContext());
    _notifySnapState();
  }

  // ── Pointer up ─────────────────────────────────────────────────────────────

  void _onPointerUp(PointerUpEvent event) {
    _touches.remove(event.pointer);

    if (_isPinching) {
      // End pinch once fewer than 2 fingers remain.
      if (_touches.length < 2) _isPinching = false;
      // Do not forward to tool handler — the gesture consumed these pointers.
      return;
    }

    if (_isPanning) {
      setState(() {
        _isPanning = false;
        _panAnchorScreen = null;
        _panOffsetAtAnchor = null;
      });
      return;
    }

    if (_isDraggingRef) {
      setState(() {
        _isDraggingRef = false;
        _refDragAnchorScreen = null;
      });
      return;
    }

    _activeHandler.onPointerUp(event, this, _toolContext());
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _touches.remove(event.pointer);
    if (_isPinching && _touches.length < 2) _isPinching = false;
  }

  // ── Hover ──────────────────────────────────────────────────────────────────

  void _onHover(PointerHoverEvent event) {
    if (_isPanning) return;

    ref.read(cursorMmProvider.notifier).state = toMm(event.localPosition);

    _activeHandler.onHover(event, this, _toolContext());
    _notifySnapState();
  }

  // ── Keyboard ───────────────────────────────────────────────────────────────

  void _onKeyEvent(KeyEvent event) {
    // Space: temporary pan mode while held.
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent && !_isSpacePanning) {
        setState(() => _isSpacePanning = true);
      } else if (event is KeyUpEvent) {
        setState(() {
          _isSpacePanning = false;
          // End any in-progress space-drag pan.
          _isPanning = false;
          _panAnchorScreen = null;
          _panOffsetAtAnchor = null;
        });
      }
      return;
    }

    if (event is! KeyDownEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed;

    // Global: fit to screen / zoom to selection (Home).
    if (event.logicalKey == LogicalKeyboardKey.home) {
      final allRooms = ref.read(derivedFloorProvider).floor.rooms;
      final selection = ref.read(canvasStateProvider).selection;

      final List<Room> target;
      double paddingPx = 80;
      switch (selection) {
        case RoomSelection(:final roomId):
          final room = allRooms.byId(roomId);
          target = room != null ? [room] : allRooms;
          if (room != null) paddingPx = 120;
        case MultiRoomSelection(:final roomIds):
          final rooms =
              allRooms.where((r) => roomIds.contains(r.id)).toList();
          target = rooms.isNotEmpty ? rooms : allRooms;
          if (rooms.isNotEmpty) paddingPx = 120;
        default:
          target = allRooms;
      }

      // Read the canvas render box size from the widget's own context.
      final canvasCtx = context;
      final size = canvasCtx.size ?? const Size(800, 600);
      ref
          .read(canvasStateProvider.notifier)
          .fitToScreen(target, size, paddingPx: paddingPx);
      return;
    }

    // Global: save / open.
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyS) {
      StorageActions.save(context, ref);
      return;
    }
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyO) {
      StorageActions.openPlan(context, ref);
      return;
    }

    // Global: undo / redo.
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyZ) {
      ref.read(floorPlanProvider.notifier).undo();
      return;
    }

    // Global: duplicate selected room(s).
    if (ctrl && (event.logicalKey == LogicalKeyboardKey.keyD || event.logicalKey == LogicalKeyboardKey.keyM)) {
      final sel = ref.read(canvasStateProvider).selection;
      switch (sel) {
        case RoomSelection(:final roomId):
          final cmd = DuplicateRoomCommand(sourceRoomId: roomId);
          ref.read(floorPlanProvider.notifier).execute(cmd);
          ref.read(canvasStateProvider.notifier).select(RoomSelection(cmd.newRoomId));
        case MultiRoomSelection(:final roomIds):
          final cmds = [
            for (final id in roomIds) DuplicateRoomCommand(sourceRoomId: id),
          ];
          for (final cmd in cmds) {
            ref.read(floorPlanProvider.notifier).execute(cmd);
          }
          ref.read(canvasStateProvider.notifier).select(
                MultiRoomSelection({for (final cmd in cmds) cmd.newRoomId}),
              );
        default:
          break;
      }
      return;
    }
    if (ctrl &&
        (event.logicalKey == LogicalKeyboardKey.keyY ||
            (HardwareKeyboard.instance.isShiftPressed &&
                event.logicalKey == LogicalKeyboardKey.keyZ))) {
      ref.read(floorPlanProvider.notifier).redo();
      return;
    }

    // Global: select all rooms (Ctrl+A) / deselect all (Ctrl+Shift+A).
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyA) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        ref.read(canvasStateProvider.notifier).select(null);
      } else {
        final rooms = ref.read(derivedFloorProvider).floor.rooms;
        if (rooms.isNotEmpty) {
          ref.read(canvasStateProvider.notifier).select(
            MultiRoomSelection({for (final r in rooms) r.id}),
          );
        }
      }
      return;
    }

    // Global: zoom to 100% (Ctrl+0).
    if (ctrl && event.logicalKey == LogicalKeyboardKey.digit0) {
      final cs = ref.read(canvasStateProvider);
      final size = context.size ?? const Size(900, 600);
      // Keep the canvas centre pinned in world space.
      final worldCx = (size.width / 2 - cs.panOffset.dx) / cs.zoom;
      final worldCy = (size.height / 2 - cs.panOffset.dy) / cs.zoom;
      ref.read(canvasStateProvider.notifier).setPanAndZoom(
        1.0,
        Offset(size.width / 2 - worldCx, size.height / 2 - worldCy),
      );
      return;
    }

    // Arrow keys: pan canvas (nothing selected) or nudge selected room.
    if (!ctrl) {
      Offset? arrowDir;
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft)  arrowDir = const Offset(-1, 0);
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) arrowDir = const Offset( 1, 0);
      if (event.logicalKey == LogicalKeyboardKey.arrowUp)    arrowDir = const Offset(0, -1);
      if (event.logicalKey == LogicalKeyboardKey.arrowDown)  arrowDir = const Offset(0,  1);
      if (arrowDir != null) {
        final cs = ref.read(canvasStateProvider);
        if (cs.currentTool == ToolMode.select) {
          if (cs.selection case RoomSelection(:final roomId)) {
            // Nudge the selected room by a small step.
            final room = ref.read(derivedFloorProvider).floor.rooms.byId(roomId);
            if (room != null) {
              final step = HardwareKeyboard.instance.isShiftPressed ? 100.0 : 10.0;
              final b = room.bounds;
              ref.read(floorPlanProvider.notifier).execute(
                MoveRoomCommand(
                  roomId: roomId,
                  newBounds: b.copyWith(
                    x: b.x + arrowDir.dx * step,
                    y: b.y + arrowDir.dy * step,
                  ),
                ),
              );
            }
          } else if (cs.selection == null) {
            final step = HardwareKeyboard.instance.isShiftPressed ? 200.0 : 50.0;
            ref.read(canvasStateProvider.notifier).pan(arrowDir * step);
          }
          return;
        }
      }
    }

    // Global: toggle snap (G key).
    if (!ctrl && event.logicalKey == LogicalKeyboardKey.keyG) {
      final current = ref.read(snapEnabledProvider);
      ref.read(snapEnabledProvider.notifier).state = !current;
      return;
    }

    // Global: tool shortcuts — look up the key in the registry.
    if (!ctrl) {
      final reg = _registry.registrationForKey(event.logicalKey);
      if (reg != null) {
        ref.read(canvasStateProvider.notifier).setTool(reg.mode);
        return;
      }
    }

    // Global: Escape → go to select tool (handler deactivated, selection cleared).
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      final consumed = _activeHandler.onKeyEvent(event, this, _toolContext());
      if (!consumed) {
        ref.read(canvasStateProvider.notifier).setTool(ToolMode.select);
      }
      return;
    }

    // §9 — confirm before deleting a room that has openings.
    if (!ctrl &&
        (event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.backspace)) {
      final sel = ref.read(canvasStateProvider).selection;
      if (sel is RoomSelection) {
        final d = ref.read(derivedFloorProvider);
        _confirmDeleteRoom(sel.roomId, d);
        return;
      }
    }

    // Tool-specific keys (Enter, Delete, etc.).
    _activeHandler.onKeyEvent(event, this, _toolContext()); // return value intentionally ignored here — handlers use it only for Escape
  }

  // ── Calibration dialog ─────────────────────────────────────────────────────

  Future<void> _showCalibrationDialog(Offset p1, Offset p2) async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => _CalibrationDialog(
        onCancel: () {
          ref.read(referenceLayerProvider.notifier).cancelCalibration();
          Navigator.of(ctx).pop();
        },
      ),
    );
    if (!mounted) return;
    if (result != null) {
      final distMm = double.tryParse(result.trim().replaceAll(',', '.'));
      if (distMm != null && distMm > 0) {
        ref.read(referenceLayerProvider.notifier).applyCalibration(p1, p2, distMm);
        // Fit the view to the newly-calibrated image so it doesn't fly off-screen.
        _fitViewToReferenceLayer();
      } else {
        ref.read(referenceLayerProvider.notifier).cancelCalibration();
      }
    }
  }

  /// Fits the canvas pan/zoom so the reference layer is fully visible with a
  /// small margin.  Called after calibration to prevent the image from
  /// disappearing off-screen when the scale changes significantly.
  void _fitViewToReferenceLayer() {
    final layer = ref.read(referenceLayerProvider).layer;
    if (layer == null) return;

    final canvasSize = context.size ?? const Size(900, 600);
    const padding = 60.0; // px margin around the image

    final zoomX = (canvasSize.width - padding * 2) / layer.widthMm;
    final zoomY = (canvasSize.height - padding * 2) / layer.heightMm;
    final newZoom = (zoomX < zoomY ? zoomX : zoomY)
        .clamp(AppConstants.minZoom, AppConstants.maxZoom);

    // Centre the image on the canvas.
    final imgCx = layer.offsetX + layer.widthMm / 2;
    final imgCy = layer.offsetY + layer.heightMm / 2;
    final newPan = Offset(
      canvasSize.width / 2 - imgCx * newZoom,
      canvasSize.height / 2 - imgCy * newZoom,
    );

    ref.read(canvasStateProvider.notifier).setPanAndZoom(newZoom, newPan);
  }

  // ── Screen to mm helper ────────────────────────────────────────────────────

  Point2D _screenToMm(Offset screen, CanvasState cs) {
    return Point2D(
      (screen.dx - cs.panOffset.dx) / cs.zoom,
      (screen.dy - cs.panOffset.dy) / cs.zoom,
    );
  }

  // ── Rename room dialog ─────────────────────────────────────────────────────

  Future<void> _renameRoomDialog(String roomId, String currentLabel) async {
    final controller = TextEditingController(text: currentLabel);
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: currentLabel.length,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename room'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Room name'),
          onSubmitted: (_) => Navigator.of(ctx).pop(controller.text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(controller.text), child: const Text('Rename')),
        ],
      ),
    );
    controller.dispose();
    if (!mounted) return;
    if (result != null && result.trim().isNotEmpty && result.trim() != currentLabel) {
      ref.read(floorPlanProvider.notifier).execute(
        RenameRoomCommand(roomId: roomId, newLabel: result.trim()),
      );
    }
  }

  // ── Context menu ───────────────────────────────────────────────────────────

  Future<void> _showContextMenu(Offset localPosition) async {
    final cs = ref.read(canvasStateProvider);
    final derived = ref.read(derivedFloorProvider);
    final mmPos = _screenToMm(localPosition, cs);
    final room = HitTester.roomAtPoint(mmPos, derived.floor.rooms);
    if (room == null) return;

    // Select the room if not already selected.
    ref.read(canvasStateProvider.notifier).select(RoomSelection(room.id));

    final box = context.findRenderObject() as RenderBox;
    final globalPos = box.localToGlobal(localPosition);

    final chosen = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPos.dx, globalPos.dy, globalPos.dx + 1, globalPos.dy + 1,
      ),
      items: [
        const PopupMenuItem(value: 'rename', child: Text('Rename')),
        const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );

    if (!mounted) return;
    switch (chosen) {
      case 'rename':
        _renameRoomDialog(room.id, room.label);
      case 'duplicate':
        final cmd = DuplicateRoomCommand(sourceRoomId: room.id);
        ref.read(floorPlanProvider.notifier).execute(cmd);
        ref.read(canvasStateProvider.notifier).select(RoomSelection(cmd.newRoomId));
      case 'delete':
        _confirmDeleteRoom(room.id, derived);
    }
  }

  // ── Confirm delete room ─────────────────────────────────────────────────────

  Future<void> _confirmDeleteRoom(String roomId, DerivedFloorState derived) async {
    final room = derived.floor.rooms.byId(roomId);
    if (room == null) return;

    final doorCount = derived.floor.doors
        .where((d) => derived.walls
            .where((w) => w.id == d.wallId)
            .any((w) => w.roomIds.contains(roomId)))
        .length;
    final windowCount = derived.floor.windows
        .where((w) => derived.walls
            .where((wl) => wl.id == w.wallId)
            .any((wl) => wl.roomIds.contains(roomId)))
        .length;

    final hasOpenings = doorCount > 0 || windowCount > 0;

    if (hasOpenings) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete room?'),
          content: Text(
            '${room.label} has $doorCount door${doorCount == 1 ? '' : 's'} and '
            '$windowCount window${windowCount == 1 ? '' : 's'} that will also be deleted.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }

    ref.read(floorPlanProvider.notifier).execute(DeleteRoomCommand(roomId: roomId));
    ref.read(canvasStateProvider.notifier).select(null);
  }

  // ── Cursor ─────────────────────────────────────────────────────────────────

  MouseCursor _cursor(CanvasState cs) {
    if (_isPanning || _isDraggingRef) return SystemMouseCursors.grabbing;
    if (_isSpacePanning) return SystemMouseCursors.grab;
    if (ref.read(referenceLayerProvider).isCalibrating) return SystemMouseCursors.precise;
    return _activeHandler.cursor(cs);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = ref.watch(canvasStateProvider);
    final derived = ref.watch(derivedFloorProvider);
    final rooms = derived.floor.rooms;
    final walls = derived.walls;
    final boundaries = derived.floor.softBoundaries;
    final config = ref.watch(configProvider);
    final colors = Theme.of(context).extension<FloorplanColors>()!;
    final refState = ref.watch(referenceLayerProvider);
    final calibPoints = <Offset>[
      if (refState.calibPoint1 != null) refState.calibPoint1!,
    ];

    final sunSim = ref.watch(sunSimProvider);
    final sunSettings =
        ref.watch(floorPlanProvider.select((p) => p.sunSimSettings));
    final effectiveNorth =
        sunSim.northAngleLive ?? sunSettings.northAngleDeg;
    SolarPosition? solarPos;
    if (sunSim.isActive) {
      solarPos = SolarCalculator.calculate(
          sunSettings.latitude, sunSim.dateTime);
    }
    final sunHours = sunSim.isActive ? ref.watch(sunHoursProvider) : const <String, double>{};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvasCtx = CanvasRenderContext(
      zoom: cs.zoom,
      panOffset: cs.panOffset,
      rooms: rooms,
      walls: walls,
      colors: colors,
      config: config,
      isDark: isDark,
      sun: sunSim.isActive
          ? SunRenderContext(
              dateTime: sunSim.dateTime,
              settings: sunSettings.copyWith(northAngleDeg: effectiveNorth),
              position: solarPos,
              hours: sunHours,
            )
          : null,
    );

    // Activate/deactivate handlers on tool change.
    ref.listen<ToolMode>(
      canvasStateProvider.select((s) => s.currentTool),
      (previous, next) {
        if (previous != null && previous != next) {
          _registry.handlerFor(previous).deactivate(this);
          _registry.handlerFor(next).activate(this);
          _cancelSnap();
        }
      },
    );

    // §8.3 — fire the selection pulse whenever a new entity is selected.
    ref.listen<Selection?>(
      canvasStateProvider.select((s) => s.selection),
      (previous, next) {
        if (next != null) _pulseController.forward(from: 0);
      },
    );

    final handler = _registry.handlerFor(cs.currentTool);

    // Resolve selected room(s).
    final String? selectedRoomId = switch (cs.selection) {
      RoomSelection(:final roomId) => roomId,
      _ => null,
    };
    final Set<String> selectedRoomIds = switch (cs.selection) {
      MultiRoomSelection(:final roomIds) => roomIds,
      _ => const {},
    };
    final selectedRoom = selectedRoomId != null ? rooms.byId(selectedRoomId) : null;

    final ghostRect = handler.ghostRect(rooms, config);
    final isMovingGhost = handler.isMovingGhost;
    final highlightedWallId = handler.highlightedWallId;
    final zoneGhostPoints = handler.zoneGhostPoints;
    final showHandles = handler.showHandles;

    // Ghost door: placement tool OR drag in select tool.
    final ghostDoorWall = handler.ghostDoorWall;
    final ghostDoorPos = handler.ghostDoorPosition(config);

    // Ghost window: placement tool OR drag in select tool.
    final ghostWindowWall = handler.ghostWindowWall;
    final ghostWindowPos = handler.ghostWindowPosition(config);
    final ghostWindowId = handler.ghostWindowId;
    final additionalGhostRects = handler.additionalGhostRects(rooms, config);
    final ghostRoomIds = handler.ghostRoomIds;
    final marqueeRect = handler.marqueeRect;
    final measureStart = handler.measureStart;
    final measureEnd = handler.measureEnd;
    final measureGhost = handler.measureGhost;

    // Painter selection strings (unpack from sealed class).
    final String? hoveredRoomId = switch (cs.hover) {
      RoomSelection(:final roomId) => roomId,
      _ => null,
    };
    final hoveredRoom = hoveredRoomId != null ? rooms.byId(hoveredRoomId) : null;
    final String? selWallId = switch (cs.selection) {
      WallSelection(:final wallId) => wallId,
      _ => null,
    };
    final String? hovWallId = switch (cs.hover) {
      WallSelection(:final wallId) => wallId,
      _ => null,
    };
    final String? selDoorId = switch (cs.selection) {
      DoorSelection(:final doorId) => doorId,
      _ => null,
    };
    final String? hovDoorId = switch (cs.hover) {
      DoorSelection(:final doorId) => doorId,
      _ => null,
    };
    final String? selWinId = switch (cs.selection) {
      WindowSelection(:final windowId) => windowId,
      _ => null,
    };
    final String? hovWinId = switch (cs.hover) {
      WindowSelection(:final windowId) => windowId,
      _ => null,
    };
    final String? selBoundaryId = switch (cs.selection) {
      SoftBoundarySelection(:final boundaryId) => boundaryId,
      _ => null,
    };
    final selectedZone = selBoundaryId != null
        ? boundaries.byId(selBoundaryId)
        : null;
    final String? hovBoundaryId = switch (cs.hover) {
      SoftBoundarySelection(:final boundaryId) => boundaryId,
      _ => null,
    };

    // Resolve selected window + its wall for endpoint handle drawing.
    FloorWindow? selectedWin;
    Wall? selectedWinWall;
    if (selWinId != null) {
      outer:
      for (final wall in walls) {
        for (final window in wall.windows) {
          if (window.id == selWinId) {
            selectedWin = window;
            selectedWinWall = wall;
            break outer;
          }
        }
      }
    }

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: Listener(
        onPointerSignal: _onPointerSignal,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        child: MouseRegion(
          cursor: _cursor(cs),
          onHover: _onHover,
          onExit: (_) => ref.read(cursorMmProvider.notifier).state = null,
          child: ClipRect(
            child: Stack(
              children: [
              // Grid
              if (_gridLayer.build(context, canvasCtx) case final w?) w,

              // Floor plan
              RepaintBoundary(
                child: CustomPaint(
                  painter: FloorPlanPainter(
                    rooms: rooms,
                    walls: walls,
                    softBoundaries: boundaries,
                    config: config,
                    colors: colors,
                    zoom: cs.zoom,
                    panOffset: cs.panOffset,
                    selectedEntityId: selectedRoomId,
                    hoveredEntityId: hoveredRoomId,
                    selectedWallId: selWallId,
                    hoveredWallId: hovWallId,
                    selectedDoorId: selDoorId,
                    hoveredDoorId: hovDoorId,
                    selectedWindowId: selWinId,
                    hoveredWindowId: hovWinId,
                    selectedSoftBoundaryId: selBoundaryId,
                    hoveredSoftBoundaryId: hovBoundaryId,
                    selectedRoomIds: selectedRoomIds,
                    ghostRoomIds: ghostRoomIds.isNotEmpty
                        ? ghostRoomIds
                        : (isMovingGhost && selectedRoomId != null
                            ? {selectedRoomId}
                            : const {}),
                    ghostWindowId: ghostWindowId,
                    highlightedWallId: highlightedWallId,
                    referenceLayer: refState.layer,
                    calibrationPoints: calibPoints,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),

              // Sunlight floor illumination (above floor fills, below walls)
              if (_sunlightLayer.build(context, canvasCtx) case final w?) w,

              // Sun hours badges
              if (_sunHoursLayer.build(context, canvasCtx) case final w?) w,

              // Sun-direction overlay (above floor plan, below rulers)
              if (_sunDirectionLayer.build(context, canvasCtx) case final w?) w,

              // §1.3 / §A.3 — empty-canvas hint shown until the first room is drawn.
              // The "Open" link is interactive; the rest ignores pointer events.
              if (rooms.isEmpty)
                Center(
                  child: Opacity(
                    opacity: 0.45,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IgnorePointer(
                          child: Icon(
                            Icons.crop_square_outlined,
                            size: 56,
                            color: colors.dimensionTextColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        IgnorePointer(
                          child: Text(
                            'Draw your first room',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                              color: colors.dimensionTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        IgnorePointer(
                          child: Text(
                            'Press R then drag  ·  or select Room and drag',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.dimensionTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextButton.icon(
                          onPressed: () =>
                              StorageActions.openPlan(context, ref),
                          icon: const Icon(Icons.folder_open_outlined, size: 16),
                          label: const Text('Open an existing plan'),
                          style: TextButton.styleFrom(
                            foregroundColor: colors.dimensionTextColor,
                            textStyle: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // §6.2 — hint shown while a zone is being drawn.
              if (cs.currentTool == ToolMode.drawSoftBoundary &&
                  handler.boundaryInProgress.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.inverseSurface.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Click to add point  ·  Enter to finish  ·  Esc to cancel',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onInverseSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Rulers (horizontal top + vertical left)
              if (_rulerLayer.build(context, canvasCtx) case final w?) w,

              // D.1 — Scale bar (bottom-left, above the ruler gutter)
              Positioned(
                left: 28,
                bottom: 12,
                child: IgnorePointer(
                  child: _ScaleBar(zoom: cs.zoom, colors: colors),
                ),
              ),


              // Overlay (ghost rects, handles, door/window ghosts, boundary)
              CustomPaint(
                painter: OverlayPainter(
                  ghostRect: ghostRect,
                  selectedRoom:
                      (isMovingGhost || !showHandles) ? null : selectedRoom,
                  zoom: cs.zoom,
                  panOffset: cs.panOffset,
                  colors: colors,
                  isMovingGhost: isMovingGhost,
                  showHandles: showHandles,
                  ghostDoorWall: ghostDoorWall,
                  ghostDoorPosition: ghostDoorPos,
                  ghostDoorWidthMm: handler.ghostDoorWidthOverride ?? config.doorWidthMm,
                  ghostDoorSwing: handler.ghostDoorSwing,
                  ghostWindowWall: ghostWindowWall,
                  ghostWindowPosition: ghostWindowPos,
                  ghostWindowWidthMm: handler.ghostWindowWidthOverride ?? config.windowWidthMm,
                  additionalGhostRects: additionalGhostRects,
                  marqueeRect: marqueeRect,
                  selectedWindow: ghostWindowId == null ? selectedWin : null,
                  selectedWindowWall: ghostWindowId == null ? selectedWinWall : null,
                  boundaryInProgress: handler.boundaryInProgress,
                  boundaryGhostEnd: handler.boundaryGhostEnd,
                  selectionPulse: _pulseController.value,
                  hoveredRoom: hoveredRoom,
                  selectedZone: selectedZone,
                  zoneGhostPoints: zoneGhostPoints,
                  snapLines: handler.snapLines,
                  measureStart: measureStart,
                  measureEnd: measureEnd,
                  measureGhost: measureGhost,
                ),
                child: const SizedBox.expand(),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Scale bar ────────────────────────────────────────────────────────────────

class _ScaleBar extends StatelessWidget {
  const _ScaleBar({required this.zoom, required this.colors});

  final double zoom;
  final FloorplanColors colors;

  /// Picks a "nice" round scale length (in mm) and its display label so that
  /// the rendered bar is approximately [_targetPx] pixels wide.
  static const double _targetPx = 100;

  static ({double lengthMm, String label}) _pickScale(double zoom) {
    final rawMm = _targetPx / zoom;

    // Snap to the nearest value in the 1–2–5 series (e.g. 100, 200, 500,
    // 1000, 2000, 5000, 10 000 mm …).
    final exp = (log(rawMm) / log(10)).floor();
    final mag = pow(10, exp).toDouble();
    final double nice;
    if (rawMm <= mag) {
      nice = mag;
    } else if (rawMm <= mag * 2) {
      nice = mag * 2;
    } else if (rawMm <= mag * 5) {
      nice = mag * 5;
    } else {
      nice = mag * 10;
    }

    final String label;
    if (nice >= 1000) {
      final m = nice / 1000;
      label = '${m == m.roundToDouble() ? m.round() : m.toStringAsFixed(1)} m';
    } else {
      label = '${nice.round()} mm';
    }

    return (lengthMm: nice, label: label);
  }

  @override
  Widget build(BuildContext context) {
    final (:lengthMm, :label) = _pickScale(zoom);
    final barWidthPx = (lengthMm * zoom).clamp(20.0, 300.0);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final barColor = colors.dimensionTextColor.withValues(alpha: 0.85);
    final bgColor =
        (isDark ? Colors.black : Colors.white).withValues(alpha: 0.60);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Horizontal bar with end ticks.
          SizedBox(
            width: barWidthPx,
            height: 10,
            child: CustomPaint(painter: _ScaleBarPainter(color: barColor)),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: barColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScaleBarPainter extends CustomPainter {
  const _ScaleBarPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.square;

    const tickH = 6.0;
    final y = size.height / 2;

    // Horizontal line.
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    // Left tick.
    canvas.drawLine(Offset(0, y - tickH / 2), Offset(0, y + tickH / 2), paint);
    // Right tick.
    canvas.drawLine(
        Offset(size.width, y - tickH / 2), Offset(size.width, y + tickH / 2), paint);
  }

  @override
  bool shouldRepaint(_ScaleBarPainter old) => color != old.color;
}

// ── Calibration dialog ─────────────────────────────────────────────────────────

class _CalibrationDialog extends StatefulWidget {
  final VoidCallback onCancel;

  const _CalibrationDialog({required this.onCancel});

  @override
  State<_CalibrationDialog> createState() => _CalibrationDialogState();
}

class _CalibrationDialogState extends State<_CalibrationDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Calibrate scale'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter the real-world distance between the two points you clicked:',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Distance',
              suffixText: 'mm',
            ),
            onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: widget.onCancel,
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
