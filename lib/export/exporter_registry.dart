import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'floor_plan_exporter.dart';
import 'json_exporter.dart';
import 'pdf_exporter.dart';
import 'png_exporter.dart';
import 'svg_exporter.dart';

/// Centralised registry of every export format in the application.
///
/// **Adding a new format** requires two steps:
/// 1. Create a class that implements [FloorPlanExporter].
/// 2. Call [register] with an instance — either in [ExporterRegistry.create]
///    for built-ins, or externally before the provider is first read for plugins.
///
/// Any future export dialog or storage layer derives its format list from
/// [exporters] — no further edits are needed.
class ExporterRegistry {
  ExporterRegistry();

  final List<FloorPlanExporter> _exporters = [];

  /// All currently registered exporters, in registration order.
  List<FloorPlanExporter> get exporters => List.unmodifiable(_exporters);

  /// Adds [exporter] to the registry.
  ///
  /// Asserts (debug mode) that no other exporter is already registered for the
  /// same [FloorPlanExporter.fileExtension], preventing accidental duplicates.
  void register(FloorPlanExporter exporter) {
    assert(
      !_exporters.any((e) => e.fileExtension == exporter.fileExtension),
      'An exporter for .${exporter.fileExtension} is already registered.',
    );
    _exporters.add(exporter);
  }

  /// Returns the exporter for [fileExtension] (without leading dot),
  /// or null if none is registered.
  FloorPlanExporter? exporterFor(String fileExtension) {
    for (final e in _exporters) {
      if (e.fileExtension == fileExtension) return e;
    }
    return null;
  }

  /// Creates the registry pre-populated with all built-in exporters.
  factory ExporterRegistry.create() {
    final registry = ExporterRegistry();
    registry.register(const JsonExporter());
    registry.register(const PngExporter());
    registry.register(const SvgExporter());
    registry.register(const PdfExporter());
    // registry.register(const DxfExporter());
    return registry;
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

/// Single registry instance for the application lifetime.
final exporterRegistryProvider = Provider<ExporterRegistry>(
  (_) => ExporterRegistry.create(),
);
