# Floorytime — Implementation Plan

---

## 1. Recommended Flutter Packages

### State Management
**`flutter_riverpod` (^2.x)**
Chosen over BLoC for its composability and the ability to scope providers to widget subtrees. The canvas interaction state (current tool, selection, hover) can live in separate lightweight providers while the document state lives in a single `FloorPlanNotifier`. Riverpod's `AsyncNotifier` handles the file load/save lifecycle cleanly.

### Canvas / Rendering
No additional package required. Flutter's `CustomPainter` with `Canvas` API is sufficient and gives pixel-level control needed for snap lines, wall thickness rendering, swing arcs, and hatching patterns.

### JSON Serialisation
**`json_annotation` + `json_serializable` + `build_runner`**
Generates `fromJson`/`toJson` for all model classes. Avoids hand-written serialisation bugs, and the generated code is auditable. Use `@JsonSerializable(explicitToJson: true)` on nested objects.

### Unique IDs
**`uuid` (^4.x)**
Simple `const Uuid().v4()` for all entity IDs.

### File Picking / Saving
**`file_picker` (^6.x)**
Works on both web and Windows desktop. For web it triggers a download; for Windows it opens the native file dialog. The storage abstraction layer wraps this.

**`path_provider` (^2.x)**
Used on Windows desktop to resolve the documents directory for default save location. Not used on web.

### Undo/Redo
No package. A hand-rolled `CommandHistory` using the Command pattern is 50–80 lines and avoids coupling to any package's assumptions about state mutation.

### Theming
No additional package. Flutter's built-in `ThemeData` with `ColorScheme.fromSeed` in both light and dark variants, toggled via a Riverpod provider.

### Testing
**`flutter_test`** (bundled) + **`mocktail`** for mocking the storage interface in unit tests.

---

## 2. Project File/Folder Structure

