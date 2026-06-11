import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../export/json_exporter.dart';
import '../models/floor_plan.dart';
import 'storage_service.dart';

StorageService createStorageService() => FileStorageService();

/// Desktop (Windows / macOS / Linux) implementation backed by dart:io.
class FileStorageService implements StorageService {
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
    final String content;
    if (file.bytes != null) {
      content = utf8.decode(file.bytes!);
    } else if (file.path != null) {
      content = await File(file.path!).readAsString();
    } else {
      return null;
    }

    final plan = FloorPlan.fromJson(
      jsonDecode(content) as Map<String, dynamic>,
    );
    return (plan: plan, path: file.path ?? file.name);
  }

  static const _exporter = JsonExporter();

  @override
  Future<String?> saveToPath(FloorPlan plan, String path) async {
    final bytes = await _exporter.export(plan);
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  @override
  Future<String?> saveAs(FloorPlan plan) async {
    final picked = await FilePicker.platform.saveFile(
      dialogTitle: 'Save floor plan',
      fileName: '${plan.name}.json',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null) return null;
    final path = picked.endsWith('.json') ? picked : '$picked.json';
    return saveToPath(plan, path);
  }

  @override
  Future<String?> exportBytes(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
    // Pass only the stem (no extension) as the suggested filename. The
    // allowedExtensions filter tells Windows which extension to add, and
    // the stem-only name avoids double-extension issues (.png.png) that
    // occur when the user accepts a pre-filled name like 'Untitled Plan.png'.
    final stem = (ext.isNotEmpty && filename.toLowerCase().endsWith('.$ext'))
        ? filename.substring(0, filename.length - ext.length - 1)
        : filename;
    final picked = await FilePicker.platform.saveFile(
      dialogTitle: 'Export floor plan',
      fileName: stem,
      type: ext.isNotEmpty ? FileType.custom : FileType.any,
      allowedExtensions: ext.isNotEmpty ? [ext] : null,
    );
    if (picked == null) return null;
    // Always ensure the returned path ends with the correct extension.
    // Use case-insensitive comparison so '.PNG' from Windows is recognised.
    final path = (ext.isNotEmpty && !picked.toLowerCase().endsWith('.$ext'))
        ? '$picked.$ext'
        : picked;
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }
}
