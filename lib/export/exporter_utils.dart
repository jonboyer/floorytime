import 'dart:math';

import '../models/room.dart';

abstract final class ExporterUtils {
  /// Bounding box of [rooms] expanded by [paddingMm] on all sides.
  ///
  /// Requires [rooms] to be non-empty; callers must guard against empty lists.
  static (double left, double top, double right, double bottom) roomBounds(
    List<Room> rooms,
    double paddingMm,
  ) {
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final r in rooms) {
      left = min(left, r.bounds.x);
      top = min(top, r.bounds.y);
      right = max(right, r.bounds.x + r.bounds.width);
      bottom = max(bottom, r.bounds.y + r.bounds.height);
    }
    return (left - paddingMm, top - paddingMm, right + paddingMm, bottom + paddingMm);
  }
}