```
floorytime/
├── analysis_options.yaml
├── pubspec.yaml
├── pubspec.lock
│
├── assets/
│   └── config/
│       └── default_config.json        # Shipped default configuration
│
├── lib/
│   ├── main.dart                      # Entry point, ProviderScope, theme bootstrap
│   ├── app.dart                       # MaterialApp widget, router, theme wiring
│   │
│   ├── config/
│   │   ├── app_config.dart            # AppConfig model
│   │   ├── app_config.g.dart          # Generated
│   │   └── config_provider.dart       # Riverpod provider
│   │
│   ├── models/
│   │   ├── floor_plan.dart
│   │   ├── floor_plan.g.dart
│   │   ├── floor.dart
│   │   ├── floor.g.dart
│   │   ├── room.dart
│   │   ├── room.g.dart
│   │   ├── wall.dart
│   │   ├── wall.g.dart
│   │   ├── door.dart
│   │   ├── door.g.dart
│   │   ├── window.dart
│   │   ├── window.g.dart
│   │   ├── soft_boundary.dart
│   │   ├── soft_boundary.g.dart
│   │   ├── geometry.dart              # Value types: Rect2D, Point2D, Segment
│   │   └── enums.dart                 # WallType, DoorSwing, SoftBoundaryStyle, ToolMode
│   │
│   ├── state/
│   │   ├── floor_plan_provider.dart   # FloorPlanNotifier (main document state)
│   │   ├── canvas_state_provider.dart # Tool selection, hover, drag, selection
│   │   ├── history_provider.dart      # CommandHistory notifier
│   │   └── theme_provider.dart        # ThemeMode notifier
│   │
│   ├── commands/
│   │   ├── command.dart               # Abstract Command interface
│   │   ├── command_history.dart       # Undo/redo stack
│   │   ├── add_room_command.dart
│   │   ├── move_room_command.dart
│   │   ├── resize_room_command.dart
│   │   ├── rename_room_command.dart
│   │   ├── delete_room_command.dart
│   │   ├── delete_wall_command.dart
│   │   ├── add_door_command.dart
│   │   ├── move_door_command.dart
│   │   ├── delete_door_command.dart
│   │   ├── add_window_command.dart
│   │   ├── move_window_command.dart
│   │   ├── delete_window_command.dart
│   │   ├── add_soft_boundary_command.dart
│   │   ├── delete_soft_boundary_command.dart
│   │   └── update_config_command.dart
│   │
│   ├── canvas/
│   │   ├── floor_plan_canvas.dart     # StatefulWidget: GestureDetector + CustomPaint stack
│   │   ├── floor_plan_painter.dart    # CustomPainter — main render pass
│   │   ├── grid_painter.dart          # CustomPainter — grid layer (cached)
│   │   ├── overlay_painter.dart       # CustomPainter — drag preview, snap lines
│   │   ├── dimension_painter.dart     # Draws dimension annotations
│   │   ├── hit_tester.dart            # Pure functions: point-in-room, point-on-wall, etc.
│   │   ├── snap_engine.dart           # Grid snap + edge-to-edge snap logic
│   │   └── wall_generator.dart        # Derives Wall list from Room list
│   │
│   ├── storage/
│   │   ├── storage_interface.dart     # Abstract StorageService
│   │   ├── file_storage_service.dart  # Windows desktop implementation
│   │   ├── web_storage_service.dart   # Web implementation
│   │   └── storage_provider.dart      # Platform-selects implementation
│   │
│   ├── ui/
│   │   ├── screens/
│   │   │   └── editor_screen.dart
│   │   ├── toolbar/
│   │   │   ├── toolbar_widget.dart
│   │   │   └── tool_button.dart
│   │   ├── sidebar/
│   │   │   ├── properties_panel.dart
│   │   │   └── floor_selector.dart    # Ready for multi-storey
│   │   ├── dialogs/
│   │   │   ├── rename_room_dialog.dart
│   │   │   ├── config_dialog.dart
│   │   │   └── new_plan_dialog.dart
│   │   └── menu/
│   │       └── app_menu_bar.dart      # PlatformMenuBar on desktop
│   │
│   └── utils/
│       ├── geometry_utils.dart        # Intersection, distance, projection helpers
│       ├── paint_utils.dart           # Reusable Paint builders, hatch patterns
│       └── constants.dart             # Grid size, snap tolerances
│
└── test/
    ├── models/
    │   └── floor_plan_test.dart
    ├── canvas/
    │   ├── wall_generator_test.dart
    │   ├── snap_engine_test.dart
    │   └── hit_tester_test.dart
    ├── commands/
    │   └── command_history_test.dart
    └── storage/
        └── storage_interface_test.dart
```

---

## 3. Data Model Design

### Scale Convention
All coordinates stored in **millimetres** as `double`. The canvas renders at a configurable pixels-per-mm zoom. Data is human-readable in JSON and decoupled from screen density.

---

### `geometry.dart` — Value Types

**`Point2D`** — `{x: double, y: double}` — immutable, `==` by value

**`Rect2D`** — `{x, y, width, height: double}` — derived getters: `right`, `bottom`, `center`

**`Segment`** _(runtime only, not serialised)_ — `{start, end: Point2D}` — derived: `length`, `midpoint`, `isHorizontal`, `isVertical`

---

### `enums.dart`

```dart
enum WallType { internal, external }
enum DoorSwing { left, right }
enum DoorHinge { top, bottom }
enum SoftBoundaryStyle { dashed, dotted, coloured, hatched }
enum ToolMode { select, drawRoom, placeDoor, placeWindow, drawSoftBoundary }
```

---

### `AppConfig`

