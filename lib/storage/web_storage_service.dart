import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../export/json_exporter.dart';
import '../models/floor_plan.dart';
import 'storage_service.dart';

StorageService createStorageService() => WebStorageService();

/// Web implementation: uses file_picker for Open and a hidden <a> tag for Save.
///
/// On web there is no writable file path; "save to path" re-triggers a
/// download using the same filename so the browser saves it to Downloads.
class WebStorageService implements StorageService {
  @override
  Future<({FloorPlan plan, String path})?> load() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Open floor plan',
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    if (file.bytes == null) return null;

    final content = utf8.decode(file.bytes!);
    final plan = FloorPlan.fromJson(
      jsonDecode(content) as Map<String, dynamic>,
    );
    return (plan: plan, path: file.name);
  }

  @override
  Future<String?> saveToPath(FloorPlan plan, String path) =>
      _triggerDownload(plan, path);

  @override
  Future<String?> saveAs(FloorPlan plan) =>
      _triggerDownload(plan, '${plan.name}.json');

  static const _exporter = JsonExporter();

  Future<String?> _triggerDownload(FloorPlan plan, String filename) async {
    final bytes = await _exporter.export(plan);
    final blob = html.Blob([bytes], _exporter.mimeType);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', filename)
      ..click();
    html.Url.revokeObjectUrl(url);
    return filename;
  }

  @override
  Future<String?> exportBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    final blob = html.Blob([bytes], mimeType);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', filename)
      ..click();
    html.Url.revokeObjectUrl(url);
    return filename;
  }
}
