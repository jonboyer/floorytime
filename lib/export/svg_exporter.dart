import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../canvas/hit_tester.dart';
import '../canvas/wall_generator.dart';
import '../models/door.dart';
import '../models/enums.dart';
import '../models/floor_plan.dart';
import '../models/floor_window.dart';
import '../models/geometry.dart';
import '../models/room.dart';
import '../models/wall.dart';
import '../utils/geometry_utils.dart';
import 'exporter_utils.dart';
import 'floor_plan_exporter.dart';
import '../models/sun_sim_settings.dart';

/// Exports a [FloorPlan] as an SVG file.
///
/// Coordinates are emitted in real-world millimetres so the file opens
/// correctly in vector editors and CAD tools without rescaling.
/// The colour palette matches [FloorplanColors.light].
class SvgExporter implements FloorPlanExporter {
  const SvgExporter();

  @override
  String get mimeType => 'image/svg+xml';

  @override
  String get fileExtension => 'svg';

  @override
  String get label => 'SVG Vector';

  // ── Colour constants (FloorplanColors.light) ───────────────────────────────
  static const String _extWallColor = '#3D2B1F';
  static const String _intWallColor = '#7A6248';
  static const String _doorColor = '#5D4037';
  static const String _windowColor = '#1565C0';
  static const String _textColor = '#555555';
  static const String _zoneColor = '#888888';
  static const Color _baseRoomFill = Color(0xFFF5F0E8);

  static const List<Color> _roomTints = [
    Color(0x00000000),
    Color(0x16FF8800),
    Color(0x1600AA44),
    Color(0x160044EE),
    Color(0x16AA00CC),
    Color(0x16EE0044),
    Color(0x1600AAAA),
    Color(0x16888800),
  ];

