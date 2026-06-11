import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../models/room.dart';

/// Draws a sun-hours badge in the centre of each room.
///
/// Rooms with zero hours show nothing. Rooms with ≥ 0.1 h show "X.Xh"
/// (one decimal place, or whole number if exact).
class SunHoursPainter extends CustomPainter {
  final List<Room> rooms;
  final Map<String, double> sunHours;
  final double zoom;
  final Offset panOffset;
  final bool isDark;

  const SunHoursPainter({
    required this.rooms,
    required this.sunHours,
    required this.zoom,
    required this.panOffset,
    required this.isDark,
  });

  static const _sunColor = Color(0xFFFFB300);

  @override
  void paint(Canvas canvas, Size size) {
    for (final room in rooms) {
      final hours = sunHours[room.id] ?? 0;
      if (hours < 0.1) continue;

      final b = room.bounds;
      final centerScreen = Offset(
        (b.x + b.width / 2) * zoom + panOffset.dx,
        (b.y + b.height / 2) * zoom + panOffset.dy,
      );

      final label = _fmt(hours);

      final tp = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(
              text: label,
              style: TextStyle(
                color: _sunColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.0,
                shadows: [
                  Shadow(
                    color: isDark ? Colors.black54 : Colors.white70,
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          ],
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final bgRect = Rect.fromCenter(
        center: centerScreen,
        width: tp.width + 12,
        height: tp.height + 6,
      );

      // Background pill
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(8)),
        Paint()
          ..color = (isDark ? Colors.black : Colors.white)
              .withValues(alpha: 0.65),
      );

      tp.paint(
        canvas,
        centerScreen - Offset(tp.width / 2, tp.height / 2),
      );
    }
  }

  static String _fmt(double h) {
    if (h == h.roundToDouble()) return '${h.round()}h';
    return '${h.toStringAsFixed(1)}h';
  }

  @override
  bool shouldRepaint(SunHoursPainter old) =>
      old.zoom != zoom ||
      old.panOffset != panOffset ||
      old.isDark != isDark ||
      !identical(old.rooms, rooms) ||
      !mapEquals(old.sunHours, sunHours);
}
