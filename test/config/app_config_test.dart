import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/config/app_config.dart';
import 'package:floorytime/models/enums.dart';

void main() {
  group('AppConfig defaults', () {
    const cfg = AppConfig();

    test('has expected default wall thicknesses', () {
      expect(cfg.internalWallThicknessMm, 100);
      expect(cfg.externalWallThicknessMm, 200);
    });

    test('has expected default door and window widths', () {
      expect(cfg.doorWidthMm, 900);
      expect(cfg.windowWidthMm, 1200);
    });

    test('has expected default grid and snap tolerances', () {
      expect(cfg.gridSizeMm, 100);
      expect(cfg.snapToleranceMm, 150);
      expect(cfg.alignmentToleranceMm, 200);
    });

    test('default soft boundary style is dashed', () {
      expect(cfg.softBoundaryStyle, SoftBoundaryStyle.dashed);
    });
  });

  group('AppConfig.fromJson / toJson round-trip', () {
    test('round-trips all fields', () {
      const original = AppConfig(
        internalWallThicknessMm: 120,
        externalWallThicknessMm: 250,
        doorWidthMm: 800,
        windowWidthMm: 1000,
        gridSizeMm: 50,
        snapToleranceMm: 100,
        alignmentToleranceMm: 150,
        softBoundaryStyle: SoftBoundaryStyle.dotted,
        softBoundaryColor: '#FF0000',
        softBoundaryDashPattern: [4.0, 2.0],
        dimensionsVisible: false,
        defaultRoomLabel: 'Space',
      );

      final json = original.toJson();
      final restored = AppConfig.fromJson(json);

      expect(restored.internalWallThicknessMm, original.internalWallThicknessMm);
      expect(restored.externalWallThicknessMm, original.externalWallThicknessMm);
      expect(restored.doorWidthMm, original.doorWidthMm);
      expect(restored.windowWidthMm, original.windowWidthMm);
      expect(restored.gridSizeMm, original.gridSizeMm);
      expect(restored.snapToleranceMm, original.snapToleranceMm);
      expect(restored.alignmentToleranceMm, original.alignmentToleranceMm);
      expect(restored.softBoundaryStyle, original.softBoundaryStyle);
      expect(restored.softBoundaryColor, original.softBoundaryColor);
      expect(restored.softBoundaryDashPattern, original.softBoundaryDashPattern);
      expect(restored.dimensionsVisible, original.dimensionsVisible);
      expect(restored.defaultRoomLabel, original.defaultRoomLabel);
    });

    test('missing optional fields fall back to defaults', () {
      final cfg = AppConfig.fromJson({'internalWallThicknessMm': 80});
      expect(cfg.internalWallThicknessMm, 80);
      expect(cfg.externalWallThicknessMm, 200); // default
      expect(cfg.doorWidthMm, 900);             // default
    });

    test('unknown softBoundaryStyle falls back to dashed', () {
      final cfg = AppConfig.fromJson({'softBoundaryStyle': 'unknown_style'});
      expect(cfg.softBoundaryStyle, SoftBoundaryStyle.dashed);
    });
  });

  group('AppConfig.overriddenBy', () {
    test('null override returns self', () {
      const base = AppConfig(doorWidthMm: 900);
      final result = base.overriddenBy(null);
      expect(result.doorWidthMm, 900);
    });

    test('non-null override replaces all fields', () {
      const base = AppConfig(doorWidthMm: 900, gridSizeMm: 100);
      const override = AppConfig(doorWidthMm: 800, gridSizeMm: 50);
      final result = base.overriddenBy(override);
      expect(result.doorWidthMm, 800);
      expect(result.gridSizeMm, 50);
    });
  });

  group('AppConfig.copyWith', () {
    test('replaces only specified fields', () {
      const original = AppConfig(doorWidthMm: 900, gridSizeMm: 100);
      final copy = original.copyWith(doorWidthMm: 700);
      expect(copy.doorWidthMm, 700);
      expect(copy.gridSizeMm, 100); // unchanged
    });
  });
}
