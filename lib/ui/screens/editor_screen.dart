import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../canvas/compass_rose.dart';
import '../../canvas/floor_plan_canvas.dart';
import '../../canvas/tool_registry.dart';
import '../../models/enums.dart';
import '../../utils/list_extensions.dart';
import '../../commands/rename_plan_command.dart';
import '../../commands/update_config_command.dart';
import '../../config/config_provider.dart';
import '../../models/room.dart';
import '../../state/canvas_state_provider.dart';
import '../../state/derived_floor_provider.dart';
import '../../state/floor_plan_provider.dart';
import '../../state/history_provider.dart';
import '../../state/layers_panel_provider.dart';
import '../../state/properties_panel_provider.dart';
import '../../state/save_state_provider.dart';
import '../../state/sun_sim_provider.dart';
import '../../state/theme_provider.dart';
import '../dialogs/config_dialog.dart';
import '../panels/layers_panel.dart';
import '../panels/properties_panel.dart';
import '../panels/sun_sim_panel.dart';
import '../toolbar/file_toolbar.dart';
import '../toolbar/toolbar_widget.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  final _canvasKey = GlobalKey();

  /// Returns the canvas render box size, falling back to 800×600 before first
  /// layout.
  Size get _canvasSize {
    final ctx = _canvasKey.currentContext;
    if (ctx == null) return const Size(800, 600);
    return (ctx.findRenderObject()! as RenderBox).size;
  }

  Future<void> _renamePlan() async {
    final current = ref.read(floorPlanProvider).name;
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename plan'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Plan name'),
          onSubmitted: (_) => Navigator.of(ctx).pop(controller.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted) return;
    if (result != null && result.trim().isNotEmpty && result.trim() != current) {
      ref.read(floorPlanProvider.notifier).execute(
            RenamePlanCommand(newName: result.trim()),
          );
    }
  }

  void _showShortcutsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keyboard shortcuts'),
        content: const SingleChildScrollView(
          child: _ShortcutsTable(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openSettings() async {
    final current = ref.read(configProvider);
    final updated = await showConfigDialog(context, current);
    if (!mounted || updated == null) return;
    ref.read(floorPlanProvider.notifier).execute(UpdateConfigCommand(updated));
  }

  /// Zooms to [rooms] with [paddingPx] of margin.
  void _fitRooms(List<Room> rooms, {double paddingPx = 80}) {
    ref.read(canvasStateProvider.notifier).fitToScreen(
          rooms,
          _canvasSize,
          paddingPx: paddingPx,
        );
  }

  /// Context-aware fit: zooms to the selected room(s) if any rooms are
  /// selected, otherwise fits all rooms on the floor.
  void _fitOrZoomToSelection() {
    final selection = ref.read(canvasStateProvider).selection;
    final allRooms = ref.read(derivedFloorProvider).floor.rooms;

    switch (selection) {
      case RoomSelection(:final roomId):
        final room = allRooms.byId(roomId);
        if (room != null) {
          _fitRooms([room], paddingPx: 120);
          return;
        }
      case MultiRoomSelection(:final roomIds):
        final rooms = allRooms.where((r) => roomIds.contains(r.id)).toList();
        if (rooms.isNotEmpty) {
          _fitRooms(rooms, paddingPx: 120);
          return;
        }
      default:
        break;
    }
    // No room selection — fit everything.
    _fitRooms(allRooms);
  }

  @override
  Widget build(BuildContext context) {
    final planName = ref.watch(
      floorPlanProvider.select((p) => p.name),
    );
    final isDirty = ref.watch(saveStateProvider.select((s) => s.isDirty));
    final history = ref.watch(historyProvider);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final selection = ref.watch(canvasStateProvider.select((s) => s.selection));
    final layersPanelVisible = ref.watch(layersPanelVisibleProvider);
    final propertiesPanelVisible = ref.watch(propertiesPanelVisibleProvider);
    final sunSimActive = ref.watch(sunSimProvider.select((s) => s.isActive));

    final undoTooltip = history.undoDescription != null
        ? 'Undo: ${history.undoDescription}  ·  ${history.undoCount} step${history.undoCount == 1 ? '' : 's'}  (Ctrl+Z)'
        : 'Nothing to undo';
    final redoTooltip = history.redoDescription != null
        ? 'Redo: ${history.redoDescription}  ·  ${history.redoCount} step${history.redoCount == 1 ? '' : 's'} ahead  (Ctrl+Y)'
        : 'Nothing to redo';

    // Button changes appearance when rooms are selected.
    final hasRoomSelection = selection is RoomSelection ||
        selection is MultiRoomSelection;
    final fitIcon = hasRoomSelection
        ? Icons.center_focus_strong_outlined
        : Icons.fit_screen_outlined;
    final fitTooltip = hasRoomSelection
        ? 'Zoom to selection  (Home)'
        : 'Fit to screen  (Home)';

    return Scaffold(
      appBar: AppBar(
        title: Tooltip(
          message: 'Tap to rename',
          child: InkWell(
            onTap: _renamePlan,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isDirty)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        '•',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontSize: 18,
                          height: 1,
                        ),
                      ),
                    ),
                  Text(
                    planName,
                    style: isDirty
                        ? const TextStyle(fontWeight: FontWeight.w600)
                        : null,
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit_outlined, size: 14),
                ],
              ),
            ),
          ),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: Icon(fitIcon),
            tooltip: fitTooltip,
            onPressed: _fitOrZoomToSelection,
          ),
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: undoTooltip,
            onPressed: history.canUndo
                ? () => ref.read(floorPlanProvider.notifier).undo()
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo),
            tooltip: redoTooltip,
            onPressed: history.canRedo
                ? () => ref.read(floorPlanProvider.notifier).redo()
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'Keyboard shortcuts  (?)',
            onPressed: () => _showShortcutsDialog(context),
          ),
          IconButton(
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
            tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          const FileToolbar(),
          Expanded(
            child: Row(
              children: [
                const ToolbarWidget(),
                if (layersPanelVisible) const LayersPanel(),
                Expanded(
                  child: Stack(
                    children: [
                      FloorPlanCanvas(key: _canvasKey),
                      if (sunSimActive)
                        const Positioned(
                          left: 16,
                          bottom: 68,
                          child: CompassRose(),
                        ),
                    ],
                  ),
                ),
                if (sunSimActive) const SunSimPanel(),
                if (propertiesPanelVisible) const PropertiesPanel(),
              ],
            ),
          ),
          _StatusBar(
            onZoomIn: () => ref.read(canvasStateProvider.notifier).zoom(
                  1.25,
                  Offset(_canvasSize.width / 2, _canvasSize.height / 2),
                ),
            onZoomOut: () => ref.read(canvasStateProvider.notifier).zoom(
                  1.0 / 1.25,
                  Offset(_canvasSize.width / 2, _canvasSize.height / 2),
                ),
          ),
        ],
      ),
    );
  }

}

