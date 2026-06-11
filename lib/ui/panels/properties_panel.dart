import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../commands/delete_door_command.dart';
import '../../commands/delete_room_command.dart';
import '../../commands/delete_rooms_command.dart';
import '../../commands/delete_soft_boundary_command.dart';
import '../../commands/delete_wall_command.dart';
import '../../commands/delete_window_command.dart';
import '../../commands/duplicate_room_command.dart';
import '../../commands/rename_room_command.dart';
import '../../commands/update_room_color_command.dart';
import '../../commands/resize_room_command.dart';
import '../../utils/constants.dart';
import '../../utils/list_extensions.dart';
import '../../commands/update_door_command.dart';
import '../../commands/update_soft_boundary_command.dart';
import '../../commands/update_window_command.dart';
import '../../models/door.dart';
import '../../models/enums.dart';
import '../../models/floor_window.dart';
import '../../models/room.dart';
import '../../models/soft_boundary.dart';
import '../../models/wall.dart';
import '../../canvas/canvas_painter_utils.dart';
import '../../state/canvas_state_provider.dart';
import '../../state/derived_floor_provider.dart';
import '../../state/floor_plan_provider.dart';
import '../../state/reference_layer_provider.dart';
import 'reference_layer_panel.dart';

class PropertiesPanel extends ConsumerWidget {
  const PropertiesPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = ref.watch(canvasStateProvider);
    final derived = ref.watch(derivedFloorProvider);
    final floor = derived.floor;

    Widget panel;

    switch (cs.selection) {
      case DoorSelection(:final doorId):
        final door = floor.doors.byId(doorId);
        if (door != null) {
          panel = _PanelShell(
            key: ValueKey(door.id),
            panelTitle: 'Door',
            panelIcon: Icons.door_back_door_outlined,
            child: _DoorProperties(key: ValueKey(door.id), door: door),
          );
          break;
        }
        panel = _fallbackPanel(ref);

      case WindowSelection(:final windowId):
        final window = floor.windows.byId(windowId);
        if (window != null) {
          panel = _PanelShell(
            key: ValueKey(window.id),
            panelTitle: 'Window',
            panelIcon: Icons.window_outlined,
            child: _WindowProperties(key: ValueKey(window.id), window: window),
          );
          break;
        }
        panel = _fallbackPanel(ref);

      case SoftBoundarySelection(:final boundaryId):
        panel = _PanelShell(
          key: ValueKey(boundaryId),
          panelTitle: 'Zone',
          panelIcon: Icons.polyline,
          child: _SoftBoundaryProperties(
              key: ValueKey(boundaryId), boundaryId: boundaryId),
        );

      case WallSelection(:final wallId):
        final wall = derived.walls.byId(wallId);
        if (wall != null && wall.rendersAsInternal) {
          panel = _PanelShell(
            key: ValueKey(wallId),
            panelTitle: 'Internal Wall',
            panelIcon: Icons.linear_scale,
            child: _WallProperties(wall: wall),
          );
          break;
        }
        panel = _fallbackPanel(ref);

      case RoomSelection(:final roomId):
        final room = floor.rooms.byId(roomId);
        if (room != null) {
          panel = _PanelShell(
            key: ValueKey(room.id),
            panelTitle: 'Room',
            panelIcon: Icons.crop_square_outlined,
            child: _RoomProperties(key: ValueKey(room.id), room: room),
          );
          break;
        }
        panel = _fallbackPanel(ref);

      case MultiRoomSelection(:final roomIds):
        panel = _PanelShell(
          key: const ValueKey('multi'),
          panelTitle: '${roomIds.length} Rooms',
          panelIcon: Icons.select_all,
          child: _MultiRoomProperties(roomIds: roomIds),
        );

      default:
        panel = _fallbackPanel(ref);
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: panel,
    );
  }

  Widget _fallbackPanel(WidgetRef ref) {
    final refLayer = ref.watch(referenceLayerProvider.select((s) => s.layer));
    if (refLayer != null) {
      return _PanelShell(
        key: const ValueKey('reference'),
        panelTitle: 'Reference',
        panelIcon: Icons.image_outlined,
        child: ReferenceLayerPanel(layer: refLayer),
      );
    }
    return const _PanelShell(
      key: ValueKey('plan'),
      panelTitle: 'Plan',
      panelIcon: Icons.dashboard_outlined,
      child: _PlanSummary(),
    );
  }
}

// ─── Shell ────────────────────────────────────────────────────────────────────

class _PanelShell extends StatelessWidget {
  final Widget child;
  final String? panelTitle;
  final IconData? panelIcon;

