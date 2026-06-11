import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/reference_layer.dart';
import '../../state/canvas_state_provider.dart';
import '../../state/history_provider.dart';
import '../../state/layers_panel_provider.dart';
import '../../state/properties_panel_provider.dart';
import '../../state/reference_layer_provider.dart';
import '../../state/save_state_provider.dart';
import '../../state/floor_plan_provider.dart';
import '../../state/sun_sim_provider.dart';
import '../../storage/reference_image_loader.dart';
import '../../storage/storage_actions.dart';

/// Thin horizontal bar directly below the AppBar housing file-management
/// actions (New, Open, Save).  Styled to blend with the app's surface while
/// being visually distinct from the canvas toolbar.
class FileToolbar extends ConsumerWidget {
  const FileToolbar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDirty = ref.watch(saveStateProvider.select((s) => s.isDirty));
    final history = ref.watch(historyProvider);
    final theme = Theme.of(context);

    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          _FileButton(
            icon: Icons.note_add_outlined,
            label: 'New',
            tooltip: 'New plan',
            onPressed: () => StorageActions.newPlan(context, ref),
          ),
          _FileButton(
            icon: Icons.folder_open_outlined,
            label: 'Open',
            tooltip: 'Open  (Ctrl+O)',
            onPressed: () => StorageActions.openPlan(context, ref),
          ),
          _FileButton(
            icon: Icons.save_outlined,
            label: 'Save',
            tooltip: isDirty ? 'Save  (Ctrl+S)' : 'Plan saved — no changes to save',
            onPressed: () => StorageActions.save(context, ref),
            // Dim when the plan is clean — still tappable but visually quiet.
            dimmed: !isDirty,
          ),
          _FileButton(
            icon: Icons.save_as_outlined,
            label: 'Save As',
            tooltip: 'Save As…',
            onPressed: () => StorageActions.saveAs(context, ref),
          ),
          _FileButton(
            icon: Icons.ios_share_outlined,
            label: 'Export',
            tooltip: 'Export as PNG or SVG',
            onPressed: () => StorageActions.export(context, ref),
          ),
          const SizedBox(width: 4),
          _FileButton(
            icon: Icons.undo,
            label: 'Undo',
            tooltip: history.canUndo
                ? 'Undo: ${history.undoDescription}  (Ctrl+Z)'
                : 'Nothing to undo  (Ctrl+Z)',
            onPressed: history.canUndo
                ? () => ref.read(floorPlanProvider.notifier).undo()
                : () {},
            dimmed: !history.canUndo,
          ),
          _FileButton(
            icon: Icons.redo,
            label: 'Redo',
            tooltip: history.canRedo
                ? 'Redo: ${history.redoDescription}  (Ctrl+Y)'
                : 'Nothing to redo  (Ctrl+Y)',
            onPressed: history.canRedo
                ? () => ref.read(floorPlanProvider.notifier).redo()
                : () {},
            dimmed: !history.canRedo,
          ),
          const SizedBox(width: 4),
          _ReferenceButton(),
          const Spacer(),
          _SunToggleButton(),
          const SizedBox(width: 4),
          _PropertiesToggleButton(),
          const SizedBox(width: 4),
          // Layers panel toggle — right-aligned, visually separated.
          _LayersToggleButton(),
        ],
      ),
    );
  }
}

class _ReferenceButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasRef = ref.watch(referenceLayerProvider.select((s) => s.layer != null));
    return _FileButton(
      icon: Icons.image_outlined,
      label: 'Reference',
      tooltip: hasRef ? 'Replace reference image' : 'Load reference image (PDF or raster)',
      onPressed: () async {
        final image = await ReferenceImageLoader.pickAndLoad();
        if (image == null) return;

        final prev = ref.read(referenceLayerProvider).layer;
        if (prev != null) {
          // Replacing — keep current position/scale/opacity so the user
          // doesn't lose their calibration.
          ref.read(referenceLayerProvider.notifier).setLayer(
            ReferenceLayer(
              image: image,
              offsetX: prev.offsetX,
              offsetY: prev.offsetY,
              opacity: prev.opacity,
              scaleMmPerPx: prev.scaleMmPerPx,
            ),
          );
        } else {
          // First load — center in the current viewport and scale to fill
          // ~85 % of the estimated viewport width so it is immediately visible
          // with equal space to pan in every direction.
          final cs = ref.read(canvasStateProvider);
          const approxViewportW = 900.0;
          const approxViewportH = 600.0;
          final scaleMmPerPx =
              (approxViewportW * 0.85) / (cs.zoom * image.width);
          final imgWidthMm = image.width * scaleMmPerPx;
          final imgHeightMm = image.height * scaleMmPerPx;
          // Centre of viewport in mm-space.
          final viewCx = (approxViewportW / 2 - cs.panOffset.dx) / cs.zoom;
          final viewCy = (approxViewportH / 2 - cs.panOffset.dy) / cs.zoom;
          ref.read(referenceLayerProvider.notifier).setLayer(
            ReferenceLayer(
              image: image,
              offsetX: viewCx - imgWidthMm / 2,
              offsetY: viewCy - imgHeightMm / 2,
              scaleMmPerPx: scaleMmPerPx,
              opacity: 0.5,
            ),
          );
        }
      },
    );
  }
}

class _SunToggleButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(sunSimProvider.select((s) => s.isActive));
    final theme = Theme.of(context);

    final color = active
        ? const Color(0xFFFFB300)
        : theme.colorScheme.onSurfaceVariant;
    final bg = active
        ? const Color(0xFFFFB300).withValues(alpha: 0.15)
        : Colors.transparent;

    return Tooltip(
      message: active ? 'Hide sunlight simulation' : 'Show sunlight simulation',
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: () => ref.read(sunSimProvider.notifier).toggle(),
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wb_sunny_outlined, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                'Sun',
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LayersToggleButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(layersPanelVisibleProvider);
    final theme = Theme.of(context);

    final color = visible
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final bg = visible
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
        : Colors.transparent;

    return Tooltip(
      message: visible ? 'Hide room list' : 'Show room list',
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: () => ref
            .read(layersPanelVisibleProvider.notifier)
            .state = !visible,
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.layers_outlined, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                'Rooms',
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PropertiesToggleButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(propertiesPanelVisibleProvider);
    final theme = Theme.of(context);

    final color = visible
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final bg = visible
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
        : Colors.transparent;

    return Tooltip(
      message: visible ? 'Hide properties panel' : 'Show properties panel',
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: () => ref
            .read(propertiesPanelVisibleProvider.notifier)
            .state = !visible,
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tune_outlined, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                'Properties',
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;
  final bool dimmed;

  const _FileButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.dimmed = false,
  });

  @override
  State<_FileButton> createState() => _FileButtonState();
}

class _FileButtonState extends State<_FileButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final baseColor = widget.dimmed
        ? theme.colorScheme.onSurface.withValues(alpha: 0.38)
        : theme.colorScheme.onSurfaceVariant;
    final color = _hovered && !widget.dimmed
        ? theme.colorScheme.onSurface
        : baseColor;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: _hovered && !widget.dimmed
                  ? theme.colorScheme.onSurface.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 15, color: color),
                const SizedBox(width: 5),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