// ─── Status bar ───────────────────────────────────────────────────────────────

class _StatusBar extends ConsumerWidget {
  const _StatusBar({required this.onZoomIn, required this.onZoomOut});

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  static String _toolLabel(ToolMode tool, ToolRegistry registry) {
    final reg = registry.registrations.where((r) => r.mode == tool).firstOrNull;
    if (reg == null) return '';
    // Strip the shortcut hint (e.g. "Draw Room  (R)" → "Draw Room").
    final raw = reg.tooltip;
    final parenIdx = raw.indexOf('  (');
    return parenIdx >= 0 ? raw.substring(0, parenIdx) : raw;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zoom = ref.watch(canvasStateProvider.select((s) => s.zoom));
    final cursor = ref.watch(cursorMmProvider);
    final snapActive = ref.watch(snapActiveProvider);
    final snapEnabled = ref.watch(snapEnabledProvider);
    final totalMm2 =
        ref.watch(derivedFloorProvider.select((d) => d.totalFloorAreaMm2));
    final currentTool = ref.watch(canvasStateProvider.select((s) => s.currentTool));
    final registry = ref.read(toolRegistryProvider);
    final toolLabel = _toolLabel(currentTool, registry);

    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final dividerColor = theme.colorScheme.outlineVariant;

    final zoomPct = (zoom * 100).round();
    final totalM2 = totalMm2 / 1e6;

    return Container(
      height: 24,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: dividerColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          // Cursor position — fixed width so other items don't jump.
          SizedBox(
            width: 180,
            child: cursor != null
                ? Text(
                    'x: ${(cursor.x / 1000).toStringAsFixed(2)} m   y: ${(cursor.y / 1000).toStringAsFixed(2)} m',
                    style: style,
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),
          // Snap indicator: shows disabled state (G) or active edge-snap flash.
          Tooltip(
            message: snapEnabled
                ? 'Snapping on  (G to toggle)'
                : 'Snapping off  (G to toggle)',
            child: GestureDetector(
              onTap: () => ref.read(snapEnabledProvider.notifier).state = !snapEnabled,
              child: AnimatedOpacity(
                opacity: snapEnabled ? (snapActive ? 1.0 : 0.4) : 0.25,
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  snapEnabled ? Icons.grid_on : Icons.grid_off,
                  size: 14,
                  color: snapEnabled && snapActive
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Active-tool label.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 120),
            child: Text(
              toolLabel,
              key: ValueKey(toolLabel),
              style: style?.copyWith(
                color: theme.colorScheme.primary.withValues(alpha: 0.85),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Spacer(),
          // Total floor area.
          Text('${totalM2.toStringAsFixed(1)} m²', style: style),
          const SizedBox(width: 12),
          Container(width: 1, height: 12, color: dividerColor),
          const SizedBox(width: 12),
          // Zoom controls + level.
          _ZoomButton(icon: Icons.remove, tooltip: 'Zoom out', onPressed: onZoomOut),
          const SizedBox(width: 2),
          Tooltip(
            message: 'Click to set zoom level',
            child: InkWell(
              onTap: () async {
                final controller = TextEditingController(text: '$zoomPct');
                final result = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Set zoom level'),
                    content: TextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(suffixText: '%'),
                      onSubmitted: (_) => Navigator.of(ctx).pop(controller.text),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                      TextButton(onPressed: () => Navigator.of(ctx).pop(controller.text), child: const Text('Set')),
                    ],
                  ),
                );
                controller.dispose();
                if (result != null) {
                  final pct = int.tryParse(result.trim());
                  if (pct != null && pct > 0) {
                    final newZoom = pct / 100.0;
                    final cs = ref.read(canvasStateProvider);
                    ref.read(canvasStateProvider.notifier).setPanAndZoom(
                      newZoom.clamp(0.05, 10.0),
                      cs.panOffset,
                    );
                  }
                }
              },
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                width: 40,
                child: Text('$zoomPct%', style: style, textAlign: TextAlign.center),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _ZoomButton(icon: Icons.add, tooltip: 'Zoom in', onPressed: onZoomIn),
        ],
      ),
    );
  }
}

class _ShortcutsTable extends ConsumerWidget {
  const _ShortcutsTable();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.read(toolRegistryProvider);

    // Tool shortcuts derived from the registry, followed by fixed app shortcuts.
    final toolRows = [
      for (final r in registry.registrations)
        if (r.shortcutLabel != null && r.shortcutDescription != null)
          (r.shortcutLabel!, r.shortcutDescription!),
    ];

    const appRows = [
      ('Home', 'Fit to screen / zoom to selection'),
      ('Space + drag', 'Pan the canvas'),
      ('Arrow keys', 'Pan canvas (nothing selected) or nudge selected room'),
      ('Shift + Arrow', 'Pan faster / nudge by 100 mm'),
      ('Escape', 'Cancel action / deselect'),
      ('Delete / Backspace', 'Delete selected element'),
      ('Ctrl+Z', 'Undo'),
      ('Ctrl+Y / Ctrl+Shift+Z', 'Redo'),
      ('Ctrl+A', 'Select all rooms'),
      ('Ctrl+Shift+A', 'Deselect all'),
      ('Ctrl+D', 'Duplicate selected room(s)'),
      ('Ctrl+0', 'Zoom to 100%'),
      ('G', 'Toggle snap on/off'),
      ('Ctrl+S', 'Save'),
      ('Ctrl+O', 'Open'),
      ('Shift+drag', 'Constrain room to square'),
      ('Shift+click', 'Add to / remove from selection'),
      ('Enter', 'Finish drawing zone'),
      ('Double-click room', 'Rename room'),
    ];

    final rows = [...toolRows, ...appRows];

    final style = Theme.of(context).textTheme.bodySmall;
    final keyStyle = style?.copyWith(
      fontWeight: FontWeight.w600,
      fontFamily: 'monospace',
    );

    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (final (key, desc) in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 16, bottom: 6),
                child: Text(key, style: keyStyle),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(desc, style: style),
              ),
            ],
          ),
      ],
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: 18,
          height: 18,
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }
}
