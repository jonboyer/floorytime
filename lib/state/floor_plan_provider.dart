import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../commands/command.dart';
import '../models/floor_plan.dart';
import 'history_provider.dart';
import 'save_state_provider.dart';

final floorPlanProvider =
    StateNotifierProvider<FloorPlanNotifier, FloorPlan>(
  (ref) => FloorPlanNotifier(ref),
);

class FloorPlanNotifier extends StateNotifier<FloorPlan> {
  final Ref _ref;

  FloorPlanNotifier(this._ref) : super(FloorPlan());

  /// Execute [command], push a snapshot to history, and update state.
  void execute(Command command) {
    final newPlan =
        _ref.read(historyProvider.notifier).execute(command, state);
    state = newPlan;
    _ref.read(saveStateProvider.notifier).markDirty();
  }

  /// Step back one command.
  void undo() {
    final newPlan = _ref.read(historyProvider.notifier).undo(state);
    state = newPlan;
    _ref.read(saveStateProvider.notifier).markDirty();
  }

  /// Step forward one command.
  void redo() {
    final newPlan = _ref.read(historyProvider.notifier).redo(state);
    state = newPlan;
    _ref.read(saveStateProvider.notifier).markDirty();
  }

  /// Replace the current plan (e.g. after loading from file).
  /// Clears undo/redo history.
  void load(FloorPlan plan) {
    _ref.read(historyProvider.notifier).clear();
    state = plan;
  }

  /// Replace state without recording history (e.g. ephemeral UI updates).
  void replace(FloorPlan plan) {
    state = plan;
  }
}
