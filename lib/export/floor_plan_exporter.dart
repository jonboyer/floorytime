import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;

import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';

/// Converts a [FloorPlan] to a specific file format.
///
/// Implement this interface for each format (JSON, PDF, SVG, DXF, …).
/// The storage layer accepts any [FloorPlanExporter] so adding a new format
/// only requires a new implementation — no plumbing changes needed.
///
/// Example usage:
/// ```dart
/// final bytes = await exporter.export(plan);
/// await File('plan.${exporter.fileExtension}').writeAsBytes(bytes);
/// ```
abstract class FloorPlanExporter {
  const FloorPlanExporter();

  /// MIME type of the produced file (e.g. `'application/json'`).
  String get mimeType;

  /// File extension without the leading dot (e.g. `'json'`, `'pdf'`).
  String get fileExtension;

  /// Short human-readable label shown in export dialogs (e.g. `'JSON'`).
  String get label;

  /// Encodes [plan] and returns the raw bytes of the exported file.
  ///
  /// Async to accommodate formats (PDF, SVG) that may involve significant
  /// computation. Simple formats may return `Future.value(...)` directly.
  Future<Uint8List> export(FloorPlan plan);

  /// Exports using Flutter's full rendering pipeline (font access, text labels).
  /// Falls back to [export] for formats that don't need a widget context.
  Future<Uint8List> exportFromContext(FloorPlan plan, BuildContext context) =>
      export(plan);

  /// Returns a copy of this exporter configured to bake [config] into the
  /// output. Exporters that don't support the sun overlay return [this].
  FloorPlanExporter withSunConfig(SunExportConfig? config) => this;
}
