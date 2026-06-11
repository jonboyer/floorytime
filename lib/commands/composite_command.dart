import '../models/floor_plan.dart';
import 'command.dart';

/// Wraps a list of [Command]s and executes them in order as a single undo entry.
///
/// All child commands are applied in sequence: the output of each becomes the
/// input of the next. If the list is empty, the plan is returned unchanged.
///
/// Use this for batch operations (e.g. "align selected rooms", "auto-distribute")
/// where multiple mutations should appear as one step in the undo history.
///
/// Example:
/// ```dart
/// canvas.execute(CompositeCommand([
///   MoveRoomCommand(roomId: a, ...),
///   MoveRoomCommand(roomId: b, ...),
/// ], 'Align rooms'));
/// ```
class CompositeCommand extends Command {
  final List<Command> commands;

  @override
  final String description;

  const CompositeCommand(this.commands, this.description);

  @override
  FloorPlan execute(FloorPlan current) =>
      commands.fold(current, (state, cmd) => cmd.execute(state));
}
