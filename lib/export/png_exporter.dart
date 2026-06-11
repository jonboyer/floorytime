import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../canvas/floor_plan_painter.dart';
import '../canvas/sunlight_painter.dart';
import '../canvas/wall_generator.dart';
import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';
import '../theme/floorplan_colors.dart';
import 'exporter_utils.dart';
import 'floor_plan_exporter.dart';

/// Exports a [FloorPlan] as a raster PNG image.
///
/// The floor plan is rendered at [pxPerMm] pixels per millimetre using the
/// same [FloorPlanPainter] used on screen, so the output is pixel-accurate.
/// A white background and the light-mode colour palette are used regardless
/// of the current app theme.
class PngExporter implements FloorPlanExporter {
  const PngExporter({this.pxPerMm = 2.0, this.sunConfig});

  /// Output resolution: pixels per millimetre.
  /// 2.0 px/mm ≈ 190 DPI at 1:25 scale — suitable for A4 print.
  final double pxPerMm;

  /// When non-null the sunlight floor illumination overlay is baked into the export.
  final SunExportConfig? sunConfig;

  @override
  String get mimeType => 'image/png';

  @override
  String get fileExtension => 'png';

  @override
  String get label => 'PNG Image';

  /// Exports using a bare [PictureRecorder] canvas (no font access).
  /// Text will not appear — prefer [exportFromContext] when a [BuildContext]
  /// is available.
  @override
  Future<Uint8List> export(FloorPlan plan) async {
    final floor = plan.activeFloor;
    final config = plan.config;
    final rooms = floor.rooms;
    if (rooms.isEmpty) return Uint8List(0);

    final walls = WallGenerator.generate(floor, config.internalWallThicknessMm, config.externalWallThicknessMm);
    final (left, top, right, bottom) = ExporterUtils.roomBounds(rooms, 480.0);

    final widthPx = ((right - left) * pxPerMm).round();
    final heightPx = ((bottom - top) * pxPerMm).round();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, widthPx.toDouble(), heightPx.toDouble()),
    );

    canvas.drawRect(
      Rect.fromLTWH(0, 0, widthPx.toDouble(), heightPx.toDouble()),
      Paint()..color = Colors.white,
    );

    canvas.scale(pxPerMm, pxPerMm);

    final panOffset = Offset(-left, -top);
    FloorPlanPainter(
      rooms: rooms,
      walls: walls,
      softBoundaries: floor.softBoundaries,
      config: config,
      colors: FloorplanColors.light,
      zoom: 1.0,
      panOffset: panOffset,
      fontScale: FloorPlanPainter.exportFontScale,
      isExport: true,
    ).paint(canvas, Size(widthPx.toDouble(), heightPx.toDouble()));

    final sc = sunConfig;
    if (sc != null) {
      SunlightPainter(
        rooms: rooms,
        walls: walls,
        settings: sc.settings,
        dateTime: sc.dateTime,
        zoom: 1.0,
        panOffset: panOffset,
      ).paint(canvas, Size(widthPx.toDouble(), heightPx.toDouble()));
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(widthPx, heightPx);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return Uint8List(0);
    return byteData.buffer.asUint8List();
  }

  @override
  FloorPlanExporter withSunConfig(SunExportConfig? config) =>
      PngExporter(pxPerMm: pxPerMm, sunConfig: config);

  /// Widget-based export that goes through Flutter's full paint pipeline so
  /// that [TextPainter] has access to loaded fonts.  This is the preferred
  /// export path on all platforms when a [BuildContext] is available.
  ///
  /// Implementation note: the [RepaintBoundary] must sit at layout position
  /// (0, 0) in the overlay so that its [OffsetLayer] has offset (0, 0).
  /// [RepaintBoundary.toImage] builds a scene that includes the layer's own
  /// offset, so a negative-positioned layer would push all content outside
  /// the captured image bounds, yielding a blank PNG.
  ///
  /// Instead we wrap with [Opacity] at a hair above zero (alpha = 1/255 ≈
  /// 0.4 %, computed as `(0.002 × 255).round() = 1`).  [RenderOpacity]
  /// skips painting entirely when alpha == 0, but paints normally for any
  /// non-zero alpha—and [toImage] captures the layer content before opacity
  /// compositing, so the result is fully opaque.  [IgnorePointer] prevents
  /// the barely-visible overlay from intercepting input.
  @override
  Future<Uint8List> exportFromContext(
    FloorPlan plan,
    BuildContext context,
  ) async {
    final floor = plan.activeFloor;
    final config = plan.config;
    final rooms = floor.rooms;
    if (rooms.isEmpty) return Uint8List(0);

    final walls = WallGenerator.generate(floor, config.internalWallThicknessMm, config.externalWallThicknessMm);
    final (left, top, right, bottom) = ExporterUtils.roomBounds(rooms, 480.0);

    // Canvas dimensions in mm (= logical pixels for the widget).
    final widthMm = right - left;
    final heightMm = bottom - top;

    final boundaryKey = GlobalKey();

    // OverflowBox lets the RepaintBoundary exceed screen constraints.
    // Opacity(0.002) → alpha=1 (non-zero) → child IS painted; barely visible.
    // IgnorePointer prevents accidental interaction during the capture frame.
    final overlay = Overlay.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: Opacity(
          opacity: 0.002,
          child: Align(
            alignment: Alignment.topLeft,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: Colors.white,
                  child: SizedBox(
                    width: widthMm,
                    height: heightMm,
                    child: CustomPaint(
                      painter: FloorPlanPainter(
                        rooms: rooms,
                        walls: walls,
                        softBoundaries: floor.softBoundaries,
                        config: config,
                        colors: FloorplanColors.light,
                        zoom: 1.0,
                        panOffset: Offset(-left, -top),
                        fontScale: FloorPlanPainter.exportFontScale,
                        isExport: true,
                      ),
                      foregroundPainter: sunConfig != null
                          ? SunlightPainter(
                              rooms: rooms,
                              walls: walls,
                              settings: sunConfig!.settings,
                              dateTime: sunConfig!.dateTime,
                              zoom: 1.0,
                              panOffset: Offset(-left, -top),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);
    try {
      // One frame is enough: build → layout → paint all happen in a single
      // pipeline flush.  endOfFrame completes after that flush.
      await WidgetsBinding.instance.endOfFrame;

      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return Uint8List(0);

      final image = await boundary.toImage(pixelRatio: pxPerMm);
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return Uint8List(0);
      return byteData.buffer.asUint8List();
    } finally {
      entry.remove();
    }
  }

}
