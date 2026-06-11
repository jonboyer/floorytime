import 'package:flutter_riverpod/flutter_riverpod.dart';

class SaveState {
  /// Path of the last successful save/load, or null if never saved.
  final String? lastSavedPath;

  /// True when the plan has been modified since the last save/load.
  final bool isDirty;

  const SaveState({this.lastSavedPath, this.isDirty = false});

  SaveState copyWith({String? lastSavedPath, bool? isDirty}) => SaveState(
        lastSavedPath: lastSavedPath ?? this.lastSavedPath,
        isDirty: isDirty ?? this.isDirty,
      );
}

final saveStateProvider =
    StateNotifierProvider<SaveStateNotifier, SaveState>(
  (_) => SaveStateNotifier(),
);

class SaveStateNotifier extends StateNotifier<SaveState> {
  SaveStateNotifier() : super(const SaveState());

  /// Call after any edit (execute / undo / redo).
  void markDirty() {
    if (!state.isDirty) state = state.copyWith(isDirty: true);
  }

  /// Call after a successful save or load, passing the file path.
  void markSaved(String path) {
    state = SaveState(lastSavedPath: path, isDirty: false);
  }

  /// Call when the user starts a new plan.
  void reset() {
    state = const SaveState();
  }
}
