import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Draws horizontal (top) and vertical (left) measurement rulers along the
/// canvas edges, showing the mm-space scale at the current zoom and pan.
class RulerPainter extends CustomPainter {
  final double zoom;
  final Offset panOffset;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;

  /// Width/height of each ruler strip in logical pixels.
  static const double rulerSize = 20.0;

  const RulerPainter({
    required this.zoom,
    required this.panOffset,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
  });

  // ── Tick interval logic ────────────────────────────────────────────────────

  /// Returns the smallest "nice" interval (mm) where `interval * zoom >= minSpacingPx`.
  static double _niceInterval(double zoom, {double minSpacingPx = 48}) {
    final minMm = minSpacingPx / zoom;
    const steps = <int>[
      1, 2, 5, 10, 20, 50, 100, 200, 500,
      1000, 2000, 5000, 10000, 20000, 50000, 100000,
    ];
    for (final s in steps) {
      if (s >= minMm) return s.toDouble();
    }
    return 200000;
  }

  // ── Label formatting ───────────────────────────────────────────────────────

  static String _formatLabel(double mm) {
    if (mm == 0) return '0';
    final abs = mm.abs();
    if (abs >= 1000) {
      final m = mm / 1000;
      final s = m.toStringAsFixed(1);
      return s.endsWith('.0') ? '${m.truncate()}m' : '${s}m';
    }
    return mm.toStringAsFixed(0);
  }

  // ── Paint ──────────────────────────────────────────────────────────────────

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = backgroundColor;
    final tickPaint = Paint()
      ..color = foregroundColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.0;
    final borderPaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1.0;

    final textStyle = TextStyle(
      color: foregroundColor.withValues(alpha: 0.75),
      fontSize: 8.5,
      height: 1.0,
    );

    final interval = _niceInterval(zoom);
    final subInterval = interval / 5;
    final drawSub = subInterval * zoom >= 5.0;

    // ── Corner block ─────────────────────────────────────────────────────────
    canvas.drawRect(const Rect.fromLTWH(0, 0, rulerSize, rulerSize), bgPaint);

    // ── Horizontal ruler (top strip) ─────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(rulerSize, 0, size.width - rulerSize, rulerSize),
      bgPaint,
    );
    canvas.drawLine(const Offset(0, rulerSize), Offset(size.width, rulerSize), borderPaint);
    canvas.drawLine(const Offset(rulerSize, 0), Offset(rulerSize, size.height), borderPaint);

    final mmLeft = -panOffset.dx / zoom;
    final mmRight = (size.width - panOffset.dx) / zoom;

    if (drawSub) {
      var s = (mmLeft / subInterval).ceil() * subInterval;
      while (s <= mmRight) {
        final sx = s * zoom + panOffset.dx;
        if (sx >= rulerSize && sx <= size.width) {
          canvas.drawLine(Offset(sx, rulerSize - 4), Offset(sx, rulerSize - 1), tickPaint);
        }
        s += subInterval;
      }
    }

    {
      var mm = (mmLeft / interval).ceil() * interval;
      while (mm <= mmRight) {
        final sx = mm * zoom + panOffset.dx;
        if (sx >= rulerSize && sx <= size.width) {
          canvas.drawLine(Offset(sx, rulerSize - 8), Offset(sx, rulerSize - 1), tickPaint);
          final label = _formatLabel(mm);
          final tp = TextPainter(
            text: TextSpan(text: label, style: textStyle),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: interval * zoom - 3);
          tp.paint(canvas, Offset(sx + 2, 1.5));
        }
        mm += interval;
      }
    }

    // ── Vertical ruler (left strip) ───────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(0, rulerSize, rulerSize, size.height - rulerSize),
      bgPaint,
    );

    final mmTop = -panOffset.dy / zoom;
    final mmBottom = (size.height - panOffset.dy) / zoom;

    if (drawSub) {
      var s = (mmTop / subInterval).ceil() * subInterval;
      while (s <= mmBottom) {
        final sy = s * zoom + panOffset.dy;
        if (sy >= rulerSize && sy <= size.height) {
          canvas.drawLine(Offset(rulerSize - 4, sy), Offset(rulerSize - 1, sy), tickPaint);
        }
        s += subInterval;
      }
    }

    {
      var mm = (mmTop / interval).ceil() * interval;
      while (mm <= mmBottom) {
        final sy = mm * zoom + panOffset.dy;
        if (sy >= rulerSize && sy <= size.height) {
          canvas.drawLine(Offset(rulerSize - 8, sy), Offset(rulerSize - 1, sy), tickPaint);
          final label = _formatLabel(mm);
          final tp = TextPainter(
            text: TextSpan(text: label, style: textStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          // Rotate −90° so the text reads bottom-to-top along the ruler.
          canvas.save();
          canvas.translate(rulerSize / 2, sy);
          canvas.rotate(-math.pi / 2);
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
          canvas.restore();
        }
        mm += interval;
      }
    }
  }

  @override
  bool shouldRepaint(RulerPainter old) =>
      zoom != old.zoom ||
      panOffset != old.panOffset ||
      backgroundColor != old.backgroundColor ||
      foregroundColor != old.foregroundColor;
}
