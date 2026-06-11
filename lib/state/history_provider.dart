import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../commands/command.dart';
import '../commands/command_history.dart';
import '../models/floor_plan.dart';

/// Exposes whether undo/redo are available and what would be undone/redone.
class HistoryState {
  final bool canUndo;
  final bool canRedo;
  final String? undoDescription;
  final String? redoDescription;
  final int undoCount;
  final int redoCount;

  const HistoryState({
    this.canUndo = false,
    this.canRedo = false,
    this.undoDescription,
    this.redoDescription,
    this.undoCount = 0,
    this.redoCount = 0,
  });
}

final historyProvider =
    StateNotifierProvider<HistoryNotifier, HistoryState>(
  (ref) => HistoryNotifier(),
);

class HistoryNotifier extends StateNotifier<HistoryState> {
  final CommandHistory _history = CommandHistory();

  HistoryNotifier() : super(const HistoryState());

  FloorPlan execute(Command command, FloorPlan current) {
    final result = _history.execute(command, current);
    _sync();
    return result;
  }

  FloorPlan undo(FloorPlan current) {
    final result = _history.undo(current);
    _sync();
    return result;
  }

  FloorPlan redo(FloorPlan current) {
    final result = _history.redo(current);
    _sync();
    return result;
  }

  void clear() {
    _history.clear();
    _sync();
  }

  void _sync() {
    state = HistoryState(
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
      undoDescription: _history.undoDescription,
      redoDescription: _history.redoDescription,
      undoCount: _history.undoCount,
      redoCount: _history.redoCount,
    );
  }
}
