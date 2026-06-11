import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the room layers panel is visible.
/// Session-only — not persisted.
final layersPanelVisibleProvider = StateProvider<bool>((ref) => false);
