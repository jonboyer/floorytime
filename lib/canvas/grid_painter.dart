import 'package:flutter/material.dart';
import '../theme/floorplan_colors.dart';

class GridPainter extends CustomPainter {
  final double zoom;
  final Offset panOffset;
  final double gridSizeMm;
  final FloorplanColors colors;

  const GridPainter({
    required this.zoom,
    required this.panOffset,
    required this.gridSizeMm,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = colors.canvasBackground,
    );

    // Apply the mm-space transform: all drawing is in mm after this.
    canvas.save();
    canvas.translate(panOffset.dx, panOffset.dy);
    canvas.scale(zoom, zoom);

    // Visible mm bounds.
    final left = -panOffset.dx / zoom;
    final top = -panOffset.dy / zoom;
    final right = (size.width - panOffset.dx) / zoom;
    final bottom = (size.height - panOffset.dy) / zoom;

    final px = 1.0 / zoom; // 1 logical pixel in mm-space.
    final minorPaint = Paint()
      ..color = colors.gridLineColor
      ..strokeWidth = px;

    final majorPaint = Paint()
      ..color = colors.gridLineColor.withValues(alpha:0.6)
      ..strokeWidth = px * 1.5;

    // Vertical lines.
    final firstXIdx = (left / gridSizeMm).floor();
    final lastXIdx = (right / gridSizeMm).ceil();
    for (var i = firstXIdx; i <= lastXIdx; i++) {
      final x = i * gridSizeMm;
      final paint = i % 10 == 0 ? majorPaint : minorPaint;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), paint);
    }

    // Horizontal lines.
    final firstYIdx = (top / gridSizeMm).floor();
    final lastYIdx = (bottom / gridSizeMm).ceil();
    for (var i = firstYIdx; i <= lastYIdx; i++) {
      final y = i * gridSizeMm;
      final paint = i % 10 == 0 ? majorPaint : minorPaint;
      canvas.drawLine(Offset(left, y), Offset(right, y), paint);
    }

    // Origin marker (cross at 0,0).
    final originPaint = Paint()
      ..color = colors.gridLineColor.withValues(alpha:0.8)
      ..strokeWidth = px * 2;
    const originSizeMm = 500.0;
    canvas.drawLine(
      const Offset(-originSizeMm, 0),
      const Offset(originSizeMm, 0),
      originPaint,
    );
    canvas.drawLine(
      const Offset(0, -originSizeMm),
      const Offset(0, originSizeMm),
      originPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(GridPainter old) =>
      zoom != old.zoom ||
      panOffset != old.panOffset ||
      gridSizeMm != old.gridSizeMm ||
      !identical(colors, old.colors);
}