| Field | Type | Default |
|---|---|---|
| `internalWallThicknessMm` | `double` | 100 |
| `externalWallThicknessMm` | `double` | 200 |
| `doorWidthMm` | `double` | 900 |
| `gridSizeMm` | `double` | 100 |
| `snapToleranceMm` | `double` | 150 |
| `alignmentToleranceMm` | `double` | 200 |
| `softBoundaryStyle` | `SoftBoundaryStyle` | dashed |
| `softBoundaryColor` | `String` (hex) | `#888888` |
| `softBoundaryDashPattern` | `List<double>` | `[8.0, 4.0]` |
| `dimensionsVisible` | `bool` | true |
| `defaultRoomLabel` | `String` | `"Room"` |

Loaded from `assets/config/default_config.json` at startup. Each `FloorPlan` stores its own `config` that overrides the defaults.

---

### `FloorPlan` — Root Document

```
id, name, createdAt, modifiedAt, schemaVersion (int, start at 1),
config: AppConfig, floors: List<Floor>, activeFloorIndex: int
```

---

### `Floor`

```
id, label, levelMm (double, for future multi-storey),
rooms: List<Room>,
deletedWallRefs: List<DeletedWallRef>,   ← persists wall deletions
doors: List<Door>,
windows: List<Window>,
softBoundaries: List<SoftBoundary>
```

**Important:** `Wall` objects are **not persisted**. They are derived at runtime by `WallGenerator`. Deleted internal walls are remembered via `deletedWallRefs`.

---

### `Room`

```
id, label, bounds: Rect2D, labelOffset: Point2D, isLabelVisible: bool
```

---

### `Wall` _(runtime only)_

```
id (deterministic string), type: WallType, segment: Segment,
thickness: double, roomIds: List<String>,
doors: List<Door>, windows: List<Window>
```

Deterministic IDs:
- Internal: `"${roomA.id}_${roomB.id}_${sideOfA}"`
- External: `"${room.id}_${side}"`

---

### `DeletedWallRef`

```
roomIdA, roomIdB, edgeSide (String)
```

---

### `Door` _(stored on Floor)_

```
id, wallId (deterministic), positionAlongWall (0.0–1.0),
swing: DoorSwing, hinge: DoorHinge, widthMm: double
```

---

### `Window` _(stored on Floor, external walls only)_

```
id, wallId (deterministic), positionAlongWall (0.0–1.0),
widthMm: double, heightMm: double
```

---

### `SoftBoundary`

```
id, points: List<Point2D> (polyline, min 2 points),
styleOverride: SoftBoundaryStyle?,   ← null = use global config
colorOverride: String?
```

---

## 4. State Management

### Provider Map

| Provider | Type | Purpose |
|---|---|---|
| `floorPlanProvider` | `StateNotifier<FloorPlan>` | Single source of truth for the document |
| `derivedFloorStateProvider` | `Provider<DerivedFloorState>` | Computed: walls, merged outlines, areas |
| `canvasStateProvider` | `StateNotifier<CanvasState>` | Tool, selection, hover, drag (ephemeral) |
| `historyProvider` | `StateNotifier<CommandHistory>` | Undo/redo stack |
| `themeProvider` | `StateNotifier<ThemeMode>` | Light/dark |
| `configProvider` | `Provider<AppConfig>` | Merged default + document config |
| `zoomProvider` | `StateNotifier<double>` | Pixels per mm |
| `panOffsetProvider` | `StateNotifier<Offset>` | Canvas pan |

### State Flow

```
User Gesture
  → CanvasState updates (ephemeral drag preview)
  → On commit: Command created
    → historyProvider.execute(command)
      → command.execute() returns new FloorPlan
        → floorPlanProvider updated
          → derivedFloorStateProvider recomputed
            → Painters rebuild
```

### Undo/Redo — Memento Variant

`CommandHistory` stores `(FloorPlan before, FloorPlan after)` snapshot pairs, not re-executable commands. This eliminates the need for an `undo()` method on each command — only `execute()` is needed. `FloorPlan` is a pure data tree so snapshots are cheap.

```dart
abstract class Command {
  FloorPlan execute(FloorPlan current);
  String get description;
}
```

