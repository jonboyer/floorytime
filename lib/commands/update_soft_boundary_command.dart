import 'command.dart';
import '../models/enums.dart';
import '../utils/list_extensions.dart';

/// Updates the label, style, and/or colour override of a soft boundary in place.
class UpdateSoftBoundaryCommand extends FloorCommand {
  final String boundaryId;

  /// New display label. Null means keep the existing value.
  final String? label;

  /// Null means keep the existing value; set [clearStyleOverride] to remove it.
  final SoftBoundaryStyle? styleOverride;
  final bool clearStyleOverride;

  /// Hex colour string (e.g. '#FF0000'). Null means keep the existing value;
  /// set [clearColorOverride] to revert to the global config colour.
  final String? colorOverride;
  final bool clearColorOverride;

  /// Fill style for the zone interior. Null means keep existing;
  /// set [clearFillStyleOverride] to remove fill entirely.
  final ZoneFillStyle? fillStyleOverride;
  final bool clearFillStyleOverride;

  const UpdateSoftBoundaryCommand({
    required this.boundaryId,
    this.label,
    this.styleOverride,
    this.clearStyleOverride = false,
    this.colorOverride,
    this.clearColorOverride = false,
    this.fillStyleOverride,
    this.clearFillStyleOverride = false,
  });

  @override
  Floor modifyFloor(Floor floor) {
    final idx = floor.softBoundaries.indexById(boundaryId);
    if (idx == -1) return floor;
    final updated = floor.softBoundaries[idx].copyWith(
      label: label,
      styleOverride: styleOverride,
      clearStyleOverride: clearStyleOverride,
      colorOverride: colorOverride,
      clearColorOverride: clearColorOverride,
      fillStyleOverride: fillStyleOverride,
      clearFillStyleOverride: clearFillStyleOverride,
    );
    return floor.copyWith(
      softBoundaries: List.of(floor.softBoundaries)..[idx] = updated,
    );
  }

  @override
  String get description => 'Update zone';
}
