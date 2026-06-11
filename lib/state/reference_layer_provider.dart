import 'dart:ui' show Offset;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/reference_layer.dart';

// ─── State ────────────────────────────────────────────────────────────────────

class ReferenceLayerState {
  final ReferenceLayer? layer;

  /// True while the user is clicking two calibration points on the canvas.
  final bool isCalibrating;

  /// First calibration point in mm-space (set after first click).
  final Offset? calibPoint1;

  const ReferenceLayerState({
    this.layer,
    this.isCalibrating = false,
    this.calibPoint1,
  });

  ReferenceLayerState copyWith({
    ReferenceLayer? Function()? layer,
    bool? isCalibrating,
    Offset? Function()? calibPoint1,
  }) =>
      ReferenceLayerState(
        layer: layer != null ? layer() : this.layer,
        isCalibrating: isCalibrating ?? this.isCalibrating,
        calibPoint1: calibPoint1 != null ? calibPoint1() : this.calibPoint1,
      );
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class ReferenceLayerNotifier extends StateNotifier<ReferenceLayerState> {
  ReferenceLayerNotifier() : super(const ReferenceLayerState());

  void setLayer(ReferenceLayer layer) {
    state = state.copyWith(
      layer: () => layer,
      isCalibrating: false,
      calibPoint1: () => null,
    );
  }

  void removeLayer() {
    state = const ReferenceLayerState();
  }

  void updateOpacity(double opacity) {
    final l = state.layer;
    if (l == null) return;
    state = state.copyWith(layer: () => l.copyWith(opacity: opacity));
  }

  void updateScale(double scaleMmPerPx) {
    final l = state.layer;
    if (l == null) return;
    state = state.copyWith(layer: () => l.copyWith(scaleMmPerPx: scaleMmPerPx));
  }

  /// Moves the reference layer by [dx, dy] mm.
  void move(double dx, double dy) {
    final l = state.layer;
    if (l == null) return;
    state = state.copyWith(
      layer: () => l.copyWith(offsetX: l.offsetX + dx, offsetY: l.offsetY + dy),
    );
  }

  /// Sets the absolute mm-space position of the top-left corner.
  void setOffset(double x, double y) {
    final l = state.layer;
    if (l == null) return;
    state = state.copyWith(
      layer: () => l.copyWith(offsetX: x, offsetY: y),
    );
  }

  void toggleLock() {
    final l = state.layer;
    if (l == null) return;
    state = state.copyWith(
      layer: () => l.copyWith(locked: !l.locked),
    );
  }

  // ── Two-point calibration ──────────────────────────────────────────────────

  void startCalibration() {
    state = state.copyWith(
      isCalibrating: true,
      calibPoint1: () => null,
    );
  }

  void cancelCalibration() {
    state = state.copyWith(
      isCalibrating: false,
      calibPoint1: () => null,
    );
  }

  /// Called when the user clicks on the canvas during calibration.
  /// Returns the second point if both points are now set; null on first click.
  Offset? addCalibrationPoint(Offset mmPoint) {
    if (!state.isCalibrating) return null;

    if (state.calibPoint1 == null) {
      // First click — store it.
      state = state.copyWith(calibPoint1: () => mmPoint);
      return null;
    }

    // Second click — return it for the caller to show the distance dialog.
    return mmPoint;
  }

  /// Applies scale calibration once the user has entered the real-world
  /// distance [realDistanceMm] between [p1] and [p2] in mm-space.
  ///
  /// The formula: newScale = D × oldScale / dist(p1, p2)
  /// where dist(p1,p2) is the current mm-space distance (= pixel distance ×
  /// oldScale).  The image is repositioned so that [p1] stays fixed.
  void applyCalibration(Offset p1, Offset p2, double realDistanceMm) {
    if (state.layer == null) return;
    final l = state.layer!;
    final canvasDist = (p2 - p1).distance;
    if (canvasDist < 1.0) return; // degenerate

    final oldScale = l.scaleMmPerPx;
    final newScale = realDistanceMm * oldScale / canvasDist;

    // Keep p1 fixed: newOffsetX = p1.x - (p1.x - offsetX) * (newScale / oldScale)
    final ratio = newScale / oldScale;
    final newOffsetX = p1.dx - (p1.dx - l.offsetX) * ratio;
    final newOffsetY = p1.dy - (p1.dy - l.offsetY) * ratio;

    state = state.copyWith(
      layer: () => l.copyWith(
        scaleMmPerPx: newScale,
        offsetX: newOffsetX,
        offsetY: newOffsetY,
      ),
      isCalibrating: false,
      calibPoint1: () => null,
    );
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final referenceLayerProvider =
    StateNotifierProvider<ReferenceLayerNotifier, ReferenceLayerState>(
  (ref) => ReferenceLayerNotifier(),
);
