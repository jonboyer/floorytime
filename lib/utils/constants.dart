/// App-wide constants that do not belong in user-configurable config.
class AppConstants {
  AppConstants._();

  /// Default canvas zoom: 0.08 px/mm gives a wide starting view.
  static const double defaultZoom = 0.08;

  /// Minimum zoom level (px/mm).
  /// 0.01 px/mm → ~80 m visible width on a 800 px canvas, enough for large
  /// reference drawings (A0 floor plans at 1:100 scale).
  static const double minZoom = 0.01;

  /// Maximum zoom level (px/mm).
  static const double maxZoom = 5.0;

  /// Zoom step per scroll tick.
  static const double zoomStep = 0.1;

  /// Minimum room dimension (mm) to be accepted when drawing.
  static const double minRoomSizeMm = 300.0;

  /// Maximum room dimension / plan coordinate (mm). 100 m in each direction.
  static const double maxRoomSizeMm = 100000.0;

  /// Minimum clear opening width (mm) for doors and windows.
  static const double minOpeningWidthMm = 100.0;

  /// Maximum undo/redo history entries.
  static const int maxUndoHistory = 100;

  /// Screen-space hit tolerance in logical pixels for wall/entity selection.
  static const double hitTolerancePx = 8.0;

  /// Screen-space size of resize handles in logical pixels.
  static const double resizeHandleSizePx = 8.0;

  /// Minimum pointer drag delta (px) before a move drag is initiated.
  static const double dragThresholdPx = 4.0;

  /// Tolerance for treating a length or coordinate difference as effectively
  /// zero (degenerate segment guard). Used in geometry and painter code.
  static const double degenerateEpsilonMm = 0.01;

  /// Tolerance for treating two room edges as adjacent / touching.
  /// Room edges within this distance are merged into a shared wall.
  /// Also used as the opening-attachment tolerance in [WallGenerator].
  static const double wallAdjacencyTolMm = 1.0;

  /// File extension used for save files.
  static const String saveFileExtension = 'ftyjson';

  /// Human-readable file type name shown in the save dialog.
  static const String saveFileTypeName = 'Floorytime Plan';
}
