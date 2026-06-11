import 'package:flutter/material.dart';

/// Canvas-specific colours that cannot be derived from the seed colour alone.
///
/// Attached to [ThemeData] as an extension so painters can access them by
/// calling [Theme.of(context).extension<FloorplanColors>()].
class FloorplanColors extends ThemeExtension<FloorplanColors> {
  final Color roomFill;
  final Color externalWallColor;
  final Color internalWallColor;
  final Color gridLineColor;
  final Color snapLineColor;
  final Color selectionColor;
  final Color dimensionTextColor;
  final Color canvasBackground;
  final Color softBoundaryColor;
  final Color doorColor;
  final Color windowColor;

  /// Low-opacity hue hints blended over [roomFill] to distinguish rooms
  /// visually when no explicit [Room.colorOverride] is set.
  ///
  /// The first entry (index 0) is transparent — no tint, raw [roomFill].
  /// Rooms are assigned a tint deterministically by hashing their ID modulo
  /// the list length, so adding entries here extends the palette without
  /// any code changes in the painter.
  final List<Color> roomTints;

  /// Default palette shared by light and dark themes.  At ~9 % opacity the
  /// hues read well over both [light.roomFill] and [dark.roomFill].
  static const List<Color> _defaultRoomTints = [
    Color(0x00000000), // no tint — original room fill
    Color(0x16FF8800), // amber
    Color(0x1600AA44), // green
    Color(0x160044EE), // blue
    Color(0x16AA00CC), // purple
    Color(0x16EE0044), // rose
    Color(0x1600AAAA), // teal
    Color(0x16888800), // olive
  ];

  const FloorplanColors({
    required this.roomFill,
    required this.externalWallColor,
    required this.internalWallColor,
    required this.gridLineColor,
    required this.snapLineColor,
    required this.selectionColor,
    required this.dimensionTextColor,
    required this.canvasBackground,
    required this.softBoundaryColor,
    required this.doorColor,
    required this.windowColor,
    this.roomTints = _defaultRoomTints,
  });

  static const FloorplanColors light = FloorplanColors(
    roomFill: Color(0xFFF5F0E8),
    externalWallColor: Color(0xFF3D2B1F),
    internalWallColor: Color(0xFF7A6248),
    gridLineColor: Color(0xFFDDD8CE),
    snapLineColor: Color(0xFF0288D1),
    selectionColor: Color(0xFF00796B),
    dimensionTextColor: Color(0xFF555555),
    canvasBackground: Color(0xFFECE8E0),
    softBoundaryColor: Color(0xFF888888),
    doorColor: Color(0xFF5D4037),
    windowColor: Color(0xFF1565C0),
  );

  static const FloorplanColors dark = FloorplanColors(
    roomFill: Color(0xFF2A2A2A),
    externalWallColor: Color(0xFFCCCCCC),
    internalWallColor: Color(0xFF999999),
    gridLineColor: Color(0xFF333333),
    snapLineColor: Color(0xFFFFD740),
    selectionColor: Color(0xFF00BCD4),
    dimensionTextColor: Color(0xFFAAAAAA),
    canvasBackground: Color(0xFF1A1A1A),
    softBoundaryColor: Color(0xFF888888),
    doorColor: Color(0xFFBCAAA4),
    windowColor: Color(0xFF4FC3F7),
  );

  factory FloorplanColors.fromBrightness(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  @override
  FloorplanColors copyWith({
    Color? roomFill,
    Color? externalWallColor,
    Color? internalWallColor,
    Color? gridLineColor,
    Color? snapLineColor,
    Color? selectionColor,
    Color? dimensionTextColor,
    Color? canvasBackground,
    Color? softBoundaryColor,
    Color? doorColor,
    Color? windowColor,
    List<Color>? roomTints,
  }) =>
      FloorplanColors(
        roomFill: roomFill ?? this.roomFill,
        externalWallColor: externalWallColor ?? this.externalWallColor,
        internalWallColor: internalWallColor ?? this.internalWallColor,
        gridLineColor: gridLineColor ?? this.gridLineColor,
        snapLineColor: snapLineColor ?? this.snapLineColor,
        selectionColor: selectionColor ?? this.selectionColor,
        dimensionTextColor: dimensionTextColor ?? this.dimensionTextColor,
        canvasBackground: canvasBackground ?? this.canvasBackground,
        softBoundaryColor: softBoundaryColor ?? this.softBoundaryColor,
        doorColor: doorColor ?? this.doorColor,
        windowColor: windowColor ?? this.windowColor,
        roomTints: roomTints ?? this.roomTints,
      );

  @override
  FloorplanColors lerp(FloorplanColors? other, double t) {
    if (other == null) return this;
    final len = roomTints.length < other.roomTints.length
        ? roomTints.length
        : other.roomTints.length;
    return FloorplanColors(
      roomFill: Color.lerp(roomFill, other.roomFill, t)!,
      externalWallColor:
          Color.lerp(externalWallColor, other.externalWallColor, t)!,
      internalWallColor:
          Color.lerp(internalWallColor, other.internalWallColor, t)!,
      gridLineColor: Color.lerp(gridLineColor, other.gridLineColor, t)!,
      snapLineColor: Color.lerp(snapLineColor, other.snapLineColor, t)!,
      selectionColor: Color.lerp(selectionColor, other.selectionColor, t)!,
      dimensionTextColor:
          Color.lerp(dimensionTextColor, other.dimensionTextColor, t)!,
      canvasBackground:
          Color.lerp(canvasBackground, other.canvasBackground, t)!,
      softBoundaryColor:
          Color.lerp(softBoundaryColor, other.softBoundaryColor, t)!,
      doorColor: Color.lerp(doorColor, other.doorColor, t)!,
      windowColor: Color.lerp(windowColor, other.windowColor, t)!,
      roomTints: [
        for (var i = 0; i < len; i++)
          Color.lerp(roomTints[i], other.roomTints[i], t)!,
      ],
    );
  }
}