  @override
  Future<Uint8List> export(FloorPlan plan) async {
    final floor = plan.activeFloor;
    final config = plan.config;
    final rooms = floor.rooms;
    if (rooms.isEmpty) return Uint8List(0);

    final walls = WallGenerator.generate(floor, config.internalWallThicknessMm, config.externalWallThicknessMm);

    final (left, top, right, bottom) = ExporterUtils.roomBounds(rooms, 300.0);

    final widthMm = right - left;
    final heightMm = bottom - top;
    final dx = -left; // translation to shift plan coords to SVG origin
    final dy = -top;

    final buf = StringBuffer();
    buf.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buf.writeln('<svg xmlns="http://www.w3.org/2000/svg"');
    buf.writeln('     width="${_f(widthMm)}mm" height="${_f(heightMm)}mm"');
    buf.writeln('     viewBox="0 0 ${_f(widthMm)} ${_f(heightMm)}">');
    buf.writeln('<rect width="${_f(widthMm)}" height="${_f(heightMm)}" fill="white"/>');

    buf.writeln('<g transform="translate(${_f(dx)} ${_f(dy)})">');

    // ── Rooms ─────────────────────────────────────────────────────────────────
    buf.writeln('<g id="rooms">');
    for (final room in rooms) {
      final b = room.bounds;
      final fill = _roomFillHex(room);
      buf.writeln(
        '<rect x="${_f(b.x)}" y="${_f(b.y)}" width="${_f(b.width)}" height="${_f(b.height)}" fill="$fill"/>',
      );
    }
    buf.writeln('</g>');

    // ── Soft boundaries ───────────────────────────────────────────────────────
    if (floor.softBoundaries.isNotEmpty) {
      buf.writeln('<g id="zones" font-family="sans-serif">');
      for (final zone in floor.softBoundaries) {
        if (zone.points.length < 2) continue;
        final pts =
            zone.points.map((p) => '${_f(p.x)},${_f(p.y)}').join(' ');
        if (zone.points.length >= 3) {
          buf.writeln(
            '<polygon points="$pts"'
            ' fill="$_zoneColor" fill-opacity="0.07"'
            ' stroke="$_zoneColor" stroke-width="40" stroke-opacity="0.6"'
            ' stroke-dasharray="200 100"/>',
          );
        } else {
          buf.writeln(
            '<polyline points="$pts" fill="none"'
            ' stroke="$_zoneColor" stroke-width="40" stroke-opacity="0.6"'
            ' stroke-dasharray="200 100"/>',
          );
        }
        if (zone.label.isNotEmpty) {
          double cx = 0, cy = 0;
          final pts2 = (zone.points.first == zone.points.last &&
                  zone.points.length > 1)
              ? zone.points.sublist(0, zone.points.length - 1)
              : zone.points;
          for (final p in pts2) { cx += p.x; cy += p.y; }
          cx /= pts2.length;
          cy /= pts2.length;
          buf.writeln(
            '<text x="${_f(cx)}" y="${_f(cy)}"'
            ' text-anchor="middle" dominant-baseline="middle"'
            ' font-size="150" fill="$_zoneColor" fill-opacity="0.85">'
            '${_esc(zone.label)}</text>',
          );
        }
      }
      buf.writeln('</g>');
    }

    // ── Walls, doors and windows ──────────────────────────────────────────────
    buf.writeln('<g id="walls">');
    for (final wall in walls) {
      final wallColor =
          wall.rendersAsInternal ? _intWallColor : _extWallColor;
      final thick = wall.thickness;
      final seg = wall.segment;
      final wallLength = seg.length;
      if (wallLength < 0.01) continue;

      if (wall.doors.isEmpty && wall.windows.isEmpty) {
        buf.writeln(
          '<line x1="${_f(seg.start.x)}" y1="${_f(seg.start.y)}"'
          ' x2="${_f(seg.end.x)}" y2="${_f(seg.end.y)}"'
          ' stroke="$wallColor" stroke-width="${_f(thick)}"'
          ' stroke-linecap="square"/>',
        );
      } else {
        final gaps = _openingGaps(wall.doors, wall.windows, wallLength);
        double pos = 0;
        for (final (from, to) in gaps) {
          if (from - pos > 0.5) {
            final p1 = _ptAlong(seg, pos / wallLength);
            final p2 = _ptAlong(seg, from / wallLength);
            buf.writeln(
              '<line x1="${_f(p1.$1)}" y1="${_f(p1.$2)}"'
              ' x2="${_f(p2.$1)}" y2="${_f(p2.$2)}"'
              ' stroke="$wallColor" stroke-width="${_f(thick)}"/>',
            );
          }
          if (to > pos) pos = to;
        }
        if (wallLength - pos > 0.5) {
          final p1 = _ptAlong(seg, pos / wallLength);
          buf.writeln(
            '<line x1="${_f(p1.$1)}" y1="${_f(p1.$2)}"'
            ' x2="${_f(seg.end.x)}" y2="${_f(seg.end.y)}"'
            ' stroke="$wallColor" stroke-width="${_f(thick)}"/>',
          );
        }

        for (final door in wall.doors) {
          _writeDoor(buf, door, wall);
        }
        for (final window in wall.windows) {
          _writeWindow(buf, window, wall);
        }
      }
    }
    buf.writeln('</g>');

    // ── Labels & dimensions ───────────────────────────────────────────────────
    buf.writeln('<g id="labels" font-family="sans-serif">');
    const dimOffset = 200.0; // mm from room edge to dimension text
    for (final room in rooms) {
      final b = room.bounds;
      if (room.isLabelVisible) {
        final lx = b.x + b.width / 2 + room.labelOffset.x;
        final ly = b.y + b.height / 2 + room.labelOffset.y;
        buf.writeln(
          '<text x="${_f(lx)}" y="${_f(ly)}"'
          ' text-anchor="middle" dominant-baseline="middle"'
          ' font-size="250" font-weight="bold" fill="$_textColor">'
          '${_esc(room.label)}</text>',
        );
        buf.writeln(
          '<text x="${_f(lx)}" y="${_f(ly + 320)}"'
          ' text-anchor="middle" dominant-baseline="middle"'
          ' font-size="120" fill="$_textColor" fill-opacity="0.5">'
          '${_esc(_formatArea(b.area))}</text>',
        );
      }

      if (config.dimensionsVisible) {
        // Width label below room.
        final bx = b.x + b.width / 2;
        final by = b.y + b.height + dimOffset;
        buf.writeln(
          '<text x="${_f(bx)}" y="${_f(by)}"'
          ' text-anchor="middle" dominant-baseline="middle"'
          ' font-size="160" fill="$_textColor" fill-opacity="0.75">'
          '${_esc(_formatMm(b.width))}</text>',
        );
        // Height label to the right, rotated −90°.
        final rx = b.x + b.width + dimOffset;
        final ry = b.y + b.height / 2;
        buf.writeln(
          '<text x="${_f(rx)}" y="${_f(ry)}"'
          ' text-anchor="middle" dominant-baseline="middle"'
          ' font-size="160" fill="$_textColor" fill-opacity="0.75"'
          ' transform="rotate(-90 ${_f(rx)} ${_f(ry)})">'
          '${_esc(_formatMm(b.height))}</text>',
        );
      }
    }
    buf.writeln('</g>');

    buf.writeln('</g>'); // end translate group
    buf.writeln('</svg>');

    return Uint8List.fromList(utf8.encode(buf.toString()));
  }

