import 'dart:math' show pi;

import 'package:flutter/material.dart';

/// Static drawing helpers shared by [FloorPlanPainter] and [OverlayPainter].
abstract final class CanvasPainterUtils {
  /// Draws [text] centred on [centre] in mm-space.
  static void paintCentredText(
    Canvas canvas,
    String text,
    Offset centre, {
    required double fontSize,
    required Color color,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(centre.dx - tp.width / 2, centre.dy - tp.height / 2));
  }

  /// Draws [text] centred on [centre], rotated −90° (reading bottom-to-top).
  static void paintRotatedText(
    Canvas canvas,
    String text,
    Offset centre, {
    required double fontSize,
    required Color color,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(-pi / 2);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  /// Formats [mm] as a compact string: metres when ≥ 1 000 mm, otherwise mm.
  /// e.g. 3 600 mm → "3.60m", 850 mm → "850mm".
  static String formatMm(double mm) {
    final m = mm / 1000;
    return m >= 1 ? '${m.toStringAsFixed(2)}m' : '${mm.toStringAsFixed(0)}mm';
  }

  /// Normalises [angle] (in radians) to the range [−π, π].
  ///
  /// Callers that compute a sweep as the difference of two [atan2] results get
  /// a value in (−2π, 2π); a single conditional is sufficient to bring it into
  /// range without a loop.
  static double normalizeAngle(double angle) {
    if (angle > pi) return angle - 2 * pi;
    if (angle < -pi) return angle + 2 * pi;
    return angle;
  }
}