  const _PanelShell({
    super.key,
    required this.child,
    this.panelTitle,
    this.panelIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(
            color: theme.colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (panelTitle != null)
            _PanelHeader(title: panelTitle!, icon: panelIcon),
          Expanded(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}

/// Fixed header bar at the top of the properties panel.
/// Always visible, independent of scroll position.
class _PanelHeader extends StatelessWidget {
  final String title;
  final IconData? icon;

  const _PanelHeader({required this.title, this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 7),
          ],
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Room properties ──────────────────────────────────────────────────────────

class _RoomProperties extends ConsumerStatefulWidget {
  final Room room;
  const _RoomProperties({super.key, required this.room});

  @override
  ConsumerState<_RoomProperties> createState() => _RoomPropertiesState();
}

class _RoomPropertiesState extends ConsumerState<_RoomProperties> {
  late final TextEditingController _labelController;
  late final FocusNode _labelFocus;
  late final TextEditingController _xController;
  late final FocusNode _xFocus;
  late final TextEditingController _yController;
  late final FocusNode _yFocus;
  late final TextEditingController _widthController;
  late final FocusNode _widthFocus;
  late final TextEditingController _heightController;
  late final FocusNode _heightFocus;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.room.label);
    _labelFocus = FocusNode();
    _xController = TextEditingController(text: widget.room.bounds.x.round().toString());
    _xFocus = FocusNode()..addListener(() { if (!_xFocus.hasFocus) _submitX(); });
    _yController = TextEditingController(text: widget.room.bounds.y.round().toString());
    _yFocus = FocusNode()..addListener(() { if (!_yFocus.hasFocus) _submitY(); });
    _widthController = TextEditingController(
        text: widget.room.bounds.width.round().toString());
    _widthFocus = FocusNode()..addListener(() { if (!_widthFocus.hasFocus) _submitWidth(); });
    _heightController = TextEditingController(
        text: widget.room.bounds.height.round().toString());
    _heightFocus = FocusNode()..addListener(() { if (!_heightFocus.hasFocus) _submitHeight(); });
  }

  @override
  void didUpdateWidget(_RoomProperties old) {
    super.didUpdateWidget(old);
    if (!_labelFocus.hasFocus && widget.room.label != old.room.label) {
      _labelController.text = widget.room.label;
    }
    if (!_xFocus.hasFocus && widget.room.bounds.x != old.room.bounds.x) {
      _xController.text = widget.room.bounds.x.round().toString();
    }
    if (!_yFocus.hasFocus && widget.room.bounds.y != old.room.bounds.y) {
      _yController.text = widget.room.bounds.y.round().toString();
    }
    if (!_widthFocus.hasFocus &&
        widget.room.bounds.width != old.room.bounds.width) {
      _widthController.text = widget.room.bounds.width.round().toString();
    }
    if (!_heightFocus.hasFocus &&
        widget.room.bounds.height != old.room.bounds.height) {
      _heightController.text = widget.room.bounds.height.round().toString();
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _labelFocus.dispose();
    _xController.dispose();
    _xFocus.dispose();
    _yController.dispose();
    _yFocus.dispose();
    _widthController.dispose();
    _widthFocus.dispose();
    _heightController.dispose();
    _heightFocus.dispose();
    super.dispose();
  }

  void _submitLabel() {
    final text = _labelController.text.trim();
    if (text.isNotEmpty && text != widget.room.label) {
      ref.read(floorPlanProvider.notifier).execute(
            RenameRoomCommand(roomId: widget.room.id, newLabel: text),
          );
    } else {
      _labelController.text = widget.room.label;
    }
  }

  void _submitX() {
    final val = double.tryParse(_xController.text);
    if (val != null) {
      if (val != widget.room.bounds.x) {
        ref.read(floorPlanProvider.notifier).execute(
              ResizeRoomCommand(
                roomId: widget.room.id,
                newBounds: widget.room.bounds.copyWith(x: val),
              ),
            );
      }
      _xController.text = val.round().toString();
    } else {
      _xController.text = widget.room.bounds.x.round().toString();
    }
  }

  void _submitY() {
    final val = double.tryParse(_yController.text);
    if (val != null) {
      if (val != widget.room.bounds.y) {
        ref.read(floorPlanProvider.notifier).execute(
              ResizeRoomCommand(
                roomId: widget.room.id,
                newBounds: widget.room.bounds.copyWith(y: val),
              ),
            );
      }
      _yController.text = val.round().toString();
    } else {
      _yController.text = widget.room.bounds.y.round().toString();
    }
  }

  void _submitWidth() {
    final val = double.tryParse(_widthController.text);
    if (val != null) {
      final clamped = val.clamp(AppConstants.minRoomSizeMm, AppConstants.maxRoomSizeMm);
      if (clamped != widget.room.bounds.width) {
        ref.read(floorPlanProvider.notifier).execute(
              ResizeRoomCommand(
                roomId: widget.room.id,
                newBounds: widget.room.bounds.copyWith(width: clamped),
              ),
            );
      }
      // Use the clamped value, not widget.room (which is still the old value
      // until the next rebuild).
      _widthController.text = clamped.round().toString();
    } else {
      _widthController.text = widget.room.bounds.width.round().toString();
    }
  }

  void _submitHeight() {
    final val = double.tryParse(_heightController.text);
    if (val != null) {
      final clamped = val.clamp(AppConstants.minRoomSizeMm, AppConstants.maxRoomSizeMm);
      if (clamped != widget.room.bounds.height) {
        ref.read(floorPlanProvider.notifier).execute(
              ResizeRoomCommand(
                roomId: widget.room.id,
                newBounds: widget.room.bounds.copyWith(height: clamped),
              ),
            );
      }
      _heightController.text = clamped.round().toString();
    } else {
      _heightController.text = widget.room.bounds.height.round().toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final areaMm2 = widget.room.bounds.width * widget.room.bounds.height;
    final areaM2 = areaMm2 / 1e6;

    return _Section(
      title: 'Room',
      onDelete: () {
        ref.read(floorPlanProvider.notifier).execute(
              DeleteRoomCommand(roomId: widget.room.id),
            );
        ref.read(canvasStateProvider.notifier).select(null);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FieldLabel('Label'),
          TextField(
            controller: _labelController,
            focusNode: _labelFocus,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submitLabel(),
            onEditingComplete: _submitLabel,
          ),
          const SizedBox(height: 12),
          const _FieldLabel('X pos'),
          _StepperField(controller: _xController, focusNode: _xFocus, step: 100, min: -AppConstants.maxRoomSizeMm, max: AppConstants.maxRoomSizeMm, onSubmit: _submitX),
          const SizedBox(height: 8),
          const _FieldLabel('Y pos'),
          _StepperField(controller: _yController, focusNode: _yFocus, step: 100, min: -AppConstants.maxRoomSizeMm, max: AppConstants.maxRoomSizeMm, onSubmit: _submitY),
          const SizedBox(height: 8),
          const _FieldLabel('Width'),
          _StepperField(controller: _widthController, focusNode: _widthFocus, step: 50, min: AppConstants.minRoomSizeMm, max: AppConstants.maxRoomSizeMm, onSubmit: _submitWidth),
          const SizedBox(height: 8),
          const _FieldLabel('Height'),
          _StepperField(controller: _heightController, focusNode: _heightFocus, step: 50, min: AppConstants.minRoomSizeMm, max: AppConstants.maxRoomSizeMm, onSubmit: _submitHeight),
          const SizedBox(height: 12),
          const _FieldLabel('Area'),
          Text(
            '${areaM2.toStringAsFixed(2)} m²',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Colour'),
          _RoomColorSwatches(room: widget.room),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: const Text('Duplicate  Ctrl+M'),
              onPressed: () {
                final cmd =
                    DuplicateRoomCommand(sourceRoomId: widget.room.id);
                ref.read(floorPlanProvider.notifier).execute(cmd);
                ref
                    .read(canvasStateProvider.notifier)
                    .select(RoomSelection(cmd.newRoomId));
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Room colour swatches ─────────────────────────────────────────────────────

class _RoomColorSwatches extends ConsumerWidget {
  final Room room;
  const _RoomColorSwatches({required this.room});

  static const _presets = <String?>[
    null,       // default (clear override)
    '#E8D5B7',  // warm cream
    '#D4E8C2',  // sage green
    '#C2D4E8',  // sky blue
    '#E8C2D4',  // blush pink
    '#E8E2C2',  // straw yellow
    '#C2E8E4',  // mint
    '#D4C2E8',  // lavender
    '#E8CEC2',  // terracotta
  ];

  static Color _parse(String hex) {
    final s = hex.startsWith('#') ? hex.substring(1) : hex;
    return Color((int.tryParse(s, radix: 16) ?? 0xE8D5B7) | 0xFF000000);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: _presets.map((hex) {
        final isSelected = room.colorOverride == hex;
        return GestureDetector(
          onTap: () => ref.read(floorPlanProvider.notifier).execute(
                UpdateRoomColorCommand(roomId: room.id, colorOverride: hex),
              ),
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: hex == null
                  ? theme.colorScheme.surfaceContainerHighest
                  : _parse(hex),
              border: Border.all(
                color: isSelected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: isSelected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: hex == null
                ? Icon(Icons.block, size: 14,
                    color: theme.colorScheme.onSurfaceVariant)
                : null,
          ),
        );
      }).toList(),
    );
  }
}

// ─── Door properties ──────────────────────────────────────────────────────────

class _DoorProperties extends ConsumerStatefulWidget {
  final Door door;
  const _DoorProperties({super.key, required this.door});

  @override
  ConsumerState<_DoorProperties> createState() => _DoorPropertiesState();
}

class _DoorPropertiesState extends ConsumerState<_DoorProperties> {
  late final TextEditingController _widthController;
  late final FocusNode _widthFocus;

  @override
  void initState() {
    super.initState();
    _widthController =
        TextEditingController(text: widget.door.widthMm.round().toString());
    _widthFocus = FocusNode();
  }

  @override
  void didUpdateWidget(_DoorProperties old) {
    super.didUpdateWidget(old);
    if (!_widthFocus.hasFocus && widget.door.widthMm != old.door.widthMm) {
      _widthController.text = widget.door.widthMm.round().toString();
    }
  }

  @override
  void dispose() {
    _widthController.dispose();
    _widthFocus.dispose();
    super.dispose();
  }

  void _submitWidth() {
    final val = double.tryParse(_widthController.text);
    if (val != null) {
      final clamped = val.clamp(200.0, 5000.0);
      if (clamped != widget.door.widthMm) {
        ref.read(floorPlanProvider.notifier).execute(
              UpdateDoorCommand(doorId: widget.door.id, widthMm: clamped),
            );
      }
      _widthController.text = clamped.round().toString();
    } else {
      _widthController.text = widget.door.widthMm.round().toString();
    }
  }

  void _deleteSelected() {
    ref.read(floorPlanProvider.notifier).execute(
          DeleteDoorCommand(doorId: widget.door.id),
        );
    ref.read(canvasStateProvider.notifier).select(null);
  }

  @override
  Widget build(BuildContext context) {
    final isSliding = widget.door.type == DoorType.sliding;
    return _Section(
      title: 'Door',
      onDelete: _deleteSelected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FieldLabel('Type'),
          _DoorOptionRow<DoorType>(
            options: const [DoorType.hinged, DoorType.sliding],
            selected: widget.door.type,
            iconBuilder: (t) => t == DoorType.sliding
                ? const _SlidingDoorSchematic()
                : _DoorSchematic(swing: widget.door.swing, hinge: widget.door.hinge),
            labelBuilder: (t) => t == DoorType.hinged ? 'Hinged' : 'Sliding',
            onChanged: (t) => ref.read(floorPlanProvider.notifier).execute(
                  UpdateDoorCommand(doorId: widget.door.id, type: t),
                ),
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Width'),
          Row(
            children: [
              SizedBox(
                width: 90,
                child: TextField(
                  controller: _widthController,
                  focusNode: _widthFocus,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                    suffixText: 'mm',
                  ),
                  onSubmitted: (_) => _submitWidth(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Consumer(
            builder: (context, ref, _) {
              final walls = ref.watch(derivedFloorProvider).walls;
              final wall = walls.byId(widget.door.wallId);
              if (wall == null) return const SizedBox.shrink();
              final wallLen = wall.segment.length;
              final distMm = (widget.door.positionAlongWall * wallLen).round();
              return _InfoRow('Position along wall', '$distMm mm from start');
            },
          ),
          if (isSliding) ...[
            const SizedBox(height: 12),
            const _FieldLabel('Panel parks'),
            _DoorOptionRow<DoorSwing>(
              options: const [DoorSwing.left, DoorSwing.right],
              selected: widget.door.swing,
              iconBuilder: (s) => _SlidingDoorSchematic(parkSide: s),
              labelBuilder: (s) => s == DoorSwing.left ? 'Start' : 'End',
              onChanged: (s) => ref.read(floorPlanProvider.notifier).execute(
                    UpdateDoorCommand(doorId: widget.door.id, swing: s),
                  ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            const _FieldLabel('Swing'),
            _DoorOptionRow<DoorSwing>(
              options: const [DoorSwing.left, DoorSwing.right],
              selected: widget.door.swing,
              iconBuilder: (s) => _DoorSchematic(
                swing: s,
                hinge: widget.door.hinge,
              ),
              labelBuilder: (s) => s == DoorSwing.left ? 'Left' : 'Right',
              onChanged: (s) => ref.read(floorPlanProvider.notifier).execute(
                    UpdateDoorCommand(doorId: widget.door.id, swing: s),
                  ),
            ),
            const SizedBox(height: 12),
            const _FieldLabel('Hinge side'),
            _DoorOptionRow<DoorHinge>(
              options: const [DoorHinge.top, DoorHinge.bottom],
              selected: widget.door.hinge,
              iconBuilder: (h) => _DoorSchematic(
                swing: widget.door.swing,
                hinge: h,
              ),
              labelBuilder: (h) => h == DoorHinge.top ? 'Start' : 'End',
              onChanged: (h) => ref.read(floorPlanProvider.notifier).execute(
                    UpdateDoorCommand(doorId: widget.door.id, hinge: h),
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Window properties ────────────────────────────────────────────────────────

class _WindowProperties extends ConsumerStatefulWidget {
  final FloorWindow window;
  const _WindowProperties({super.key, required this.window});

  @override
  ConsumerState<_WindowProperties> createState() => _WindowPropertiesState();
}

class _WindowPropertiesState extends ConsumerState<_WindowProperties> {
  late final TextEditingController _widthController;
  late final FocusNode _widthFocus;

  @override
  void initState() {
    super.initState();
    _widthController =
        TextEditingController(text: widget.window.widthMm.round().toString());
    _widthFocus = FocusNode();
  }

  @override
  void didUpdateWidget(_WindowProperties old) {
    super.didUpdateWidget(old);
    if (!_widthFocus.hasFocus &&
        widget.window.widthMm != old.window.widthMm) {
      _widthController.text = widget.window.widthMm.round().toString();
    }
  }

  @override
  void dispose() {
    _widthController.dispose();
    _widthFocus.dispose();
    super.dispose();
  }

  void _submitWidth() {
    final val = double.tryParse(_widthController.text);
    if (val != null) {
      final clamped = val.clamp(200.0, 10000.0);
      if (clamped != widget.window.widthMm) {
        ref.read(floorPlanProvider.notifier).execute(
              UpdateWindowCommand(windowId: widget.window.id, widthMm: clamped),
            );
      }
      _widthController.text = clamped.round().toString();
    } else {
      _widthController.text = widget.window.widthMm.round().toString();
    }
  }

  void _deleteSelected() {
    ref.read(floorPlanProvider.notifier).execute(
          DeleteWindowCommand(windowId: widget.window.id),
        );
    ref.read(canvasStateProvider.notifier).select(null);
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Window',
      onDelete: _deleteSelected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FieldLabel('Width'),
          Row(
            children: [
              SizedBox(
                width: 90,
                child: TextField(
                  controller: _widthController,
                  focusNode: _widthFocus,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                    suffixText: 'mm',
                  ),
                  onSubmitted: (_) => _submitWidth(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Consumer(
            builder: (context, ref, _) {
              final walls = ref.watch(derivedFloorProvider).walls;
              final wall = walls.byId(widget.window.wallId);
              if (wall == null) return const SizedBox.shrink();
              final wallLen = wall.segment.length;
              final distMm = (widget.window.positionAlongWall * wallLen).round();
              return _InfoRow('Position along wall', '$distMm mm from start');
            },
          ),
        ],
      ),
    );
  }
}

// ─── Soft boundary properties ─────────────────────────────────────────────────

class _SoftBoundaryProperties extends ConsumerStatefulWidget {
  final String boundaryId;
  const _SoftBoundaryProperties({super.key, required this.boundaryId});

  @override
  ConsumerState<_SoftBoundaryProperties> createState() =>
      _SoftBoundaryPropertiesState();
}

class _SoftBoundaryPropertiesState
    extends ConsumerState<_SoftBoundaryProperties> {
  late final TextEditingController _labelController;
  late final FocusNode _labelFocus;

  // Preset colour swatches (hex strings). null = revert to global default.
  static const _presetColors = <String?>[
    null,
    '#888888',
    '#D32F2F',
    '#E65100',
    '#2E7D32',
    '#1565C0',
    '#6A1B9A',
    '#00695C',
  ];

  @override
  void initState() {
    super.initState();
    final initial = ref
        .read(derivedFloorProvider)
        .floor
        .softBoundaries
        .where((b) => b.id == widget.boundaryId)
        .firstOrNull
        ?.label ?? 'Zone';
    _labelController = TextEditingController(text: initial);
    _labelFocus = FocusNode();
  }

  @override
  void didUpdateWidget(_SoftBoundaryProperties old) {
    super.didUpdateWidget(old);
    // Sync controller when the label changes externally (e.g. undo/redo),
    // but only if the field isn't actively being edited.
    final boundary = ref
        .read(derivedFloorProvider)
        .floor
        .softBoundaries
        .where((b) => b.id == widget.boundaryId)
        .firstOrNull;
    if (boundary != null &&
        !_labelFocus.hasFocus &&
        _labelController.text != boundary.label) {
      _labelController.text = boundary.label;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _labelFocus.dispose();
    super.dispose();
  }

  void _submitLabel(SoftBoundary boundary) {
    final text = _labelController.text.trim();
    if (text.isNotEmpty && text != boundary.label) {
      ref.read(floorPlanProvider.notifier).execute(
            UpdateSoftBoundaryCommand(
              boundaryId: boundary.id,
              label: text,
            ),
          );
    } else {
      _labelController.text = boundary.label;
    }
  }

  @override
  Widget build(BuildContext context) {
    final floor = ref.watch(derivedFloorProvider).floor;
    final boundary =
        floor.softBoundaries.byId(widget.boundaryId);
    if (boundary == null) return const SizedBox.shrink();

    return _Section(
      title: 'Zone',
      onDelete: () {
        ref.read(floorPlanProvider.notifier).execute(
              DeleteSoftBoundaryCommand(boundaryId: boundary.id),
            );
        ref.read(canvasStateProvider.notifier).select(null);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FieldLabel('Label'),
          TextField(
            controller: _labelController,
            focusNode: _labelFocus,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submitLabel(boundary),
            onEditingComplete: () => _submitLabel(boundary),
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Style'),
          InputDecorator(
            decoration: const InputDecoration(
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              border: OutlineInputBorder(),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<SoftBoundaryStyle?>(
                value: boundary.styleOverride,
                isDense: true,
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Default'),
                  ),
                  ...SoftBoundaryStyle.values.map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(_styleLabel(s)),
                    ),
                  ),
                ],
                onChanged: (val) {
                  ref.read(floorPlanProvider.notifier).execute(
                        UpdateSoftBoundaryCommand(
                          boundaryId: boundary.id,
                          styleOverride: val,
                          clearStyleOverride: val == null,
                        ),
                      );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Colour'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: _presetColors.map((hex) {
              final isSelected = boundary.colorOverride == hex;

              final color = hex == null
                  ? Colors.transparent
                  : _hexToColor(hex);
              return GestureDetector(
                onTap: () {
                  ref.read(floorPlanProvider.notifier).execute(
                        UpdateSoftBoundaryCommand(
                          boundaryId: boundary.id,
                          colorOverride: hex,
                          clearColorOverride: hex == null,
                        ),
                      );
                },
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: hex == null
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : color,
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      width: isSelected ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: hex == null
                      ? Icon(
                          Icons.block,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        )
                      : null,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const _FieldLabel('Fill'),
          InputDecorator(
            decoration: const InputDecoration(
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              border: OutlineInputBorder(),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<ZoneFillStyle?>(
                value: boundary.fillStyleOverride,
                isDense: true,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: null, child: Text('None')),
                  DropdownMenuItem(
                      value: ZoneFillStyle.solid, child: Text('Solid')),
                  DropdownMenuItem(
                      value: ZoneFillStyle.hatched, child: Text('Hatched')),
                ],
                onChanged: (val) {
                  ref.read(floorPlanProvider.notifier).execute(
                        UpdateSoftBoundaryCommand(
                          boundaryId: boundary.id,
                          fillStyleOverride: val,
                          clearFillStyleOverride: val == null,
                        ),
                      );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Color _hexToColor(String hex) {
    final s = hex.startsWith('#') ? hex.substring(1) : hex;
    final value = int.tryParse(s, radix: 16) ?? 0x888888;
    return Color(value | 0xFF000000);
  }

  static String _styleLabel(SoftBoundaryStyle s) => switch (s) {
        SoftBoundaryStyle.dashed => 'Dashed',
        SoftBoundaryStyle.dotted => 'Dotted',
        SoftBoundaryStyle.coloured => 'Solid',
        SoftBoundaryStyle.hatched => 'Hatched',
      };
}

// ─── Wall properties ──────────────────────────────────────────────────────────

class _WallProperties extends ConsumerWidget {
  final Wall wall;
  const _WallProperties({required this.wall});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Section(
      title: 'Internal Wall',
      onDelete: (wall.roomIds.length == 2 && wall.edgeSide != null)
          ? () {
              ref.read(floorPlanProvider.notifier).execute(
                    DeleteWallCommand(
                      roomIdA: wall.roomIds[0],
                      roomIdB: wall.roomIds[1],
                      edgeSide: wall.edgeSide!,
                    ),
                  );
              ref.read(canvasStateProvider.notifier).select(null);
            }
          : null,
      child: Text(
        'Shared between two rooms. Delete to open the passage.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

// ─── Shared helpers ───────────────────────────────────────────────────────────

class _Section extends StatefulWidget {
  final String title;
  final Widget child;

  /// Optional delete callback. When provided, a small trash icon is shown in
  /// the section header (de-emphasised; error colour appears only on hover).
  final VoidCallback? onDelete;
  const _Section({
    required this.title,
    required this.child,
    this.onDelete,
  });

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: theme.textTheme.titleSmall),
                ),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                if (widget.onDelete != null)
                  _DeleteIconButton(onDelete: widget.onDelete!),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 1),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: widget.child,
          ),
      ],
    );
  }
}

/// Small trash icon button used in section headers.
/// Renders at low opacity normally; full error colour on hover.
class _DeleteIconButton extends StatefulWidget {
  final VoidCallback onDelete;
  const _DeleteIconButton({required this.onDelete});

  @override
  State<_DeleteIconButton> createState() => _DeleteIconButtonState();
}

class _DeleteIconButtonState extends State<_DeleteIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: IconButton(
        onPressed: widget.onDelete,
        icon: const Icon(Icons.delete_outline, size: 16),
        style: IconButton.styleFrom(
          foregroundColor: _hovered
              ? errorColor
              : errorColor.withValues(alpha: 0.35),
          minimumSize: const Size(32, 32),
          padding: EdgeInsets.zero,
        ),
        tooltip: 'Delete',
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

// ─── Multi-room properties ────────────────────────────────────────────────────

class _MultiRoomProperties extends ConsumerWidget {
  final Set<String> roomIds;
  const _MultiRoomProperties({required this.roomIds});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final floor = ref.watch(
      derivedFloorProvider.select((d) => d.floor),
    );
    final selectedRooms =
        floor.rooms.where((r) => roomIds.contains(r.id)).toList();
    final totalArea =
        selectedRooms.fold(0.0, (sum, r) => sum + r.bounds.area) / 1e6;

    return _Section(
      title: '${roomIds.length} rooms selected',
      onDelete: () {
        ref.read(floorPlanProvider.notifier).execute(
              DeleteRoomsCommand(roomIds: roomIds),
            );
        ref.read(canvasStateProvider.notifier).select(null);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FieldLabel('Total area'),
          Text(
            '${totalArea.toStringAsFixed(2)} m²',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            selectedRooms.map((r) => r.label).join(', '),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: const Text('Duplicate all  Ctrl+M'),
              onPressed: () {
                final cmds = [
                  for (final id in roomIds)
                    DuplicateRoomCommand(sourceRoomId: id),
                ];
                for (final cmd in cmds) {
                  ref.read(floorPlanProvider.notifier).execute(cmd);
                }
                ref.read(canvasStateProvider.notifier).select(
                      MultiRoomSelection(
                          {for (final cmd in cmds) cmd.newRoomId}),
                    );
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Door option row ──────────────────────────────────────────────────────────

/// Two-option selector that shows a schematic icon + label for each choice.
/// Used for DoorSwing and DoorHinge so users see a visual preview.
class _DoorOptionRow<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final Widget Function(T) iconBuilder;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onChanged;

  const _DoorOptionRow({
    required this.options,
    required this.selected,
    required this.iconBuilder,
    required this.labelBuilder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: options.map((opt) {
        final isSelected = opt == selected;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: GestureDetector(
              onTap: () => onChanged(opt),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    iconBuilder(opt),
                    const SizedBox(height: 4),
                    Text(
                      labelBuilder(opt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isSelected
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ─── Door schematic icon ──────────────────────────────────────────────────────

/// Tiny line-art of the door symbol (hinge dot, leaf line, quarter-circle arc)
/// showing the given [swing] and [hinge] combination.
class _DoorSchematic extends StatelessWidget {
  final DoorSwing swing;
  final DoorHinge hinge;

  const _DoorSchematic({required this.swing, required this.hinge});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      width: 36,
      height: 28,
      child: CustomPaint(
        painter: _DoorSchematicPainter(swing: swing, hinge: hinge, color: color),
      ),
    );
  }
}

class _DoorSchematicPainter extends CustomPainter {
  final DoorSwing swing;
  final DoorHinge hinge;
  final Color color;

  const _DoorSchematicPainter({
    required this.swing,
    required this.hinge,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Wall line across the full width.
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);

    // Hinge position: top = left side, bottom = right side.
    final hx = hinge == DoorHinge.top ? 4.0 : size.width - 4.0;
    final hy = size.height / 2;
    final leafLen = size.width * 0.55;

    // Free end of the door (opposite hinge).
    final fx = hinge == DoorHinge.top ? hx + leafLen : hx - leafLen;
    final fy = hy;

    // Swing direction: left → upward on canvas, right → downward.
    final swingSign = swing == DoorSwing.left ? -1.0 : 1.0;
    // Leaf end when fully open (perpendicular to wall).
    final openX = hx;
    final openY = hy - swingSign * leafLen;

    // Leaf line: from hinge to open position.
    canvas.drawLine(Offset(hx, hy), Offset(openX, openY), paint);

    // Arc: from free end to open position, centred at hinge.
    final startAngle = atan2(fy - hy, fx - hx);
    final sweep = CanvasPainterUtils.normalizeAngle(
        atan2(openY - hy, openX - hx) - startAngle);

    canvas.drawArc(
      Rect.fromCenter(center: Offset(hx, hy), width: leafLen * 2, height: leafLen * 2),
      startAngle,
      sweep,
      false,
      paint,
    );

    // Hinge dot.
    canvas.drawCircle(
      Offset(hx, hy),
      2.5,
      Paint()..color = color..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_DoorSchematicPainter old) =>
      swing != old.swing || hinge != old.hinge || color != old.color;
}

// ─── Sliding door schematic icon ─────────────────────────────────────────────

/// Tiny line-art of the sliding door symbol (track channel + parked panel).
class _SlidingDoorSchematic extends StatelessWidget {
  /// Which end the panel is parked at.  Null means neutral (no highlight).
  final DoorSwing? parkSide;

  const _SlidingDoorSchematic({this.parkSide});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      width: 36,
      height: 28,
      child: CustomPaint(
        painter: _SlidingDoorSchematicPainter(parkSide: parkSide, color: color),
      ),
    );
  }
}

class _SlidingDoorSchematicPainter extends CustomPainter {
  final DoorSwing? parkSide;
  final Color color;

  const _SlidingDoorSchematicPainter({required this.parkSide, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    final cy = size.height / 2;
    final trackH = size.height * 0.35;
    final left = 3.0;
    final right = size.width - 3.0;

    // Track outer line.
    canvas.drawLine(Offset(left, cy - trackH), Offset(right, cy - trackH), trackPaint);
    // Track inner line.
    canvas.drawLine(Offset(left, cy + trackH), Offset(right, cy + trackH), trackPaint);
    // End caps.
    canvas.drawLine(Offset(left, cy - trackH), Offset(left, cy + trackH), trackPaint);
    canvas.drawLine(Offset(right, cy - trackH), Offset(right, cy + trackH), trackPaint);

    // Panel: left half or right half, filled.
    final mid = (left + right) / 2;
    final panelLeft  = parkSide == DoorSwing.right ? mid : left;
    final panelRight = parkSide == DoorSwing.right ? right : mid;

    final panelPath = Path()
      ..addRect(Rect.fromLTRB(panelLeft, cy - trackH, panelRight, cy + trackH));

    canvas.drawPath(
      panelPath,
      Paint()..color = color.withValues(alpha: 0.25)..style = PaintingStyle.fill,
    );
    canvas.drawPath(panelPath, trackPaint);
  }

  @override
  bool shouldRepaint(_SlidingDoorSchematicPainter old) =>
      parkSide != old.parkSide || color != old.color;
}

// ─── Plan summary ─────────────────────────────────────────────────────────────

class _PlanSummary extends ConsumerWidget {
  const _PlanSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final derived = ref.watch(derivedFloorProvider);
    final floor = derived.floor;
    final totalM2 = derived.totalFloorAreaMm2 / 1e6;

    return _Section(
      title: 'Plan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SummaryRow(Icons.crop_square_outlined, '${floor.rooms.length} room${floor.rooms.length == 1 ? '' : 's'}'),
          _SummaryRow(Icons.square_foot_outlined, '${totalM2.toStringAsFixed(1)} m² total'),
          _SummaryRow(Icons.door_back_door_outlined, '${floor.doors.length} door${floor.doors.length == 1 ? '' : 's'}'),
          _SummaryRow(Icons.window_outlined, '${floor.windows.length} window${floor.windows.length == 1 ? '' : 's'}'),
          _SummaryRow(Icons.polyline, '${floor.softBoundaries.length} zone${floor.softBoundaries.length == 1 ? '' : 's'}'),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SummaryRow(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(label, style: style),
        ],
      ),
    );
  }
}

// ─── Stepper field ────────────────────────────────────────────────────────────

class _StepperField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final double step;
  final double min;
  final double max;
  final VoidCallback onSubmit;

  const _StepperField({
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    this.step = 50,
    this.min = 0,
    this.max = AppConstants.maxRoomSizeMm,
  });

  void _nudge(double delta) {
    final current = double.tryParse(controller.text) ?? 0;
    final next = (current + delta).clamp(min, max);
    controller.text = next.round().toString();
    onSubmit();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        _NudgeButton(icon: Icons.remove, onPressed: () => _nudge(-step)),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              border: const OutlineInputBorder(),
              suffixText: 'mm',
              suffixStyle: TextStyle(fontSize: 10, color: color),
            ),
            onSubmitted: (_) => onSubmit(),
            onEditingComplete: onSubmit,
            onTapOutside: (_) => onSubmit(),
          ),
        ),
        _NudgeButton(icon: Icons.add, onPressed: () => _nudge(step)),
      ],
    );
  }
}

class _NudgeButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _NudgeButton({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 36,
      child: IconButton(
        icon: Icon(icon, size: 14),
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          minimumSize: const Size(24, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

// ─── Info row ─────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      children: [
        Expanded(child: Text(label, style: labelStyle, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 8),
        Text(value, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