---

## 5. Canvas Architecture

### Layer Stack (paint order)

1. **GridPainter** — only repaints on zoom/pan change
2. **FloorPlanPainter** — repaints on `derivedFloorStateProvider` change
3. **OverlayPainter** — repaints on `canvasStateProvider` change (hover, drag preview, snap lines)

### FloorPlanPainter Draw Order

1. Room fills (semi-transparent)
2. External walls (rectangles offset outward)
3. Internal walls (rectangles between rooms)
4. Soft boundaries
5. Doors (line + swing arc)
6. Windows (gap + parallel lines = Ranch Slider symbol)
7. Room labels
8. Dimension annotations

### Coordinate System

Screen ↔ mm conversion: `mmPoint = (screenPoint - panOffset) / zoom`

All hit testing and snapping operates in mm-space.

### Hit Testing — `hit_tester.dart`

| Function | Method |
|---|---|
| `roomAtPoint` | AABB test with small tolerance |
| `wallAtPoint` | Point-to-segment distance ≤ `max(thickness, 4/zoom)` |
| `doorAtPoint` | AABB around door icon |
| `windowAtPoint` | AABB around window icon |
| `resizeHandleAtPoint` | Small squares at 8 corners/midpoints |
| `softBoundaryAtPoint` | Point-to-polyline distance |

### Snap Engine — `snap_engine.dart`

```
SnapEngine.snap(proposedRect, existingRooms, config) → SnapResult(snappedRect, snapLines)
```

1. **Grid snap**: round all four edges to nearest `gridSizeMm` multiple
2. **Edge-to-edge snap**: for each edge, find nearest parallel edge of any room within `snapToleranceMm`. If found, snap to it. Partial overlaps are fine — no minimum overlap enforced.
3. Edge-to-edge takes priority over grid snap when within tolerance.

---

## 6. Wall Generation Algorithm

### `WallGenerator.derive(floor, config) → DerivedFloorState`

Pure function. Steps:

**Step 1** — Extract all 4 edges from each room as tagged `Segment(roomId, side)`.

**Step 2** — For each room pair (A, B), check opposite-side edge pairs (A's right vs B's left, etc.):
- Collinear: perpendicular distance ≤ `alignmentToleranceMm`
- Overlapping: overlap length > 0
- If both: internal wall = the overlapping segment

**Step 3** — Remove any internal wall whose `(roomIdA, roomIdB, sideOfA)` is in `floor.deletedWallRefs`.

**Step 4** — For each room edge, subtract internal wall intervals. Remainder segments → external walls. A single edge may produce 0, 1, or 2 external wall segments.

**Step 5** — Match persisted `Door`/`Window` objects to their runtime wall by deterministic ID. Orphaned items (wall deleted) are silently dropped.

**Step 6** — Compute merged outlines: connected components of rooms joined by deleted walls → rectangle union polygon per component.

**Step 7** — Compute areas: per-room (`width × height`), per-component (union area, avoids double-counting).

### `DerivedFloorState`
```
walls: List<Wall>
mergedOutlines: List<List<Point2D>>
roomAreas: Map<String, double>   (mm²)
totalFloorAreaMm2: double
```

---

## 7. Interaction State Machine

