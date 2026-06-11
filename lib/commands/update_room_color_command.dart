import 'command.dart';

class UpdateRoomColorCommand extends FloorCommand {
  final String roomId;
  final String? colorOverride;

  const UpdateRoomColorCommand({required this.roomId, this.colorOverride});

  @override
  Floor modifyFloor(Floor floor) => FloorCommand.updateRoom(
        floor,
        roomId,
        (r) => r.copyWith(
          colorOverride: colorOverride,
          clearColorOverride: colorOverride == null,
        ),
      );

  @override
  String get description =>
      colorOverride != null ? 'Set room colour' : 'Clear room colour';
}
