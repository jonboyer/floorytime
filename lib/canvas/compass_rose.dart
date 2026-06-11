import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../commands/update_sun_sim_settings_command.dart';
import '../state/floor_plan_provider.dart';
import '../state/sun_sim_provider.dart';
import '../utils/solar_calculator.dart';

class CompassRose extends ConsumerStatefulWidget {
  const CompassRose({super.key});

  @override
  ConsumerState<CompassRose> createState() => _CompassRoseState();
}

class _CompassRoseState extends ConsumerState<CompassRose> {
  bool _isDragging = false;

  static const double _roseSize = 80.0;
  static const double _lockButtonSize = 22.0;
  static const double _totalSize = _roseSize + _lockButtonSize - 8.0;

  void _onPanStart(DragStartDetails _) {
    setState(() => _isDragging = true);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    const center = Offset(_roseSize / 2, _roseSize / 2);
    final dx = d.localPosition.dx - center.dx;
    final dy = d.localPosition.dy - center.dy;
    if (dx.abs() < 3 && dy.abs() < 3) return;
    var angle = atan2(dx, -dy) * 180 / pi;
    if (angle < 0) angle += 360;
    ref.read(sunSimProvider.notifier).setNorthAngleLive(angle);
  }

  void _onPanEnd(DragEndDetails _) {
    final live = ref.read(sunSimProvider).northAngleLive;
    if (live != null) {
      final settings = ref.read(floorPlanProvider).sunSimSettings;
      ref
          .read(floorPlanProvider.notifier)
          .execute(UpdateSunSimSettingsCommand(
            settings.copyWith(northAngleDeg: live),
          ));
      ref.read(sunSimProvider.notifier).clearNorthAngleLive();
    }
    setState(() => _isDragging = false);
  }

  void _toggleLock() {
    final settings = ref.read(floorPlanProvider).sunSimSettings;
    ref
        .read(floorPlanProvider.notifier)
        .execute(UpdateSunSimSettingsCommand(
          settings.copyWith(compassLocked: !settings.compassLocked),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(floorPlanProvider.select((p) => p.sunSimSettings));
    final sunState = ref.watch(sunSimProvider);
    final northAngle =
        sunState.northAngleLive ?? settings.northAngleDeg;

    final solar =
        SolarCalculator.calculate(settings.latitude, sunState.dateTime);
    final double? sunAzimuth =
        solar.isAboveHorizon ? solar.azimuthDeg : null;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SizedBox(
      width: _totalSize,
      height: _totalSize,
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: settings.compassLocked ? null : _onPanStart,
            onPanUpdate: settings.compassLocked ? null : _onPanUpdate,
            onPanEnd: settings.compassLocked ? null : _onPanEnd,
            child: CustomPaint(
              painter: _CompassRosePainter(
                northAngleDeg: northAngle,
                sunAzimuthDeg: sunAzimuth,
                compassLocked: settings.compassLocked,
                isDragging: _isDragging,
                isDark: isDark,
              ),
              size: const Size(_roseSize, _roseSize),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Tooltip(
              message: settings.compassLocked
                  ? 'Unlock compass (allows rotation)'
                  : 'Lock compass (prevents accidental rotation)',
              waitDuration: const Duration(milliseconds: 600),
              child: GestureDetector(
                onTap: _toggleLock,
                child: Container(
                  width: _lockButtonSize,
                  height: _lockButtonSize,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.65)
                        : Colors.white.withValues(alpha: 0.80),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    settings.compassLocked ? Icons.lock : Icons.lock_open,
                    size: 11,
                    color: settings.compassLocked
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Painter ───────────────────────────────────────────────────────────────────

class _CompassRosePainter extends CustomPainter {
  final double northAngleDeg;
  final double? sunAzimuthDeg;
  final bool compassLocked;
  final bool isDragging;
  final bool isDark;

  const _CompassRosePainter({
    required this.northAngleDeg,
    required this.sunAzimuthDeg,
    required this.compassLocked,
    required this.isDragging,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    final bgColor = isDark
        ? Colors.black.withValues(alpha: 0.70)
        : Colors.white.withValues(alpha: 0.82);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.25)
        : Colors.black.withValues(alpha: 0.18);
    final tickColor = isDark
        ? Colors.white.withValues(alpha: 0.50)
        : Colors.black.withValues(alpha: 0.40);
    final labelColor = isDark
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.75);
    final nArrowColor = isDragging
        ? Colors.orangeAccent
        : (isDark ? Colors.white : Colors.black87);

    // Background
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = bgColor,
    );
    if (isDragging) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.orangeAccent.withValues(alpha: 0.15)
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Cardinal ticks
    final tickPaint = Paint()
      ..color = tickColor
      ..strokeWidth = 1.5;
    for (int i = 0; i < 4; i++) {
      final angle = northAngleDeg + i * 90.0;
      final dir = _dir(angle);
      canvas.drawLine(
        center + dir * (radius - 10),
        center + dir * (radius - 4),
        tickPaint,
      );
    }

    // S/E/W labels (small)
    for (final (label, offsetDeg) in [('S', 180.0), ('E', 90.0), ('W', 270.0)]) {
      final dir = _dir(northAngleDeg + offsetDeg);
      _drawLabel(canvas, center + dir * (radius - 16), label, 9.0, labelColor);
    }

    // N arrow
    final nDir = _dir(northAngleDeg);
    final nTip = center + nDir * (radius - 6);
    final nBase = center - nDir * (radius * 0.35);
    _drawArrow(canvas, nBase, nTip, nArrowColor, strokeWidth: 2.5, headLen: 8);

    // N label (bold, at tip)
    _drawLabel(canvas, nTip + nDir * 8, 'N', 11.0, nArrowColor, bold: true);

    // Sun direction arrow
    if (sunAzimuthDeg != null) {
      final sunDir = _dir(northAngleDeg + sunAzimuthDeg!);
      final sunTip = center + sunDir * (radius * 0.65);
      _drawArrow(
        canvas,
        center,
        sunTip,
        const Color(0xFFFFB300),
        strokeWidth: 2.0,
        headLen: 6,
      );
    }

    // Center dot
    canvas.drawCircle(
      center,
      2.5,
      Paint()..color = nArrowColor.withValues(alpha: 0.8),
    );
  }

  static Offset _dir(double angleDeg) {
    final rad = angleDeg * pi / 180;
    return Offset(sin(rad), -cos(rad));
  }

  static void _drawArrow(
    Canvas canvas,
    Offset from,
    Offset to,
    Color color, {
    double strokeWidth = 2.0,
    double headLen = 7.0,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(from, to, paint);

    final dir = (to - from);
    final length = dir.distance;
    if (length < 1) return;
    final unit = dir / length;
    final perp = Offset(-unit.dy, unit.dx);
    final headBase = to - unit * headLen;
    final headWidth = headLen * 0.5;
    final path = Path()
      ..moveTo(to.dx, to.dy)
      ..lineTo((headBase + perp * headWidth).dx, (headBase + perp * headWidth).dy)
      ..lineTo((headBase - perp * headWidth).dx, (headBase - perp * headWidth).dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  static void _drawLabel(
    Canvas canvas,
    Offset position,
    String text,
    double fontSize,
    Color color, {
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, position - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_CompassRosePainter old) =>
      old.northAngleDeg != northAngleDeg ||
      old.sunAzimuthDeg != sunAzimuthDeg ||
      old.compassLocked != compassLocked ||
      old.isDragging != isDragging ||
      old.isDark != isDark;
}
