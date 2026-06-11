import '../models/floor_plan.dart';
import 'command.dart';
import '../utils/constants.dart';

/// A snapshot-based undo/redo stack.
///
/// Each entry stores the [FloorPlan] before and after a [Command] was applied.
/// This memento approach means commands only need [Command.execute] — there is
/// no [undo] method to implement per command.
class CommandHistory {
  final List<({FloorPlan before, FloorPlan after, String description})>
      _entries = [];
  int _cursor = -1;

  bool get canUndo => _cursor >= 0;
  bool get canRedo => _cursor < _entries.length - 1;

  /// Description of the command that would be undone, or null.
  String? get undoDescription =>
      canUndo ? _entries[_cursor].description : null;

  /// Description of the command that would be redone, or null.
  String? get redoDescription =>
      canRedo ? _entries[_cursor + 1].description : null;

  /// Number of commands that can currently be undone.
  int get undoCount => _cursor + 1;
  /// Number of commands that can currently be redone.
  int get redoCount => _entries.length - 1 - _cursor;

  /// Execute [command] against [current], push the snapshot, and return the
  /// new [FloorPlan].
  FloorPlan execute(Command command, FloorPlan current) {
    final after = command.execute(current);

    // Discard any redo history beyond the current cursor.
    if (_cursor < _entries.length - 1) {
      _entries.removeRange(_cursor + 1, _entries.length);
    }

    _entries.add((before: current, after: after, description: command.description));

    // Trim to the maximum history size.
    if (_entries.length > AppConstants.maxUndoHistory) {
      _entries.removeAt(0);
    } else {
      _cursor++;
    }

    return after;
  }

  /// Step back one entry and return the [before] snapshot.
  FloorPlan undo(FloorPlan current) {
    if (!canUndo) return current;
    final entry = _entries[_cursor];
    _cursor--;
    return entry.before;
  }

  /// Step forward one entry and return the [after] snapshot.
  FloorPlan redo(FloorPlan current) {
    if (!canRedo) return current;
    _cursor++;
    return _entries[_cursor].after;
  }

  /// Clear all history (e.g. after loading a new file).
  void clear() {
    _entries.clear();
    _cursor = -1;
  }
}
