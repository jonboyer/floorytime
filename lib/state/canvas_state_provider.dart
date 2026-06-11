import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../canvas/selection.dart';
import '../models/enums.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../utils/constants.dart';

export '../canvas/selection.dart';

/// Ephemeral canvas UI state. Not part of the document; not pushed to history.
class CanvasState {
  final ToolMode currentTool;

  /// The entity the user has explicitly selected (e.g. by clicking).
  final Selection? selection;

  /// The entity currently under the cursor (transient hover highlight).
  final Selection? hover;

  final double zoom;
  final Offset panOffset;

  const CanvasState({
    this.currentTool = ToolMode.select,
    this.selection,
    this.hover,
    this.zoom = AppConstants.defaultZoom,
    this.panOffset = Offset.zero,
  });

  CanvasState copyWith({
    ToolMode? currentTool,
    Selection? selection,
    bool clearSelection = false,
    Selection? hover,
    bool clearHover = false,
    double? zoom,
    Offset? panOffset,
  }) =>
      CanvasState(
        currentTool: currentTool ?? this.currentTool,
        selection: clearSelection ? null : (selection ?? this.selection),
        hover: clearHover ? null : (hover ?? this.hover),
        zoom: zoom ?? this.zoom,
        panOffset: panOffset ?? this.panOffset,
      );
}

final canvasStateProvider =
    StateNotifierProvider<CanvasStateNotifier, CanvasState>(
  (ref) => CanvasStateNotifier(),
);

class CanvasStateNotifier extends StateNotifier<CanvasState> {
  CanvasStateNotifier() : super(const CanvasState());

  void setTool(ToolMode tool) {
    state = state.copyWith(
      currentTool: tool,
      clearSelection: true,
    );
  }

  void select(Selection? sel) {
    state = state.copyWith(
      selection: sel,
      clearSelection: sel == null,
    );
  }

  void hover(Selection? sel) {
    state = state.copyWith(
      hover: sel,
      clearHover: sel == null,
    );
  }

  void zoom(double factor, Offset focalPoint) {
    final newZoom =
        (state.zoom * factor).clamp(AppConstants.minZoom, AppConstants.maxZoom);
    final scale = newZoom / state.zoom;
    final newPan = focalPoint - (focalPoint - state.panOffset) * scale;
    state = state.copyWith(zoom: newZoom, panOffset: newPan);
  }

  void pan(Offset delta) {
    state = state.copyWith(panOffset: state.panOffset + delta);
  }

  void setPan(Offset offset) {
    state = state.copyWith(panOffset: offset);
  }

  /// Sets both zoom and pan in a single state update (used by pinch-to-zoom
  /// so the canvas doesn't repaint twice per gesture frame).
  void setPanAndZoom(double newZoom, Offset newPan) {
    state = state.copyWith(
      zoom: newZoom.clamp(AppConstants.minZoom, AppConstants.maxZoom),
      panOffset: newPan,
    );
  }

  /// Zooms and pans so [rooms] fill the canvas with [paddingPx] of margin on
  /// each side. If [rooms] is empty, resets to the default zoom at the origin.
  ///
  /// [paddingPx] defaults to 80 px (fit all rooms). Pass a larger value
  /// (e.g. 120) when zooming to a small selection so surrounding context
  /// remains visible. Zoom is capped at [AppConstants.maxZoom].
  void fitToScreen(List<Room> rooms, Size canvasSize, {double paddingPx = 80}) {
    if (rooms.isEmpty) {
      state = state.copyWith(
        zoom: AppConstants.defaultZoom,
        panOffset: Offset.zero,
      );
      return;
    }

    // Bounding box of all rooms in mm.
    double minX = double.infinity, minY = double.infinity;
    double maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final r in rooms) {
      if (r.bounds.x < minX) minX = r.bounds.x;
      if (r.bounds.y < minY) minY = r.bounds.y;
      if (r.bounds.right > maxX) maxX = r.bounds.right;
      if (r.bounds.bottom > maxY) maxY = r.bounds.bottom;
    }

    final contentW = maxX - minX;
    final contentH = maxY - minY;

    final zoomX = (canvasSize.width - paddingPx * 2) / contentW;
    final zoomY = (canvasSize.height - paddingPx * 2) / contentH;
    final newZoom =
        (zoomX < zoomY ? zoomX : zoomY).clamp(AppConstants.minZoom, AppConstants.maxZoom);

    // Pan so the bounding-box centre lands at the canvas centre.
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final newPan = Offset(
      canvasSize.width / 2 - cx * newZoom,
      canvasSize.height / 2 - cy * newZoom,
    );

    state = state.copyWith(zoom: newZoom, panOffset: newPan);
  }
}

/// Current cursor position in mm-space.
/// Updated on every hover event; null when the cursor is outside the canvas.
/// Kept separate from [CanvasState] so status-bar rebuilds don't trigger
/// canvas repaints on every mouse-move.
final cursorMmProvider = StateProvider<Point2D?>((ref) => null);

/// True for ~400 ms after SnapEngine fires an element-edge snap (i.e. the
/// snapped point differs from the raw grid snap).  Drives the magnet icon in
/// the status bar.  Kept separate from [CanvasState] for the same reason as
/// [cursorMmProvider].
final snapActiveProvider = StateProvider<bool>((ref) => false);

/// Whether grid snapping is enabled. Toggled with the G key.
/// Kept separate from [CanvasState] because it doesn't affect canvas painting.
final snapEnabledProvider = StateProvider<bool>((ref) => true);
