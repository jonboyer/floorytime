/// Marks a model class as having a stable string identity.
///
/// Implemented by [Room], [Wall], [Door], [FloorWindow], and [SoftBoundary]
/// so that [List<Identifiable>.byId] and [List<Identifiable>.indexById]
/// extensions work uniformly across all entity types.
abstract interface class Identifiable {
  String get id;
}
