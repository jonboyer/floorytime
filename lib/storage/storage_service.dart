import 'dart:typed_data';

import '../models/floor_plan.dart';

/// Abstracts file I/O so the same code path works on desktop (dart:io) and
/// web (dart:html download trigger).
abstract class StorageService {
  /// Opens a platform file picker and loads a [FloorPlan] from the chosen
  /// `.json` file. Returns null if the user cancelled.
  Future<({FloorPlan plan, String path})?> load();

  /// Writes [plan] to [path] without showing a picker (silent save).
  /// Returns the path on success, null on failure.
  Future<String?> saveToPath(FloorPlan plan, String path);

  /// Opens a Save As dialog and writes [plan] to the chosen file.
  /// Returns the saved path on success, null if the user cancelled.
  Future<String?> saveAs(FloorPlan plan);

  /// Saves raw [bytes] as [filename] (e.g. `'plan.png'`) with [mimeType].
  ///
  /// On desktop this opens a Save As picker pre-filled with [filename].
  /// On web this triggers a browser download.
  /// Returns the saved path / filename on success, null on failure or cancel.
  Future<String?> exportBytes(Uint8List bytes, String filename, String mimeType);
}