  @override
  Future<Uint8List> exportFromContext(FloorPlan plan, BuildContext context) =>
      export(plan);

  @override
  FloorPlanExporter withSunConfig(SunExportConfig? config) => this;

  // ── Door writers ───────────────────────────────────────────────────────────

  void _writeDoor(StringBuffer buf, Door door, Wall wall) {
    if (door.type == DoorType.sliding) {
      _writeSlidingDoor(buf, door, wall);
    } else {
      _writeHingedDoor(buf, door, wall);
    }
  }

  void _writeHingedDoor(StringBuffer buf, Door door, Wall wall) {
    final geo = HitTester.computeDoorGeo(door, wall.segment);
    if (geo == null) return;

    final r = door.widthMm;
    // The arc runs from the free end of the opening to the leaf end.
    // startAngle is measured from the hinge to the free end.
    final ax1 = geo.hinge.x + r * cos(geo.startAngle);
    final ay1 = geo.hinge.y + r * sin(geo.startAngle);
    final ax2 = geo.leafEnd.x;
    final ay2 = geo.leafEnd.y;
    final largeArc = geo.sweepAngle.abs() > pi ? 1 : 0;
    // sweep-flag=1 → clockwise in SVG (y-down), same convention as Flutter.
    final sweepFlag = geo.sweepAngle > 0 ? 1 : 0;

    buf.writeln(
      '<g stroke="$_doorColor" stroke-width="50" fill="none"'
      ' stroke-linecap="round">',
    );
    buf.writeln(
      '<line x1="${_f(geo.hinge.x)}" y1="${_f(geo.hinge.y)}"'
      ' x2="${_f(ax2)}" y2="${_f(ay2)}"/>',
    );
    buf.writeln(
      '<path d="M ${_f(ax1)} ${_f(ay1)}'
      ' A ${_f(r)} ${_f(r)} 0 $largeArc $sweepFlag'
      ' ${_f(ax2)} ${_f(ay2)}"/>',
    );
    buf.writeln('</g>');
  }

  void _writeSlidingDoor(StringBuffer buf, Door door, Wall wall) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final center = basis.pointAt(wall.segment, door.positionAlongWall);
    final hw = door.widthMm / 2;
    final sx = center.x - hw * basis.wdx;
    final sy = center.y - hw * basis.wdy;
    final ex = center.x + hw * basis.wdx;
    final ey = center.y + hw * basis.wdy;
    final trackMm = wall.thickness * 0.6;
    final ox = trackMm * basis.pdx;
    final oy = trackMm * basis.pdy;

    final double p1x, p1y, p2x, p2y;
    if (door.swing == DoorSwing.left) {
      p1x = sx; p1y = sy;
      p2x = center.x; p2y = center.y;
    } else {
      p1x = center.x; p1y = center.y;
      p2x = ex; p2y = ey;
    }

