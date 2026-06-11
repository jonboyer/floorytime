import 'command.dart';

class DeleteWindowCommand extends FloorCommand {
  final String windowId;

  const DeleteWindowCommand({required this.windowId});

  @override
  Floor modifyFloor(Floor floor) => floor.copyWith(
        windows: floor.windows.where((w) => w.id != windowId).toList(),
      );

  @override
  String get description => 'Delete window';
}
