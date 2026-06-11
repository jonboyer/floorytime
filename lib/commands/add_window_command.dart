import 'command.dart';
import '../models/floor_window.dart';

class AddWindowCommand extends FloorCommand {
  final FloorWindow window;

  AddWindowCommand(this.window);

  @override
  Floor modifyFloor(Floor floor) =>
      floor.copyWith(windows: [...floor.windows, window]);

  @override
  String get description => 'Add window';
}
