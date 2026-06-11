import 'command.dart';
import '../models/floor_plan.dart';
import '../models/sun_sim_settings.dart';

class UpdateSunSimSettingsCommand extends Command {
  final SunSimSettings newSettings;

  const UpdateSunSimSettingsCommand(this.newSettings);

  @override
  FloorPlan execute(FloorPlan current) =>
      current.copyWith(sunSimSettings: newSettings);

  @override
  String get description => 'Update sun settings';
}
