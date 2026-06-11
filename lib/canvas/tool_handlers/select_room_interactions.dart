part of 'select_handler.dart';

// ─── Room / multi-room interaction builders ───────────────────────────────────

/// Returns a [_MovingRooms] state if the pointer landed on a room that belongs
/// to the current multi-selection, or null if not applicable.
_MovingRooms? _buildGroupMove(
  PointerDownEvent event,
  Point2D mm,
  CanvasState cs,
  ToolContext ctx,
) {
  if (cs.selection case MultiRoomSelection(:final roomIds)) {
    final hit =
        HitTester.hitTest(mm, ctx.rooms, ctx.walls, ctx.boundaries, cs.zoom);
    if (hit case HitRoom(:final room) when roomIds.contains(room.id)) {
      final selectedRooms = ctx.rooms.where((r) => roomIds.contains(r.id));
      return _MovingRooms(
        anchorScreen: event.localPosition,
        mmAnchor: mm,
        roomIds: roomIds,
        primaryRoomId: room.id,
        boundsAtStart: {for (final r in selectedRooms) r.id: r.bounds},
      );
    }
  }
  return null;
}

// ─── Room / multi-room commit helpers ────────────────────────────────────────

void _commitMove(
    _MovingRoom ia, List<Room> rooms, AppConfig config, ToolCanvas canvas) {
  final delta = Point2D(
    ia.mmCurrent.x - ia.mmAnchor.x,
    ia.mmCurrent.y - ia.mmAnchor.y,
  );
  final proposed = ia.boundsAtStart.copyWith(
    x: ia.boundsAtStart.x + delta.x,
    y: ia.boundsAtStart.y + delta.y,
  );
  final others = rooms.where((r) => r.id != ia.roomId).toList();
  canvas.execute(MoveRoomCommand(
    roomId: ia.roomId,
    newBounds: SnapEngine.snapMoveRect(proposed, others, config),
  ));
}

void _commitResize(_Resizing ia, AppConfig config, ToolCanvas canvas) {
  final delta = Point2D(
    ia.mmCurrent.x - ia.mmAnchor.x,
    ia.mmCurrent.y - ia.mmAnchor.y,
  );
  final newBounds = HitTester.applyResize(ia.boundsAtStart, ia.handle, delta);
  if (newBounds.width < AppConstants.minRoomSizeMm ||
      newBounds.height < AppConstants.minRoomSizeMm) {
    return;
  }
  canvas.execute(ResizeRoomCommand(roomId: ia.roomId, newBounds: newBounds));
}

void _commitMoveRooms(
    _MovingRooms ia, List<Room> rooms, AppConfig config, ToolCanvas canvas) {
  final (ghosts, _) = _computeAdditionalGhostRects(ia, rooms, config);
  if (ghosts.isEmpty) return;
  final ids = ia.boundsAtStart.keys.toList();
  canvas.execute(MoveRoomsCommand(
    newBoundsById: {
      for (var i = 0; i < ids.length; i++) ids[i]: ghosts[i],
    },
  ));
}

void _commitMarquee(
    _MarqueeSelecting ia, List<Room> rooms, ToolCanvas canvas) {
  final rect = GeometryUtils.rectFromPoints(ia.mmAnchor, ia.mmCurrent);
  if (rect.width < 50 || rect.height < 50) return;
  final ids = rooms
      .where((r) =>
          r.bounds.x >= rect.x &&
          r.bounds.y >= rect.y &&
          r.bounds.right <= rect.right &&
          r.bounds.bottom <= rect.bottom)
      .map((r) => r.id)
      .toSet();
  if (ids.isEmpty) return;
  if (ids.length == 1) {
    canvas.select(RoomSelection(ids.first));
  } else {
    canvas.select(MultiRoomSelection(ids));
  }
}

// ─── Room overlay computations ────────────────────────────────────────────────

/// Returns (ghostRect, snapLines) for a single-room move or resize.
/// Returns (null, const []) when neither interaction is active.
(Rect2D?, List<Segment>) _computeRoomGhostRect(
    _Interaction ia, List<Room> rooms, AppConfig config) {
  if (ia case final _MovingRoom m when m.didMove) {
    final delta =
        Point2D(m.mmCurrent.x - m.mmAnchor.x, m.mmCurrent.y - m.mmAnchor.y);
    final proposed = m.boundsAtStart.copyWith(
      x: m.boundsAtStart.x + delta.x,
      y: m.boundsAtStart.y + delta.y,
    );
    final others = rooms.where((r) => r.id != m.roomId).toList();
    final (snapped, lines) =
        SnapEngine.snapMoveRectWithLines(proposed, others, config);
    return (snapped, lines);
  }
  if (ia case final _Resizing r) {
    final delta =
        Point2D(r.mmCurrent.x - r.mmAnchor.x, r.mmCurrent.y - r.mmAnchor.y);
    return (HitTester.applyResize(r.boundsAtStart, r.handle, delta), const []);
  }
  return (null, const []);
}

/// Returns (ghostRects, snapLines) for a multi-room group move.
/// Returns (const [], const []) when not in a group-move.
(List<Rect2D>, List<Segment>) _computeAdditionalGhostRects(
    _Interaction ia, List<Room> rooms, AppConfig config) {
  if (ia case final _MovingRooms m when m.didMove) {
    final delta =
        Point2D(m.mmCurrent.x - m.mmAnchor.x, m.mmCurrent.y - m.mmAnchor.y);
    final primaryBounds = m.boundsAtStart[m.primaryRoomId]!;
    final proposed = primaryBounds.copyWith(
      x: primaryBounds.x + delta.x,
      y: primaryBounds.y + delta.y,
    );
    final others = rooms.where((r) => !m.roomIds.contains(r.id)).toList();
    final (snapped, lines) =
        SnapEngine.snapMoveRectWithLines(proposed, others, config);
    final dx = snapped.x - primaryBounds.x;
    final dy = snapped.y - primaryBounds.y;
    return ([
      for (final entry in m.boundsAtStart.entries)
        entry.value.copyWith(
          x: entry.value.x + dx,
          y: entry.value.y + dy,
        ),
    ], lines);
  }
  return (const [], const []);
}

// ─── Room rename dialog ───────────────────────────────────────────────────────

Future<void> _showRenameDialog(Room room, ToolCanvas canvas) async {
  final result = await showDialog<String>(
    context: canvas.context,
    builder: (ctx) => _RenameRoomDialog(initialLabel: room.label),
  );
  if (!canvas.mounted) return;
  if (result != null && result.trim().isNotEmpty) {
    canvas.execute(
        RenameRoomCommand(roomId: room.id, newLabel: result.trim()));
  }
}

class _RenameRoomDialog extends StatefulWidget {
  final String initialLabel;
  const _RenameRoomDialog({required this.initialLabel});

  @override
  State<_RenameRoomDialog> createState() => _RenameRoomDialogState();
}

class _RenameRoomDialogState extends State<_RenameRoomDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialLabel);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename room'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Room name'),
        onSubmitted: (_) => Navigator.of(context).pop(_ctrl.text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Rename'),
        ),
      ],
    );
  }
}
