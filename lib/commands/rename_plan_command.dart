import 'command.dart';
import '../models/floor_plan.dart';

/// Renames the floor plan document.
class RenamePlanCommand extends Command {
  final String newName;

  const RenamePlanCommand({required this.newName});

  @override
  FloorPlan execute(FloorPlan current) => current.copyWith(name: newName);

  @override
  String get description => 'Rename plan';
}
