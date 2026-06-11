import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;

import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';
import 'floor_plan_exporter.dart';

/// Exports a [FloorPlan] as pretty-printed JSON (UTF-8).
///
/// This is the primary save format.  The same bytes are used by both the
/// desktop (dart:io write) and web (browser download) storage backends.
class JsonExporter implements FloorPlanExporter {
  const JsonExporter();

  @override
  String get mimeType => 'application/json';

  @override
  String get fileExtension => 'json';

  @override
  String get label => 'JSON';

  @override
  Future<Uint8List> export(FloorPlan plan) {
    final json = const JsonEncoder.withIndent('  ').convert(plan.toJson());
    return Future.value(Uint8List.fromList(utf8.encode(json)));
  }

  @override
  Future<Uint8List> exportFromContext(FloorPlan plan, BuildContext context) =>
      export(plan);

  @override
  FloorPlanExporter withSunConfig(SunExportConfig? config) => this;
}
