import '../models/identifiable.dart';

/// Lookup helpers for lists of [Identifiable] entities.
extension IdentifiableListExt<T extends Identifiable> on List<T> {
  /// Returns the first element whose [Identifiable.id] equals [id], or null.
  T? byId(String id) => where((e) => e.id == id).firstOrNull;

  /// Returns the index of the first element whose [Identifiable.id] equals
  /// [id], or -1 if not found.
  int indexById(String id) => indexWhere((e) => e.id == id);
}
