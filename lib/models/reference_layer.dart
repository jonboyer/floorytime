import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// A reference image layer (PDF page or raster image) rendered behind the
/// floor plan to use as a tracing guide.
@immutable
class ReferenceLayer {
  /// The decoded image to render.
  final ui.Image image;

  /// Position of the image's top-left corner in mm-space.
  final double offsetX;
  final double offsetY;

  /// Scale: how many millimetres one pixel in [image] represents.
  ///
  /// Default: drawing scale 1:100 scanned at 150 DPI
  ///   = 100 × 25.4 mm/inch ÷ 150 px/inch ≈ 16.93 mm/px.
  final double scaleMmPerPx;

  /// Opacity in [0, 1].
  final double opacity;

  /// When true the image cannot be dragged on the canvas.
  final bool locked;

  const ReferenceLayer({
    required this.image,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.scaleMmPerPx = 100 * 25.4 / 150,
    this.opacity = 0.5,
    this.locked = false,
  });

  double get widthMm => image.width * scaleMmPerPx;
  double get heightMm => image.height * scaleMmPerPx;

  ReferenceLayer copyWith({
    ui.Image? image,
    double? offsetX,
    double? offsetY,
    double? scaleMmPerPx,
    double? opacity,
    bool? locked,
  }) =>
      ReferenceLayer(
        image: image ?? this.image,
        offsetX: offsetX ?? this.offsetX,
        offsetY: offsetY ?? this.offsetY,
        scaleMmPerPx: scaleMmPerPx ?? this.scaleMmPerPx,
        opacity: opacity ?? this.opacity,
        locked: locked ?? this.locked,
      );
}
