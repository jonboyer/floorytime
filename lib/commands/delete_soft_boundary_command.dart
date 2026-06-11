import 'command.dart';

class DeleteSoftBoundaryCommand extends FloorCommand {
  final String boundaryId;

  const DeleteSoftBoundaryCommand({required this.boundaryId});

  @override
  Floor modifyFloor(Floor floor) => floor.copyWith(
        softBoundaries:
            floor.softBoundaries.where((b) => b.id != boundaryId).toList(),
      );

  @override
  String get description => 'Delete zone';
}
