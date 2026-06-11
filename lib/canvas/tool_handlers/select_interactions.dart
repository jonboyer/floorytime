part of 'select_handler.dart';

// ─── Interaction state ────────────────────────────────────────────────────────
//
// Each subtype carries exactly the data it needs, so resetting is a single
// assignment (_ia = const _Idle()) rather than nulling 15 separate fields.

sealed class _Interaction {
  const _Interaction();
}

final class _Idle extends _Interaction {
  const _Idle();
}

/// Mixin for interaction states that track a pointer drag with a threshold
/// before [didMove] flips to true.  The five draggable subtypes all share
/// identical [onPointerMove] logic — this mixin centralises it.
mixin _Draggable {
  Offset get anchorScreen;
  Point2D get mmCurrent;
  set mmCurrent(Point2D v);
  bool get didMove;
  set didMove(bool v);

  void updateDrag(Point2D mm, Offset screen) {
    mmCurrent = mm;
    if ((screen - anchorScreen).distance > AppConstants.dragThresholdPx) {
      didMove = true;
    }
  }
}

final class _MovingRoom extends _Interaction with _Draggable {
  @override final Offset anchorScreen;
  final Point2D mmAnchor;
  @override Point2D mmCurrent; // mutated during drag
  @override bool didMove; // mutated during drag
  final String roomId;
  final Rect2D boundsAtStart;

  _MovingRoom({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.roomId,
    required this.boundsAtStart,
  })  : mmCurrent = mmAnchor,
        didMove = false;
}

final class _Resizing extends _Interaction {
  final Offset anchorScreen;
  final Point2D mmAnchor;
  Point2D mmCurrent; // mutated during drag
  final String roomId;
  final Rect2D boundsAtStart;
  final ResizeHandle handle;

  _Resizing({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.roomId,
    required this.boundsAtStart,
    required this.handle,
  }) : mmCurrent = mmAnchor;
}

final class _MovingDoor extends _Interaction with _Draggable {
  @override final Offset anchorScreen;
  final Point2D mmAnchor;
  @override Point2D mmCurrent; // mutated during drag
  @override bool didMove; // mutated during drag
  final String doorId;
  final Wall wall;
  final double widthMm; // actual door width for correct ghost + clamping

  _MovingDoor({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.doorId,
    required this.wall,
    required this.widthMm,
  })  : mmCurrent = mmAnchor,
        didMove = false;
}

final class _MovingWindow extends _Interaction with _Draggable {
  @override final Offset anchorScreen;
  final Point2D mmAnchor;
  @override Point2D mmCurrent; // mutated during drag
  @override bool didMove; // mutated during drag
  final String windowId;
  final Wall wall;
  final double widthMm; // actual window width for correct ghost + clamping

  _MovingWindow({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.windowId,
    required this.wall,
    required this.widthMm,
  })  : mmCurrent = mmAnchor,
        didMove = false;
}

final class _ResizingWindow extends _Interaction {
  final Offset anchorScreen;
  final Point2D mmAnchor;
  Point2D mmCurrent; // mutated during drag
  final String windowId;
  final Wall wall;
  final double widthMmAtStart;
  final double centerPosAtStart; // positionAlongWall at drag start
  final int handleIndex; // 0 = start endpoint, 1 = end endpoint

  _ResizingWindow({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.windowId,
    required this.wall,
    required this.widthMmAtStart,
    required this.centerPosAtStart,
    required this.handleIndex,
  }) : mmCurrent = mmAnchor;
}

final class _MovingRooms extends _Interaction with _Draggable {
  @override final Offset anchorScreen;
  final Point2D mmAnchor;
  @override Point2D mmCurrent; // mutated during drag
  @override bool didMove; // mutated during drag
  final Set<String> roomIds;
  final String primaryRoomId; // determines which room drives snapping
  final Map<String, Rect2D> boundsAtStart; // roomId → original bounds

  _MovingRooms({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.roomIds,
    required this.primaryRoomId,
    required this.boundsAtStart,
  })  : mmCurrent = mmAnchor,
        didMove = false;
}

/// Rubber-band (marquee) selection in progress.
final class _MarqueeSelecting extends _Interaction {
  final Point2D mmAnchor; // fixed corner (pointer-down position)
  Point2D mmCurrent; // moving corner (current cursor position)

  _MarqueeSelecting({required this.mmAnchor}) : mmCurrent = mmAnchor;
}

/// Dragging the whole zone body.
final class _MovingZone extends _Interaction with _Draggable {
  @override final Offset anchorScreen;
  final Point2D mmAnchor;
  @override Point2D mmCurrent;
  @override bool didMove;
  final String boundaryId;
  final List<Point2D> pointsAtStart;

  _MovingZone({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.boundaryId,
    required this.pointsAtStart,
  })  : mmCurrent = mmAnchor,
        didMove = false;
}

/// Dragging a single vertex of the selected zone.
final class _MovingZoneVertex extends _Interaction {
  final Offset anchorScreen;
  final Point2D mmAnchor;
  Point2D mmCurrent;
  final String boundaryId;
  final List<Point2D> pointsAtStart;
  final int vertexIndex;

  _MovingZoneVertex({
    required this.anchorScreen,
    required this.mmAnchor,
    required this.boundaryId,
    required this.pointsAtStart,
    required this.vertexIndex,
  }) : mmCurrent = mmAnchor;
}
