import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';
import 'exporter_utils.dart';
import 'floor_plan_exporter.dart';
import 'png_exporter.dart';

enum PdfExportScale {
  fitA4,
  fitA3,
  scale1to50,
  scale1to100,
}

/// Exports a [FloorPlan] as a PDF document.
///
/// The floor plan is first rendered to a high-resolution PNG via [PngExporter]
/// and then embedded in a PDF page whose size is determined by [exportScale].
class PdfExporter implements FloorPlanExporter {
  const PdfExporter({this.exportScale = PdfExportScale.fitA4, this.sunConfig});

  final PdfExportScale exportScale;

  /// When non-null the sunlight floor illumination overlay is baked into the export.
  final SunExportConfig? sunConfig;

  static const double _pxPerMm = 2.0;

  @override
  String get mimeType => 'application/pdf';

  @override
  String get fileExtension => 'pdf';

  @override
  String get label => 'PDF Document';

  @override
  FloorPlanExporter withSunConfig(SunExportConfig? config) =>
      PdfExporter(exportScale: exportScale, sunConfig: config);

  /// Exports without a [BuildContext] — text labels may be missing.
  /// Prefer [exportFromContext] when a [BuildContext] is available.
  @override
  Future<Uint8List> export(FloorPlan plan) async {
    final png = PngExporter(pxPerMm: _pxPerMm, sunConfig: sunConfig);
    final pngBytes = await png.export(plan);
    return _buildPdf(plan, pngBytes);
  }

  /// Exports using Flutter's full paint pipeline so room labels render
  /// correctly.
  @override
  Future<Uint8List> exportFromContext(
    FloorPlan plan,
    BuildContext context,
  ) async {
    final png = PngExporter(pxPerMm: _pxPerMm, sunConfig: sunConfig);
    final pngBytes = await png.exportFromContext(plan, context);
    return _buildPdf(plan, pngBytes);
  }

  Future<Uint8List> _buildPdf(FloorPlan plan, Uint8List pngBytes) async {
    if (pngBytes.isEmpty) return Uint8List(0);

    final rooms = plan.activeFloor.rooms;
    if (rooms.isEmpty) return Uint8List(0);
    final (left, top, right, bottom) = ExporterUtils.roomBounds(rooms, 480.0);
    final widthMm = right - left;
    final heightMm = bottom - top;

    final (:format, :margin) = _layout(widthMm, heightMm);

    final pdf = pw.Document();
    final image = pw.MemoryImage(pngBytes);

    pdf.addPage(
      pw.Page(
        pageFormat: format,
        margin: margin,
        build: (_) => pw.Image(image, fit: pw.BoxFit.contain),
      ),
    );

    return pdf.save();
  }

  ({PdfPageFormat format, pw.EdgeInsets margin}) _layout(
    double widthMm,
    double heightMm,
  ) {
    const mmToPt = 72.0 / 25.4;
    const printMargin = 28.0; // ~10 mm, suitable for A4/A3 print
    const bleedMargin = 8.0;  // ~3 mm edge gap for scale-sized pages

    switch (exportScale) {
      case PdfExportScale.fitA4:
        final fmt = widthMm > heightMm
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
        return (format: fmt, margin: const pw.EdgeInsets.all(printMargin));

      case PdfExportScale.fitA3:
        final fmt = widthMm > heightMm
            ? PdfPageFormat.a3.landscape
            : PdfPageFormat.a3;
        return (format: fmt, margin: const pw.EdgeInsets.all(printMargin));

      case PdfExportScale.scale1to50:
        final w = widthMm / 50 * mmToPt + bleedMargin * 2;
        final h = heightMm / 50 * mmToPt + bleedMargin * 2;
        return (
          format: PdfPageFormat(w, h, marginAll: 0),
          margin: const pw.EdgeInsets.all(bleedMargin),
        );

      case PdfExportScale.scale1to100:
        final w = widthMm / 100 * mmToPt + bleedMargin * 2;
        final h = heightMm / 100 * mmToPt + bleedMargin * 2;
        return (
          format: PdfPageFormat(w, h, marginAll: 0),
          margin: const pw.EdgeInsets.all(bleedMargin),
        );
    }
  }

}
