import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/app.dart';
import 'package:floorytime/commands/add_soft_boundary_command.dart';
import 'package:floorytime/commands/update_soft_boundary_command.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/models/soft_boundary.dart';
import 'package:floorytime/state/canvas_state_provider.dart';
import 'package:floorytime/state/floor_plan_provider.dart';

// ── Helpers ────────────────────────────────────────────────────────────────────

ProviderContainer _containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Widget _app() => const ProviderScope(child: FloorytimeApp());

SoftBoundary _boundary({String label = 'Zone'}) => SoftBoundary(
      label: label,
      points: [const Point2D(0, 0), const Point2D(1000, 0)],
    );

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  group('Zone properties panel – label field', () {
    testWidgets('label field shows the boundary label on first open',
        (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      final b = _boundary(label: 'Living Area');
      ref.read(floorPlanProvider.notifier).execute(AddSoftBoundaryCommand(b));
      ref.read(canvasStateProvider.notifier).select(SoftBoundarySelection(b.id));
      await tester.pump();

      // The label text field must be pre-populated, not empty.
      expect(find.widgetWithText(TextField, 'Living Area'), findsOneWidget);
    });

    testWidgets('label field reflects undo – controller stays in sync',
        (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      final b = _boundary(label: 'Original');
      ref.read(floorPlanProvider.notifier).execute(AddSoftBoundaryCommand(b));
      ref.read(canvasStateProvider.notifier).select(SoftBoundarySelection(b.id));
      await tester.pump();

      // Rename via command (simulates what the panel itself does on submit).
      ref.read(floorPlanProvider.notifier).execute(
            UpdateSoftBoundaryCommand(boundaryId: b.id, label: 'Renamed'),
          );
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Renamed'), findsOneWidget);

      // Undo — controller must revert to 'Original'.
      ref.read(floorPlanProvider.notifier).undo();
      await tester.pump();
      expect(find.widgetWithText(TextField, 'Original'), findsOneWidget);
    });

    testWidgets('default label is Zone when boundary was added without a label',
        (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();

      final ref = _containerOf(tester);
      // SoftBoundary defaults label to 'Zone'.
      final b = SoftBoundary(points: [const Point2D(0, 0), const Point2D(500, 0)]);
      ref.read(floorPlanProvider.notifier).execute(AddSoftBoundaryCommand(b));
      ref.read(canvasStateProvider.notifier).select(SoftBoundarySelection(b.id));
      await tester.pump();

      expect(find.widgetWithText(TextField, 'Zone'), findsOneWidget);
    });
  });
}
