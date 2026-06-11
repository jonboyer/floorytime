import 'command.dart';

class DeleteDoorCommand extends FloorCommand {
  final String doorId;

  const DeleteDoorCommand({required this.doorId});

  @override
  Floor modifyFloor(Floor floor) => floor.copyWith(
        doors: floor.doors.where((d) => d.id != doorId).toList(),
      );

  @override
  String get description => 'Delete door';
}
