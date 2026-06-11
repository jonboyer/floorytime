import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import 'tool_handler.dart';
import 'tool_handlers/draw_boundary_handler.dart';
import 'tool_handlers/draw_room_handler.dart';
import 'tool_handlers/measure_handler.dart';
import 'tool_handlers/place_door_handler.dart';
import 'tool_handlers/place_window_handler.dart';
import 'tool_handlers/select_handler.dart';

// ─── ToolRegistration ─────────────────────────────────────────────────────────

/// Bundles everything that describes a tool in one place:
/// its handler, toolbar icon/tooltip, and keyboard shortcut.
class ToolRegistration {
  /// The [ToolMode] value this registration corresponds to.
  final ToolMode mode;

  /// The handler instance (created once, reused for the app lifetime).
  final ToolHandler handler;

  /// Icon shown on the toolbar button.
  final IconData icon;

  /// Tooltip for the toolbar button (include the shortcut hint here,
  /// e.g. `'Select  (S)'`).
  final String tooltip;

  /// Key that activates this tool when pressed without modifiers, or null.
  final LogicalKeyboardKey? shortcutKey;

  /// Short label shown in the keyboard-shortcuts dialog (e.g. `'S'`).
  /// Null if the tool has no shortcut or should not appear in the table.
  final String? shortcutLabel;

  /// Description shown next to [shortcutLabel] in the shortcuts dialog.
  final String? shortcutDescription;

  /// If true, the toolbar renders a divider above this button.
  final bool showDividerBefore;

  const ToolRegistration({
    required this.mode,
    required this.handler,
    required this.icon,
    required this.tooltip,
    this.shortcutKey,
    this.shortcutLabel,
    this.shortcutDescription,
    this.showDividerBefore = false,
  });
}

// ─── ToolRegistry ─────────────────────────────────────────────────────────────

/// Centralised registry of every tool in the application.
///
/// **Adding a new tool** requires three steps:
/// 1. Add a value to [ToolMode] in `models/enums.dart`.
/// 2. Create a `ToolHandler` subclass in `canvas/tool_handlers/`.
/// 3. Call [register] with a [ToolRegistration] — either in [ToolRegistry.create]
///    for built-ins, or externally before the provider is first read for plugins.
///
/// The toolbar, keyboard shortcuts, and help dialog all derive their content
/// from this registry — no further edits are needed.
class ToolRegistry {
  ToolRegistry();

  final List<ToolRegistration> _registrations = [];

  /// All currently registered tools, in registration order.
  List<ToolRegistration> get registrations => List.unmodifiable(_registrations);

  /// Adds [registration] to the registry.
  ///
  /// Asserts (debug mode) that no other tool is already registered for the
  /// same [ToolMode], preventing accidental duplicates.
  void register(ToolRegistration registration) {
    assert(
      !_registrations.any((r) => r.mode == registration.mode),
      'Tool mode ${registration.mode} is already registered.',
    );
    _registrations.add(registration);
  }

  /// Creates the registry pre-populated with all built-in tool registrations.
  factory ToolRegistry.create() {
    final registry = ToolRegistry();
    registry
      ..register(ToolRegistration(
        mode: ToolMode.select,
        handler: SelectHandler(),
        icon: Icons.near_me,
        tooltip: 'Select  (S)',
        shortcutKey: LogicalKeyboardKey.keyS,
        shortcutLabel: 'S',
        shortcutDescription: 'Select tool',
      ))
      ..register(ToolRegistration(
        mode: ToolMode.drawRoom,
        handler: DrawRoomHandler(),
        icon: Icons.crop_square,
        tooltip: 'Draw Room  (R)',
        shortcutKey: LogicalKeyboardKey.keyR,
        shortcutLabel: 'R',
        shortcutDescription: 'Draw room tool',
      ))
      ..register(ToolRegistration(
        mode: ToolMode.placeDoor,
        handler: PlaceDoorHandler(),
        icon: Icons.door_back_door_outlined,
        tooltip: 'Place Door  (D)',
        shortcutKey: LogicalKeyboardKey.keyD,
        shortcutLabel: 'D',
        shortcutDescription: 'Place door tool',
        showDividerBefore: true,
      ))
      ..register(ToolRegistration(
        mode: ToolMode.placeWindow,
        handler: PlaceWindowHandler(),
        icon: Icons.window_outlined,
        tooltip: 'Place Window  (W)',
        shortcutKey: LogicalKeyboardKey.keyW,
        shortcutLabel: 'W',
        shortcutDescription: 'Place window tool',
      ))
      ..register(ToolRegistration(
        mode: ToolMode.drawSoftBoundary,
        handler: DrawBoundaryHandler(),
        icon: Icons.polyline,
        tooltip: 'Zone  (B)  — click points, Enter to finish',
        shortcutKey: LogicalKeyboardKey.keyB,
        shortcutLabel: 'B',
        shortcutDescription: 'Zone tool',
      ))
      ..register(ToolRegistration(
        mode: ToolMode.measure,
        handler: MeasureHandler(),
        icon: Icons.straighten,
        tooltip: 'Measure  (M)  — click two points',
        shortcutKey: LogicalKeyboardKey.keyM,
        shortcutLabel: 'M',
        shortcutDescription: 'Measure tool — click two points',
        showDividerBefore: true,
      ));
    return registry;
  }

  /// Returns the handler for [mode].
  ToolHandler handlerFor(ToolMode mode) =>
      _registrations.firstWhere((r) => r.mode == mode).handler;

  /// Returns the registration whose [ToolRegistration.shortcutKey] matches
  /// [key], or null if no tool is bound to that key.
  ToolRegistration? registrationForKey(LogicalKeyboardKey key) {
    for (final r in _registrations) {
      if (r.shortcutKey == key) return r;
    }
    return null;
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

/// Single registry instance for the application lifetime.
///
/// The registry owns the [ToolHandler] instances; they are created once and
/// reused across tool switches so that handler state is preserved correctly.
final toolRegistryProvider = Provider<ToolRegistry>(
  (_) => ToolRegistry.create(),
);
