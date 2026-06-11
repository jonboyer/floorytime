import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/export/svg_exporter.dart';
import 'package:floorytime/export/png_exporter.dart';
import 'package:floorytime/models/floor.dart';
import 'package:floorytime/models/floor_plan.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';

const _exporter = SvgExporter();

Room _room(String id, {required double x, required double y, required double w, required double h}) =>
    Room(id: id, label: 'Room', bounds: Rect2D(x: x, y: y, width: w, height: h));

FloorPlan _plan(List<Room> rooms) =>
    FloorPlan(floors: [Floor(rooms: rooms)]);

/// Parses the SVG viewBox attribute and returns (width, height) in mm.
(double, double) _svgDimensions(Uint8List bytes) {
  final svg = utf8.decode(bytes);
  // Match: viewBox="0 0 2600.000 1600.000"
  final match = RegExp(r'viewBox="0 0 ([0-9.]+) ([0-9.]+)"').firstMatch(svg);
  if (match == null) throw StateError('No viewBox found in SVG:\n$svg');
  return (double.parse(match.group(1)!), double.parse(match.group(2)!));
}

void main() {
  group('SvgExporter – empty plan', () {
    test('returns empty bytes for empty plan', () async {
      final bytes = await _exporter.export(_plan([]));
      expect(bytes, isEmpty);
    });
  });

  group('SvgExporter – bounds / padding (T7)', () {
    const padding = 300.0; // must match SvgExporter._paddingMm

    test('single room at origin: SVG dimensions include 300 mm padding each side', () async {
      final bytes = await _exporter.export(_plan([
        _room('r1', x: 0, y: 0, w: 2000, h: 1000),
      ]));
      final (w, h) = _svgDimensions(bytes);
      expect(w, closeTo(2000 + 2 * padding, 1.0)); // 2600
      expect(h, closeTo(1000 + 2 * padding, 1.0)); // 1600
    });

    test('single room at negative coordinates: dimensions match positive-origin equivalent', () async {
      // Shifting the room does not change total size.
      final bytesNeg = await _exporter.export(_plan([
        _room('r1', x: -1000, y: -500, w: 2000, h: 1000),
      ]));
      final bytesPos = await _exporter.export(_plan([
        _room('r1', x: 0, y: 0, w: 2000, h: 1000),
      ]));
      final dimNeg = _svgDimensions(bytesNeg);
      final dimPos = _svgDimensions(bytesPos);
      expect(dimNeg.$1, closeTo(dimPos.$1, 1.0));
      expect(dimNeg.$2, closeTo(dimPos.$2, 1.0));
    });

    test('two rooms far apart: bounding box spans both with 300 mm padding', () async {
      // Room A at (0,0) 1000×1000, Room B at (3000,2000) 1000×1000.
      // Bounding box: x∈[0,4000], y∈[0,3000] → 4000×3000.
      final bytes = await _exporter.export(_plan([
        _room('a', x: 0, y: 0, w: 1000, h: 1000),
        _room('b', x: 3000, y: 2000, w: 1000, h: 1000),
      ]));
      final (w, h) = _svgDimensions(bytes);
      expect(w, closeTo(4000 + 2 * padding, 1.0)); // 4600
      expect(h, closeTo(3000 + 2 * padding, 1.0)); // 3600
    });

    test('padding of 300 mm is at least the SVG dimension label offset (200 mm)', () {
      // The SVG exporter places dimension labels 200 mm outside room edges.
      // 300 mm padding must exceed this so labels are not clipped.
      expect(padding, greaterThan(200.0));
    });

    test('single-room plan: SVG is non-empty', () async {
      final bytes = await _exporter.export(_plan([
        _room('r1', x: 0, y: 0, w: 1000, h: 1000),
      ]));
      expect(bytes, isNotEmpty);
    });
  });

  group('SvgExporter – SVG content sanity checks', () {
    test('output starts with XML declaration', () async {
      final bytes = await _exporter.export(_plan([
        _room('r1', x: 0, y: 0, w: 1000, h: 1000),
      ]));
      final svg = utf8.decode(bytes);
      expect(svg, startsWith('<?xml'));
    });

    test('output contains svg element', () async {
      final bytes = await _exporter.export(_plan([
        _room('r1', x: 0, y: 0, w: 1000, h: 1000),
      ]));
      final svg = utf8.decode(bytes);
      expect(svg, contains('<svg'));
      expect(svg, contains('</svg>'));
    });

    test('room label appears in output', () async {
      final room = Room(
        id: 'r1',
        label: 'Kitchen',
        bounds: const Rect2D(x: 0, y: 0, width: 1000, height: 1000),
      );
      final bytes = await _exporter.export(_plan([room]));
      final svg = utf8.decode(bytes);
      expect(svg, contains('Kitchen'));
    });

    test('special characters in label are XML-escaped', () async {
      final room = Room(
        id: 'r1',
        label: 'A & B <test>',
        bounds: const Rect2D(x: 0, y: 0, width: 1000, height: 1000),
      );
      final bytes = await _exporter.export(_plan([room]));
      final svg = utf8.decode(bytes);
      expect(svg, contains('A &amp; B &lt;test&gt;'));
      expect(svg, isNot(contains('<test>')));
    });
  });

  group('PngExporter – empty plan', () {
    test('returns empty bytes for empty plan', () async {
      final bytes = await const PngExporter().export(_plan([]));
      expect(bytes, isEmpty);
    });
  });
}
