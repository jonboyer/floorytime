class SunSimSettings {
  final double latitude;
  final double northAngleDeg;
  final double ceilingHeightMm;
  final bool compassLocked;

  const SunSimSettings({
    this.latitude = -36.9,
    this.northAngleDeg = 0.0,
    this.ceilingHeightMm = 2500.0,
    this.compassLocked = false,
  });

  factory SunSimSettings.fromJson(Map<String, dynamic> json) => SunSimSettings(
        latitude: (json['latitude'] as num?)?.toDouble() ?? -36.9,
        northAngleDeg: (json['northAngleDeg'] as num?)?.toDouble() ?? 0.0,
        ceilingHeightMm: (json['ceilingHeightMm'] as num?)?.toDouble() ?? 2500.0,
        compassLocked: json['compassLocked'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'northAngleDeg': northAngleDeg,
        'ceilingHeightMm': ceilingHeightMm,
        'compassLocked': compassLocked,
      };

  SunSimSettings copyWith({
    double? latitude,
    double? northAngleDeg,
    double? ceilingHeightMm,
    bool? compassLocked,
  }) =>
      SunSimSettings(
        latitude: latitude ?? this.latitude,
        northAngleDeg: northAngleDeg ?? this.northAngleDeg,
        ceilingHeightMm: ceilingHeightMm ?? this.ceilingHeightMm,
        compassLocked: compassLocked ?? this.compassLocked,
      );
}

/// Carries the sun simulation state needed to bake the overlay into an export.
class SunExportConfig {
  final SunSimSettings settings;
  final DateTime dateTime;
  const SunExportConfig({required this.settings, required this.dateTime});
}

const List<({String name, double latitude})> kNzCities = [
  (name: 'Whangarei', latitude: -35.7),
  (name: 'Auckland', latitude: -36.9),
  (name: 'Hamilton', latitude: -37.8),
  (name: 'Tauranga', latitude: -37.7),
  (name: 'Rotorua', latitude: -38.1),
  (name: 'Gisborne', latitude: -38.7),
  (name: 'New Plymouth', latitude: -39.1),
  (name: 'Napier', latitude: -39.5),
  (name: 'Whanganui', latitude: -39.9),
  (name: 'Palmerston North', latitude: -40.4),
  (name: 'Wellington', latitude: -41.3),
  (name: 'Nelson', latitude: -41.3),
  (name: 'Christchurch', latitude: -43.5),
  (name: 'Queenstown', latitude: -45.0),
  (name: 'Dunedin', latitude: -45.9),
  (name: 'Invercargill', latitude: -46.4),
];
