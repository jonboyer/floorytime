import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:pdfx/pdfx.dart';

/// Loads a PDF page or raster image from the user's file system and returns a
/// decoded [ui.Image], or null if the user cancelled or loading failed.
abstract final class ReferenceImageLoader {
  /// DPI used when rasterising a PDF page.  150 DPI is a good balance between
  /// render quality and memory footprint for A1/A0 architectural drawings.
  static const double _renderDpi = 150.0;

  /// Opens a file picker and loads the chosen file as a [ui.Image].
  ///
  /// Supported types: pdf, png, jpg/jpeg, gif, bmp, webp.
  /// Returns null if the user cancels or the file cannot be decoded.
  static Future<ui.Image?> pickAndLoad() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    if (file.bytes == null) return null;

    final ext = (file.extension ?? '').toLowerCase();
    try {
      if (ext == 'pdf') {
        return await _loadPdf(file.bytes!);
      } else {
        return await _loadRaster(file.bytes!);
      }
    } catch (_) {
      return null;
    }
  }

  // ── PDF ───────────────────────────────────────────────────────────────────

  static Future<ui.Image?> _loadPdf(Uint8List bytes) async {
    final doc = await PdfDocument.openData(bytes);
    try {
      final page = await doc.getPage(1);
      try {
        // PDF points are 1/72 inch; scale to reach _renderDpi.
        final scale = _renderDpi / 72.0;
        final pdfImg = await page.render(
          width: page.width * scale,
          height: page.height * scale,
          format: PdfPageImageFormat.png,
          backgroundColor: '#FFFFFF',
        );
        if (pdfImg == null) return null;
        return await _loadRaster(pdfImg.bytes);
      } finally {
        await page.close();
      }
    } finally {
      await doc.close();
    }
  }

  // ── Raster (PNG / JPEG / …) ───────────────────────────────────────────────

  static Future<ui.Image?> _loadRaster(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }
}