```
IDLE
  ↓ pointerDown(room)          → SELECT_ROOM
  ↓ pointerDown(wall)          → SELECT_WALL
  ↓ pointerDown(empty, draw)   → DRAWING_ROOM
  ↓ tool=placeDoor             → PLACE_DOOR
  ↓ tool=placeWindow           → PLACE_WINDOW
  ↓ tool=softBoundary          → DRAWING_SOFT_BOUNDARY

DRAWING_ROOM
  pointerMove  → update ghost rect, run SnapEngine, show snap lines
  pointerUp    → if area > minimum: AddRoomCommand → IDLE
  Escape       → cancel → IDLE

SELECT_ROOM
  pointerMove(delta > threshold) → MOVE_ROOM
  pointerUp(no move)             → show properties panel
  pointerDown(resizeHandle)      → RESIZE_ROOM
  Delete key                     → DeleteRoomCommand → IDLE
  double-click label             → RenameRoomDialog

MOVE_ROOM
  pointerMove → ghost + SnapEngine
  pointerUp   → MoveRoomCommand → SELECT_ROOM

RESIZE_ROOM
  pointerMove → ghost bounds + SnapEngine
  pointerUp   → ResizeRoomCommand → SELECT_ROOM

SELECT_WALL (internal only)
  pointerUp   → show "Delete wall" action
  confirm     → DeleteWallCommand → IDLE

PLACE_DOOR
  pointerMove(over wall) → door ghost snapped to wall, show positionAlongWall
  pointerUp(on wall)     → AddDoorCommand → SELECT_DOOR
  pointerUp(off wall)    → cancel

SELECT_DOOR
  drag          → MOVE_DOOR
  Delete key    → DeleteDoorCommand → IDLE
  properties    → swing/hinge controls → update commands

MOVE_DOOR
  pointerMove → ghost on wall
  pointerUp   → MoveDoorCommand → SELECT_DOOR

PLACE_WINDOW / SELECT_WINDOW / MOVE_WINDOW
  Same pattern as door, restricted to external walls only

DRAWING_SOFT_BOUNDARY
  pointerDown(inside merged shape) → add point
  pointerMove                      → live preview
  double-click or close            → AddSoftBoundaryCommand → IDLE
  Escape                           → cancel → IDLE
```

### Keyboard Shortcuts
`R` draw room · `D` place door · `W` place window · `S` soft boundary · `Escape` cancel · `Delete` delete selection · `Ctrl+Z` undo · `Ctrl+Y` / `Ctrl+Shift+Z` redo

---

## 8. Storage Abstraction

### Interface — `storage_interface.dart`

```dart
abstract class StorageService {
  Future<FloorPlan?> loadFloorPlan();
  Future<bool> saveFloorPlan(FloorPlan plan, {String? suggestedName});
  Future<bool> saveFloorPlanToPath(FloorPlan plan, String path);
  Future<List<RecentFile>> getRecentFiles();
  Future<void> clearRecentFiles();
}

class RecentFile {
  final String path;
  final String name;
  final DateTime lastOpened;
}
```

### `FileStorageService` (Windows)
- Load: `FilePicker.platform.pickFiles(allowedExtensions: ['ftyjson'])` → `File.readAsString` → `FloorPlan.fromJson`
- Save: `FilePicker.platform.saveFile(...)` → `File.writeAsString(jsonEncode(plan.toJson()))`
- Recent files: JSON file in `getApplicationSupportDirectory()`

### `WebStorageService` (Web)
- Load: `<input type="file">` → `FileReader`
- Save: JSON blob → object URL → `<a download>` click
- Recent files: empty list (MVP; `localStorage` possible later)

### Provider

```dart
final storageServiceProvider = Provider<StorageService>((ref) {
  if (kIsWeb) return WebStorageService();
  return FileStorageService();
});
```

Future API implementation: `ApiStorageService implements StorageService` — zero changes to the rest of the app.

---

## 9. Theme Implementation

### Structure

`MaterialApp` receives both `theme` (light) and `darkTheme`, both built with `ThemeData.from(colorScheme: ColorScheme.fromSeed(...))`.

A `FloorplanColors` `ThemeExtension` holds canvas-specific colours that cannot be derived from the seed:

| Field | Light | Dark |
|---|---|---|
| `roomFill` | warm white | dark grey |
| `externalWallColor` | dark brown | light grey |
| `internalWallColor` | medium grey | medium grey |
| `gridLineColor` | light grey | very dark grey |
| `snapLineColor` | blue | cyan |
| `selectionColor` | blue | cyan |
| `dimensionTextColor` | dark grey | light grey |