    buf.writeln('<g stroke="$_doorColor" stroke-width="40">');
    buf.writeln(
      '<line x1="${_f(sx + ox)}" y1="${_f(sy + oy)}"'
      ' x2="${_f(ex + ox)}" y2="${_f(ey + oy)}" fill="none"/>',
    );
    buf.writeln(
      '<line x1="${_f(sx)}" y1="${_f(sy)}"'
      ' x2="${_f(ex)}" y2="${_f(ey)}" fill="none"/>',
    );
    buf.writeln(
      '<line x1="${_f(sx)}" y1="${_f(sy)}"'
      ' x2="${_f(sx + ox)}" y2="${_f(sy + oy)}" fill="none"/>',
    );
    buf.writeln(
      '<line x1="${_f(ex)}" y1="${_f(ey)}"'
      ' x2="${_f(ex + ox)}" y2="${_f(ey + oy)}" fill="none"/>',
    );
    buf.writeln(
      '<polygon'
      ' points="${_f(p1x)},${_f(p1y)} ${_f(p2x)},${_f(p2y)}'
      ' ${_f(p2x + ox)},${_f(p2y + oy)} ${_f(p1x + ox)},${_f(p1y + oy)}"'
      ' fill="$_doorColor" fill-opacity="0.7" stroke-opacity="0.4"/>',
    );
    buf.writeln('</g>');
  }

  void _writeWindow(StringBuffer buf, FloorWindow window, Wall wall) {
    final basis = GeometryUtils.wallBasis(wall.segment);
    if (basis == null) return;

    final center = basis.pointAt(wall.segment, window.positionAlongWall);
    final hw = window.widthMm / 2;
    final ht = wall.thickness / 2;

    final osx = center.x - hw * basis.wdx;
    final osy = center.y - hw * basis.wdy;
    final oex = center.x + hw * basis.wdx;
    final oey = center.y + hw * basis.wdy;

    buf.writeln('<g stroke="$_windowColor" stroke-linecap="butt">');
    for (final sign in [-1.0, 1.0]) {
      final offX = sign * ht * basis.pdx;
      final offY = sign * ht * basis.pdy;
      buf.writeln(
        '<line x1="${_f(osx + offX)}" y1="${_f(osy + offY)}"'
        ' x2="${_f(oex + offX)}" y2="${_f(oey + offY)}"'
        ' stroke-width="40"/>',
      );
    }
    // Glass centre line (thinner).
    buf.writeln(
      '<line x1="${_f(osx)}" y1="${_f(osy)}"'
      ' x2="${_f(oex)}" y2="${_f(oey)}"'
      ' stroke-width="20" stroke-opacity="0.6"/>',
    );
    buf.writeln('</g>');
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  static String _f(double v) => v.toStringAsFixed(3);

  static String _roomFillHex(Room room) {
    final idx = room.id.hashCode.abs() % _roomTints.length;
    final blended = Color.alphaBlend(_roomTints[idx], _baseRoomFill);
    return _colorHex(blended);
  }

  static String _colorHex(Color c) {
    final r = (c.r * 255.0).round().clamp(0, 255);
    final g = (c.g * 255.0).round().clamp(0, 255);
    final b = (c.b * 255.0).round().clamp(0, 255);
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static List<(double, double)> _openingGaps(
    List<Door> doors,
    List<FloorWindow> windows,
    double wallLength,
  ) {
    final gaps = <(double, double)>[];
    for (final d in doors) {
      final c = d.positionAlongWall * wallLength;
      final hw = d.widthMm / 2;
      gaps.add((max(0.0, c - hw), min(wallLength, c + hw)));
    }
    for (final w in windows) {
      final c = w.positionAlongWall * wallLength;
      final hw = w.widthMm / 2;
      gaps.add((max(0.0, c - hw), min(wallLength, c + hw)));
    }
    gaps.sort((a, b) => a.$1.compareTo(b.$1));
    return gaps;
  }

  static (double, double) _ptAlong(Segment seg, double t) => (
        seg.start.x + (seg.end.x - seg.start.x) * t,
        seg.start.y + (seg.end.y - seg.start.y) * t,
      );

  static String _formatMm(double mm) {
    final m = mm / 1000;
    return m >= 1 ? '${m.toStringAsFixed(2)}m' : '${mm.toStringAsFixed(0)}mm';
  }

  static String _formatArea(double mm2) =>
      '${(mm2 / 1e6).toStringAsFixed(2)} m²';
}
