import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/room.dart';
import '../../state/canvas_state_provider.dart';
import '../../state/derived_floor_provider.dart';
import '../../theme/floorplan_colors.dart';

/// Tint palette that mirrors [FloorPlanPainter._roomTints].
/// Alpha 0x16 ≈ 9 % — deliberately subtle so swatches read in both themes.
const List<Color> _kRoomTints = [
  Color(0x00000000), // no tint
  Color(0x16FF8800), // amber
  Color(0x1600AA44), // green
  Color(0x160044EE), // blue
  Color(0x16AA00CC), // purple
  Color(0x16EE0044), // red
  Color(0x1600AAAA), // teal
  Color(0x16888800), // olive
];

Color _roomSwatchColor(Room room, FloorplanColors colors) {
  final idx = room.id.hashCode.abs() % _kRoomTints.length;
  return Color.alphaBlend(_kRoomTints[idx], colors.roomFill);
}

/// Collapsible layers panel listing all rooms on the active floor.
/// Shows a colour swatch, room label, and area for each room.
/// Clicking a row selects the room on the canvas.
class LayersPanel extends ConsumerWidget {
  const LayersPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(
      derivedFloorProvider.select((d) => d.floor.rooms),
    );
    final selection = ref.watch(canvasStateProvider.select((s) => s.selection));
    final theme = Theme.of(context);
    final colors = theme.extension<FloorplanColors>() ??
        FloorplanColors.fromBrightness(theme.brightness);

    // IDs that are currently selected (single or multi).
    final selectedIds = switch (selection) {
      RoomSelection(:final roomId) => {roomId},
      MultiRoomSelection(:final roomIds) => roomIds,
      _ => <String>{},
    };

    return Container(
      width: 180,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          right: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          Container(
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
                Icon(
                  Icons.layers_outlined,
                  size: 15,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Text(
                  'Rooms',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 6),
                // Room count badge.
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${rooms.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Room list ────────────────────────────────────────────────────────
          Expanded(
            child: rooms.isEmpty
                ? Center(
                    child: Text(
                      'No rooms yet',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.5),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: rooms.length,
                    itemExtent: 36,
                    itemBuilder: (context, index) {
                      final room = rooms[index];
                      final isSelected = selectedIds.contains(room.id);
                      return _RoomRow(
                        room: room,
                        swatchColor: _roomSwatchColor(room, colors),
                        isSelected: isSelected,
                        onTap: () {
                          ref
                              .read(canvasStateProvider.notifier)
                              .select(RoomSelection(room.id));
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _RoomRow extends StatefulWidget {
  final Room room;
  final Color swatchColor;
  final bool isSelected;
  final VoidCallback onTap;

  const _RoomRow({
    required this.room,
    required this.swatchColor,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_RoomRow> createState() => _RoomRowState();
}

class _RoomRowState extends State<_RoomRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final areaM2 = widget.room.bounds.area / 1e6;

    Color bg;
    if (widget.isSelected) {
      bg = theme.colorScheme.primaryContainer;
    } else if (_hovered) {
      bg = theme.colorScheme.onSurface.withValues(alpha: 0.06);
    } else {
      bg = Colors.transparent;
    }

    final labelColor = widget.isSelected
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;
    final areaColor = widget.isSelected
        ? theme.colorScheme.onPrimaryContainer.withValues(alpha: 0.6)
        : theme.colorScheme.onSurfaceVariant;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              // Colour swatch.
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: widget.swatchColor,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                    color: theme.colorScheme.outline.withValues(alpha: 0.4),
                    width: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Room label — expands and truncates.
              Expanded(
                child: Text(
                  widget.room.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: labelColor,
                    fontWeight: widget.isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 4),
              // Area — right-aligned, dimmed.
              Text(
                '${areaM2.toStringAsFixed(1)}m²',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: areaColor,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
