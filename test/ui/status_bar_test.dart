import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/app.dart';
import 'package:floorytime/commands/add_room_command.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/state/canvas_state_provider.dart';
import 'package:floorytime/state/floor_plan_provider.dart'; // ignore: unused_import (used via FloorPlanNotifier)
import 'package:floorytime/utils/constants.dart';

// Retrieves the Riverpod container from the widget tree so tests can drive
// providers directly without needing pointer events.
ProviderContainer _containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Widget _app() => const ProviderScope(child: FloorytimeApp());

void main() {
  group('Status bar – initial state', () {
    testWidgets('shows default zoom percentage', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final expectedPct = (AppConstants.defaultZoom * 100).round(); // 50
      expect(find.text('$expectedPct%'), findsOneWidget);
    });

    testWidgets('shows 0.0 m² with no rooms', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      expect(find.text('0.0 m²'), findsOneWidget);
    });

    testWidgets('no cursor text shown before canvas hover', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      expect(find.textContaining('x:'), findsNothing);
      expect(find.textContaining('y:'), findsNothing);
    });
  });

  group('Status bar – area updates with rooms', () {
    testWidgets('shows correct area after adding a 5000×4000 room',
        (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      ref.read(floorPlanProvider.notifier).execute(
            AddRoomCommand(
              Room(
                label: 'Big Room',
                bounds: const Rect2D(x: 0, y: 0, width: 5000, height: 4000),
              ),
            ),
          );
      await tester.pump();

      // 5000 × 4000 = 20 000 000 mm² = 20.0 m²
      expect(find.text('20.0 m²'), findsOneWidget);
    });

    testWidgets('area sums multiple rooms', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      // 3000×2000 + 1000×1000 = 7 000 000 mm² = 7.0 m²
      ref.read(floorPlanProvider.notifier).execute(AddRoomCommand(
            Room(
                label: 'A',
                bounds: const Rect2D(x: 0, y: 0, width: 3000, height: 2000)),
          ));
      ref.read(floorPlanProvider.notifier).execute(AddRoomCommand(
            Room(
                label: 'B',
                bounds: const Rect2D(x: 3000, y: 0, width: 1000, height: 1000)),
          ));
      await tester.pump();

      expect(find.text('7.0 m²'), findsOneWidget);
    });

    testWidgets('area updates after room is deleted', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);

      // Add two rooms.
      final roomA = Room(
          label: 'A',
          bounds: const Rect2D(x: 0, y: 0, width: 2000, height: 2000));
      final roomB = Room(
          label: 'B',
          bounds: const Rect2D(x: 2000, y: 0, width: 1000, height: 1000));
      ref.read(floorPlanProvider.notifier).execute(AddRoomCommand(roomA));
      ref.read(floorPlanProvider.notifier).execute(AddRoomCommand(roomB));
      await tester.pump();
      // 4 000 000 + 1 000 000 = 5.0 m²
      expect(find.text('5.0 m²'), findsOneWidget);

      // Undo the second room add.
      ref.read(floorPlanProvider.notifier).undo();
      await tester.pump();
      // Only 4 000 000 mm² = 4.0 m² remains.
      expect(find.text('4.0 m²'), findsOneWidget);
    });
  });

  group('Status bar – zoom display', () {
    testWidgets('zoom label updates when zoom changes', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();
      expect(find.text('50%'), findsOneWidget);

      // Drive zoom to 1.0 px/mm (100%) via the notifier.
      final ref = _containerOf(tester);
      ref.read(canvasStateProvider.notifier).zoom(2.0, Offset.zero);
      await tester.pump();

      // 0.5 × 2.0 = 1.0 → 100%.
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('50%'), findsNothing);
    });

    testWidgets('zoom label clamps at maximum', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      // Apply a very large zoom factor to hit the max (5.0 px/mm → 500%).
      ref.read(canvasStateProvider.notifier).zoom(1000.0, Offset.zero);
      await tester.pump();

      final maxPct = (AppConstants.maxZoom * 100).round(); // 500
      expect(find.text('$maxPct%'), findsOneWidget);
    });
  });
}
