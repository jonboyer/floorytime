import 'dart:math';

class SolarPosition {
  final double altitudeDeg;
  final double azimuthDeg;

  const SolarPosition({required this.altitudeDeg, required this.azimuthDeg});

  bool get isAboveHorizon => altitudeDeg > 0;
}

abstract final class SolarCalculator {
  static SolarPosition calculate(double latitudeDeg, DateTime dateTime) {
    final n = _dayOfYear(dateTime);
    final t = dateTime.hour + dateTime.minute / 60.0 + dateTime.second / 3600.0;

    final phi = latitudeDeg * pi / 180;
    final deltaRad = 23.45 * sin((360 / 365 * (n - 81)) * pi / 180) * pi / 180;
    final H = (15 * (t - 12)) * pi / 180;

    final sinAlpha = sin(phi) * sin(deltaRad) + cos(phi) * cos(deltaRad) * cos(H);
    final alpha = asin(sinAlpha.clamp(-1.0, 1.0));
    final cosAlpha = cos(alpha);

    double thetaRad;
    if (cosAlpha < 1e-9) {
      thetaRad = 0;
    } else {
      final cosTheta = (sin(deltaRad) - sin(alpha) * sin(phi)) / (cosAlpha * cos(phi));
      thetaRad = acos(cosTheta.clamp(-1.0, 1.0));
    }
    if (H > 0) thetaRad = 2 * pi - thetaRad;

    return SolarPosition(
      altitudeDeg: alpha * 180 / pi,
      azimuthDeg: thetaRad * 180 / pi,
    );
  }

  /// Returns the sun's direction vector in plan mm-space as `(dx, dy)`.
  ///
  /// [azimuthDeg] is the solar azimuth (0° = north, 90° = east).
  /// [northAngleDeg] is the plan's north angle (degrees CW from plan-up to true north).
  static ({double dx, double dy}) sunDirection(
      double azimuthDeg, double northAngleDeg) {
    final theta = azimuthDeg * pi / 180;
    final north = northAngleDeg * pi / 180;
    final sunE = sin(theta);
    final sunN = cos(theta);
    final px = sunE * cos(north) + sunN * sin(north);
    final py = -(sunE * sin(north) - sunN * cos(north));
    return (dx: px, dy: -py);
  }

  static int _dayOfYear(DateTime dt) =>
      dt.difference(DateTime(dt.year, 1, 1)).inDays + 1;
}
