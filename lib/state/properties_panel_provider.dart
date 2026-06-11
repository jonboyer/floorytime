import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the properties panel is visible.
/// Session-only — not persisted.
final propertiesPanelVisibleProvider = StateProvider<bool>((ref) => true);
