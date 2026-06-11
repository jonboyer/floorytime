import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/commands/command_history.dart';
import 'package:floorytime/commands/command.dart';
import 'package:floorytime/models/floor_plan.dart';
import 'package:floorytime/models/room.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/utils/constants.dart';

// Minimal command that appends a room with a known label, for easy assertions.
class _AddLabeledRoomCommand extends Command {
  final String label;
  _AddLabeledRoomCommand(this.label);

  @override
  FloorPlan execute(FloorPlan current) {
    final room = Room(
      label: label,
      bounds: const Rect2D(x: 0, y: 0, width: 1000, height: 1000),
    );
    final floor = current.activeFloor;
    final newFloor = floor.copyWith(rooms: [...floor.rooms, room]);
    return Command.replaceActiveFloor(current, newFloor);
  }

  @override
  String get description => 'Add $label';
}

FloorPlan _emptyPlan() => FloorPlan(floors: [Floor()]);

void main() {
  group('CommandHistory', () {
    test('starts with canUndo=false and canRedo=false', () {
      final h = CommandHistory();
      expect(h.canUndo, isFalse);
      expect(h.canRedo, isFalse);
    });

    test('after one execute, canUndo=true canRedo=false', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      h.execute(_AddLabeledRoomCommand('A'), plan);
      expect(h.canUndo, isTrue);
      expect(h.canRedo, isFalse);
    });

    test('execute returns new state', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final after = h.execute(_AddLabeledRoomCommand('Kitchen'), plan);
      expect(after.activeFloor.rooms.length, 1);
      expect(after.activeFloor.rooms.first.label, 'Kitchen');
    });

    test('undo restores prior state', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final after = h.execute(_AddLabeledRoomCommand('Kitchen'), plan);
      final undone = h.undo(after);
      expect(undone.activeFloor.rooms, isEmpty);
    });

    test('undo then canRedo=true', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final after = h.execute(_AddLabeledRoomCommand('A'), plan);
      h.undo(after);
      expect(h.canRedo, isTrue);
      expect(h.canUndo, isFalse);
    });

    test('redo restores undone state', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final after = h.execute(_AddLabeledRoomCommand('Kitchen'), plan);
      final undone = h.undo(after);
      final redone = h.redo(undone);
      expect(redone.activeFloor.rooms.length, 1);
      expect(redone.activeFloor.rooms.first.label, 'Kitchen');
    });

    test('new command after undo clears redo history', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final s1 = h.execute(_AddLabeledRoomCommand('A'), plan);
      final s0 = h.undo(s1);
      h.execute(_AddLabeledRoomCommand('B'), s0);
      expect(h.canRedo, isFalse);
    });

    test('multiple undos walk back through history', () {
      final h = CommandHistory();
      final s0 = _emptyPlan();
      final s1 = h.execute(_AddLabeledRoomCommand('A'), s0);
      final s2 = h.execute(_AddLabeledRoomCommand('B'), s1);
      final s3 = h.execute(_AddLabeledRoomCommand('C'), s2);

      final r2 = h.undo(s3); // removes C
      expect(r2.activeFloor.rooms.length, 2);
      final r1 = h.undo(r2); // removes B
      expect(r1.activeFloor.rooms.length, 1);
      final r0 = h.undo(r1); // removes A
      expect(r0.activeFloor.rooms, isEmpty);
      expect(h.canUndo, isFalse);
    });

    test('undo when empty returns current unchanged', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final result = h.undo(plan);
      expect(result, same(plan));
    });

    test('redo when empty returns current unchanged', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final result = h.redo(plan);
      expect(result, same(plan));
    });

    test('clear resets state', () {
      final h = CommandHistory();
      final plan = _emptyPlan();
      final after = h.execute(_AddLabeledRoomCommand('A'), plan);
      h.undo(after);
      h.clear();
      expect(h.canUndo, isFalse);
      expect(h.canRedo, isFalse);
    });

    group('trim — history bounded to maxUndoHistory', () {
      // Execute maxUndoHistory+1 commands; the oldest entry must be dropped.
      late CommandHistory h;
      late FloorPlan finalPlan;
      const limit = AppConstants.maxUndoHistory;

      setUp(() {
        h = CommandHistory();
        var plan = _emptyPlan();
        for (var i = 0; i < limit + 1; i++) {
          plan = h.execute(_AddLabeledRoomCommand('R$i'), plan);
        }
        finalPlan = plan;
      });

      test('undoCount is capped at maxUndoHistory', () {
        expect(h.undoCount, limit);
      });

      test('canRedo is false immediately after trim', () {
        expect(h.canRedo, isFalse);
      });

      test('undo from trimmed state returns correct prior state', () {
        final prev = h.undo(finalPlan);
        // finalPlan has limit+1 rooms (one per command); undo removes the last.
        expect(prev.activeFloor.rooms.length, limit);
      });

      test('undo can be called exactly maxUndoHistory times', () {
        var plan = finalPlan;
        for (var i = 0; i < limit; i++) {
          plan = h.undo(plan);
        }
        expect(h.canUndo, isFalse);
      });

      test('redo works after undo across the trim boundary', () {
        final prev = h.undo(finalPlan);
        final redone = h.redo(prev);
        // Redo re-applies the last command, restoring limit+1 rooms.
        expect(redone.activeFloor.rooms.length, limit + 1);
        expect(h.canRedo, isFalse);
      });
    });
  });
}