Painters do not have a `BuildContext`. The widget creating each painter reads `Theme.of(context).extension<FloorplanColors>()` and passes it as a constructor argument.

---

## 10. Config File

### `assets/config/default_config.json`

```json
{
  "internalWallThicknessMm": 100,
  "externalWallThicknessMm": 200,
  "doorWidthMm": 900,
  "gridSizeMm": 100,
  "snapToleranceMm": 150,
  "alignmentToleranceMm": 200,
  "softBoundaryStyle": "dashed",
  "softBoundaryColor": "#888888",
  "softBoundaryDashPattern": [8.0, 4.0],
  "dimensionsVisible": true,
  "defaultRoomLabel": "Room"
}
```

### Loading & Merging

```
defaultConfig = load from asset bundle at startup
effectiveConfig = defaultConfig.mergeWith(floorPlan.config)
```

`configProvider` derives from both `floorPlanProvider` and `defaultConfigProvider`. Any widget or painter that needs config watches `configProvider`.

---

## 11. Phased Implementation Order

### Phase 1 — Foundation

| Step | Task | Depends on |
|---|---|---|
| 1 | Project bootstrap: Flutter for web + Windows, packages, assets | — |
| 2 | Data models + JSON serialisation + unit tests | 1 |
| 3 | State management skeleton: providers, CommandHistory | 2 |
| 4 | Storage layer: interface + both implementations | 2, 3 |

### Phase 2 — Canvas Basics

| Step | Task | Depends on |
|---|---|---|
| 5 | Grid painter + zoom/pan | 3 |
| 6 | Draw rooms: SnapEngine (grid), AddRoomCommand, room fill | 5 |
| 7 | Select / move / resize / delete rooms | 6 |
| 8 | Edge-to-edge snapping + snap line overlay | 6 |

### Phase 3 — Walls & Labels

| Step | Task | Depends on |
|---|---|---|
| 9 | WallGenerator + wall rendering | 6 |
| 10 | Room labels: render, rename dialog, RenameRoomCommand | 7, 9 |
| 11 | Delete internal wall: hit test, DeleteWallCommand | 9 |

### Phase 4 — Doors, Windows, Dimensions

| Step | Task | Depends on |
|---|---|---|
| 12 | Doors: render, place/move/delete, wire to wall deletion | 11 |
| 13 | Windows: render, place/move/delete, external-wall restriction | 12 |
| 14 | Dimension annotations + toggleable visibility | 9, 10 |

### Phase 5 — Soft Boundaries, Config, Undo/Redo UI

| Step | Task | Depends on |
|---|---|---|
| 15 | Soft boundaries: polyline input, all 4 styles, clip to merged outline | 11 |
| 16 | Config dialog, UpdateConfigCommand, light/dark theme toggle | 3, 14 |
| 17 | Undo/redo toolbar buttons + keyboard shortcuts | all commands |

### Phase 6 — File I/O & Polish

| Step | Task | Depends on |
|---|---|---|
| 18 | Save/load UI: menu bar, New/Open/Save/Save As | 4 |
| 19 | Properties panel: room, door, window detail editing | 10–13 |
| 20 | Integration pass: keyboard shortcuts, end-to-end undo/redo, web/Windows parity | all |

---

## Phase 2 Features (not in MVP)

- **Export (PDF/PNG/SVG):** `dart:ui` Picture → PNG; SVG string from `DerivedFloorState`; `pdf` package for PDF. Added as extra methods on `StorageService`.
- **Sunlight simulation:** Additional `SimulationPainter` layer using merged outlines + sun angle input. Shaded floor overlay.
- **Multi-storey:** `floors` array already in place. Add floor selector widget, `AddFloorCommand`, `CopyFloorCommand`. Canvas renders one floor at a time via `activeFloorIndex`.
