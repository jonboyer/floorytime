import 'command.dart';
import '../config/app_config.dart';
import '../models/floor_plan.dart';

/// Replaces the floor plan's per-document config with [newConfig].
/// Undo reverts to the previous config.
class UpdateConfigCommand extends Command {
  final AppConfig newConfig;

  const UpdateConfigCommand(this.newConfig);

  @override
  FloorPlan execute(FloorPlan current) => current.copyWith(config: newConfig);

  @override
  String get description => 'Update settings';
}
