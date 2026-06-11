import '../models/enums.dart';

/// User-configurable settings. Stored inside [FloorPlan] and overlaid on
/// the defaults loaded from assets/config/default_config.json.
class AppConfig {
  final double internalWallThicknessMm;
  final double externalWallThicknessMm;
  final double doorWidthMm;
  final double windowWidthMm;
  final double gridSizeMm;
  final double snapToleranceMm;
  final double alignmentToleranceMm;
  final SoftBoundaryStyle softBoundaryStyle;
  final String softBoundaryColor;
  final List<double> softBoundaryDashPattern;
  final bool dimensionsVisible;
  final String defaultRoomLabel;

  const AppConfig({
    this.internalWallThicknessMm = 100,
    this.externalWallThicknessMm = 200,
    this.doorWidthMm = 900,
    this.windowWidthMm = 1200,
    this.gridSizeMm = 100,
    this.snapToleranceMm = 150,
    this.alignmentToleranceMm = 200,
    this.softBoundaryStyle = SoftBoundaryStyle.dashed,
    this.softBoundaryColor = '#888888',
    this.softBoundaryDashPattern = const [8.0, 4.0],
    this.dimensionsVisible = true,
    this.defaultRoomLabel = 'Room',
  });

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
        internalWallThicknessMm:
            (json['internalWallThicknessMm'] as num?)?.toDouble() ?? 100,
        externalWallThicknessMm:
            (json['externalWallThicknessMm'] as num?)?.toDouble() ?? 200,
        doorWidthMm: (json['doorWidthMm'] as num?)?.toDouble() ?? 900,
        windowWidthMm: (json['windowWidthMm'] as num?)?.toDouble() ?? 1200,
        gridSizeMm: (json['gridSizeMm'] as num?)?.toDouble() ?? 100,
        snapToleranceMm:
            (json['snapToleranceMm'] as num?)?.toDouble() ?? 150,
        alignmentToleranceMm:
            (json['alignmentToleranceMm'] as num?)?.toDouble() ?? 200,
        softBoundaryStyle:
            _parseSoftBoundaryStyle(json['softBoundaryStyle'] as String?),
        softBoundaryColor:
            json['softBoundaryColor'] as String? ?? '#888888',
        softBoundaryDashPattern:
            (json['softBoundaryDashPattern'] as List<dynamic>?)
                    ?.map((e) => (e as num).toDouble())
                    .toList() ??
                const [8.0, 4.0],
        dimensionsVisible: json['dimensionsVisible'] as bool? ?? true,
        defaultRoomLabel:
            json['defaultRoomLabel'] as String? ?? 'Room',
      );

  Map<String, dynamic> toJson() => {
        'internalWallThicknessMm': internalWallThicknessMm,
        'externalWallThicknessMm': externalWallThicknessMm,
        'doorWidthMm': doorWidthMm,
        'windowWidthMm': windowWidthMm,
        'gridSizeMm': gridSizeMm,
        'snapToleranceMm': snapToleranceMm,
        'alignmentToleranceMm': alignmentToleranceMm,
        'softBoundaryStyle': softBoundaryStyle.name,
        'softBoundaryColor': softBoundaryColor,
        'softBoundaryDashPattern': softBoundaryDashPattern,
        'dimensionsVisible': dimensionsVisible,
        'defaultRoomLabel': defaultRoomLabel,
      };

  /// Returns [replacement] if non-null, otherwise returns this config unchanged.
  ///
  /// Use [copyWith] for selective field overrides.
  AppConfig overriddenBy(AppConfig? replacement) => replacement ?? this;

  AppConfig copyWith({
    double? internalWallThicknessMm,
    double? externalWallThicknessMm,
    double? doorWidthMm,
    double? windowWidthMm,
    double? gridSizeMm,
    double? snapToleranceMm,
    double? alignmentToleranceMm,
    SoftBoundaryStyle? softBoundaryStyle,
    String? softBoundaryColor,
    List<double>? softBoundaryDashPattern,
    bool? dimensionsVisible,
    String? defaultRoomLabel,
  }) =>
      AppConfig(
        internalWallThicknessMm:
            internalWallThicknessMm ?? this.internalWallThicknessMm,
        externalWallThicknessMm:
            externalWallThicknessMm ?? this.externalWallThicknessMm,
        doorWidthMm: doorWidthMm ?? this.doorWidthMm,
        windowWidthMm: windowWidthMm ?? this.windowWidthMm,
        gridSizeMm: gridSizeMm ?? this.gridSizeMm,
        snapToleranceMm: snapToleranceMm ?? this.snapToleranceMm,
        alignmentToleranceMm:
            alignmentToleranceMm ?? this.alignmentToleranceMm,
        softBoundaryStyle: softBoundaryStyle ?? this.softBoundaryStyle,
        softBoundaryColor: softBoundaryColor ?? this.softBoundaryColor,
        softBoundaryDashPattern:
            softBoundaryDashPattern ?? this.softBoundaryDashPattern,
        dimensionsVisible: dimensionsVisible ?? this.dimensionsVisible,
        defaultRoomLabel: defaultRoomLabel ?? this.defaultRoomLabel,
      );

  static SoftBoundaryStyle _parseSoftBoundaryStyle(String? value) {
    switch (value) {
      case 'dotted':
        return SoftBoundaryStyle.dotted;
      case 'coloured':
        return SoftBoundaryStyle.coloured;
      case 'hatched':
        return SoftBoundaryStyle.hatched;
      default:
        return SoftBoundaryStyle.dashed;
    }
  }
}
