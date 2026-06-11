import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../export/exporter_registry.dart';
import '../export/floor_plan_exporter.dart';
import '../export/pdf_exporter.dart' show PdfExportScale, PdfExporter;
import '../export/png_exporter.dart';
import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';
import '../state/canvas_state_provider.dart';
import '../state/floor_plan_provider.dart';
import '../state/save_state_provider.dart';
import '../state/sun_sim_provider.dart';
import 'storage_provider.dart';

/// Stateless helpers for New / Open / Save actions.  Both the toolbar and the
/// keyboard handler delegate here so the logic lives in one place.
abstract final class StorageActions {
  /// Starts a new blank plan. Shows a confirmation if there are unsaved changes.
  static Future<void> newPlan(BuildContext context, WidgetRef ref) async {
    if (!await _confirmIfDirty(context, ref)) return;
    ref.read(floorPlanProvider.notifier).load(FloorPlan());
    ref.read(saveStateProvider.notifier).reset();
    ref.read(canvasStateProvider.notifier).select(null);
  }

  /// Opens a file-picker dialog and loads the chosen plan.
  static Future<void> openPlan(BuildContext context, WidgetRef ref) async {
    if (!await _confirmIfDirty(context, ref)) return;
    final storage = ref.read(storageServiceProvider);

    // Show progress dialog while loading (avoids frozen-UI feel on large files).
    if (!context.mounted) return;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Opening…'),
            ],
          ),
        ),
      ),
    ));

    final ({FloorPlan plan, String path})? result;
    try {
      result = await storage.load();
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        _showError(context, 'Could not open file', e);
      }
      return;
    }
    if (context.mounted) Navigator.of(context).pop();

    if (result == null) return;
    ref.read(floorPlanProvider.notifier).load(result.plan);
    ref.read(saveStateProvider.notifier).markSaved(result.path);
    ref.read(canvasStateProvider.notifier).select(null);
  }

  /// Saves to the last-used path silently; falls back to Save As on first save.
  static Future<void> save(BuildContext context, WidgetRef ref) async {
    final saveState = ref.read(saveStateProvider);
    final plan = ref.read(floorPlanProvider);
    final storage = ref.read(storageServiceProvider);

    final String? savedPath;
    try {
      if (saveState.lastSavedPath != null) {
        savedPath = await storage.saveToPath(plan, saveState.lastSavedPath!);
      } else {
        savedPath = await storage.saveAs(plan);
      }
    } catch (e) {
      if (context.mounted) _showError(context, 'Save failed', e);
      return;
    }

    if (savedPath != null) {
      ref.read(saveStateProvider.notifier).markSaved(savedPath);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Saved'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
              width: 120,
            ),
          );
      }
    }
  }

  /// Always shows the Save As dialog.
  static Future<void> saveAs(BuildContext context, WidgetRef ref) async {
    final plan = ref.read(floorPlanProvider);
    final storage = ref.read(storageServiceProvider);
    final String? savedPath;
    try {
      savedPath = await storage.saveAs(plan);
    } catch (e) {
      if (context.mounted) _showError(context, 'Save failed', e);
      return;
    }
    if (savedPath != null) {
      ref.read(saveStateProvider.notifier).markSaved(savedPath);
    }
  }

  /// Opens a format-picker dialog, exports the plan, and triggers a download /
  /// Save As dialog for the chosen format.
  static Future<void> export(BuildContext context, WidgetRef ref) async {
    final registry = ref.read(exporterRegistryProvider);
    // Filter out the JSON exporter — JSON is handled by Save / Save As.
    final exporters = registry.exporters
        .where((e) => e.fileExtension != 'json')
        .toList();
    if (exporters.isEmpty) return;

    if (!context.mounted) return;
    final exporter = await showDialog<FloorPlanExporter>(
      context: context,
      builder: (ctx) => _ExportFormatDialog(exporters: exporters),
    );
    if (exporter == null) return;

    final plan = ref.read(floorPlanProvider);

    // Bake sun overlay into the export when simulation is active.
    final sunState = ref.read(sunSimProvider);
    final SunExportConfig? sunConfig = sunState.isActive
        ? SunExportConfig(
            settings: plan.sunSimSettings,
            dateTime: sunState.dateTime,
          )
        : null;

    // Show a progress dialog immediately so the user knows work is happening.
    if (!context.mounted) return;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Exporting…'),
            ],
          ),
        ),
      ),
    ));

    final Uint8List bytes;
    final configured = exporter.withSunConfig(sunConfig);
    try {
      bytes = context.mounted
          ? await configured.exportFromContext(plan, context)
          : await configured.export(plan);
    } finally {
      if (context.mounted) Navigator.of(context).pop();
    }
    if (bytes.isEmpty) return;

    final filename = '${plan.name}.${exporter.fileExtension}';
    final storage = ref.read(storageServiceProvider);
    final String? result;
    try {
      result = await storage.exportBytes(bytes, filename, exporter.mimeType);
    } catch (e) {
      if (context.mounted) _showError(context, 'Export failed', e);
      return;
    }

    if (result != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Exported as ${exporter.label}'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            width: 220,
          ),
        );
    }
  }

  // ── Internal ────────────────────────────────────────────────────────────────

  static void _showError(BuildContext context, String title, Object error) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$title: $error'),
          duration: const Duration(seconds: 6),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
  }

  /// Returns true if we may proceed (not dirty, or user confirmed discard).
  static Future<bool> _confirmIfDirty(
      BuildContext context, WidgetRef ref) async {
    final isDirty = ref.read(saveStateProvider).isDirty;
    if (!isDirty) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text(
            'You have unsaved changes. Discard them and continue?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}

// ── Export format picker ───────────────────────────────────────────────────────

class _ExportFormatDialog extends StatelessWidget {
  final List<FloorPlanExporter> exporters;

  const _ExportFormatDialog({required this.exporters});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Export as…'),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: exporters
              .map(
                (e) => ListTile(
                  leading: Icon(_iconFor(e.fileExtension)),
                  title: Text(e.label),
                  subtitle: Text('.${e.fileExtension}'),
                  onTap: () => _onTap(context, e),
                ),
              )
              .toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Future<void> _onTap(BuildContext context, FloorPlanExporter e) async {
    switch (e.fileExtension) {
      case 'png':
        final pxPerMm = await showDialog<double>(
          context: context,
          builder: (_) => const _PngResolutionDialog(),
        );
        if (pxPerMm == null) return;
        if (context.mounted) {
          Navigator.of(context).pop(PngExporter(pxPerMm: pxPerMm));
        }
      case 'pdf':
        final scale = await showDialog<PdfExportScale>(
          context: context,
          builder: (_) => const _PdfScaleDialog(),
        );
        if (scale == null) return;
        if (context.mounted) {
          Navigator.of(context).pop(PdfExporter(exportScale: scale));
        }
      default:
        Navigator.of(context).pop(e);
    }
  }

  static IconData _iconFor(String ext) => switch (ext) {
        'png' => Icons.image_outlined,
        'svg' => Icons.architecture,
        'pdf' => Icons.picture_as_pdf_outlined,
        _ => Icons.insert_drive_file_outlined,
      };
}

// ── PNG resolution picker ──────────────────────────────────────────────────────

class _PngResolutionDialog extends StatelessWidget {
  const _PngResolutionDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('PNG resolution'),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Screen quality'),
              subtitle: const Text('1× — faster export, smaller file'),
              onTap: () => Navigator.of(context).pop(1.0),
            ),
            ListTile(
              title: const Text('Print quality'),
              subtitle: const Text('2× — slower export, larger file'),
              onTap: () => Navigator.of(context).pop(2.0),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

// ── PDF scale picker ───────────────────────────────────────────────────────────

class _PdfScaleDialog extends StatelessWidget {
  const _PdfScaleDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('PDF page size'),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Fit to A4'),
              subtitle: const Text('Portrait or landscape — standard printing'),
              onTap: () => Navigator.of(context).pop(PdfExportScale.fitA4),
            ),
            ListTile(
              title: const Text('Fit to A3'),
              subtitle: const Text('Portrait or landscape — larger print'),
              onTap: () => Navigator.of(context).pop(PdfExportScale.fitA3),
            ),
            ListTile(
              title: const Text('Scale 1:50'),
              subtitle: const Text('Exact scale — custom page size'),
              onTap: () => Navigator.of(context).pop(PdfExportScale.scale1to50),
            ),
            ListTile(
              title: const Text('Scale 1:100'),
              subtitle: const Text('Exact scale — custom page size'),
              onTap: () => Navigator.of(context).pop(PdfExportScale.scale1to100),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
