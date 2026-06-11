# Floorytime — Remaining Work

## Phase 1 — Foundation
- [x] **Storage layer** (`lib/storage/`) — `StorageService` interface, `FileStorageService` (Windows), `WebStorageService`. App has no Save/Load; floor plan is lost on refresh.

## Phase 2 — Canvas Basics
- [x] Grid painter + zoom/pan
- [x] Draw rooms + SnapEngine + AddRoomCommand
- [x] Select / move / resize / delete rooms
- [x] **Snap lines overlay** — visual alignment guides shown during drag to indicate what snapped to what (blue/cyan lines). `SnapEngine` already produces snapped positions but the overlay has no snap-line drawing code.

## Phase 5 — Config & Undo/Redo UI
- [x] **Config dialog** — `config_dialog.dart` and `UpdateConfigCommand` implemented. Settings button in AppBar opens dialog for wall thicknesses, door/window defaults, grid size, snap tolerances, zone style.
- [x] **Soft boundaries clipped to merged outline** — zones should be restricted to / clipped to the merged room outline. Currently they can be drawn anywhere.

## Phase 6 — File I/O & Polish
- [x] **Save/Load UI** — New/Open/Save buttons in toolbar; `Ctrl+S` / `Ctrl+O` wired up.
- [x] **New plan / clear canvas** — New button in toolbar with unsaved-changes confirmation.
- [ ] **Integration pass** — web/Windows parity testing, keyboard shortcut audit, end-to-end undo/redo coverage check.

## Phase 2 Features (post-MVP)
- [x] **Export (PDF/PNG/SVG)** — PNG via `PngExporter` (dart:ui off-screen render); SVG via `SvgExporter` (manual generation, real-mm coordinates). Export button in FileToolbar opens format picker dialog. PDF left as a future `// registry.register(const PdfExporter())` slot.
- [ ] **Sunlight simulation**
- [ ] **Multi-storey / floor selector** — `floors` array and `activeFloorIndex` exist in the data model; `AddFloorCommand`, `CopyFloorCommand`, and floor selector UI are absent.

## Architecture — deferred refactors

These were identified during a code-quality review (April 2026) and deferred to avoid scope creep.

- [x] **`CompositeCommand`** — A `CompositeCommand(List<Command> commands, String description)` that folds the list into a single undo entry. Required before implementing batch operations such as "align selected rooms", "auto-distribute", or any multi-step macro.

- [x] **`ToolRegistry` provider** — Move `Map<ToolMode, ToolHandler>` out of `FloorPlanCanvas` into a Riverpod provider. Adding a new tool currently requires editing `enums.dart`, `floor_plan_canvas.dart`, `toolbar_widget.dart`, and the shortcut table. A registry centralises this and is a prerequisite for any plugin-style extensibility.

- [x] **`FloorPlanExporter` interface** — Abstract base `export(FloorPlan plan) → Uint8List` with `mimeType` / `fileExtension`. Register a `JsonExporter` immediately; slot in `PdfExporter` / `SvgExporter` / `DxfExporter` when export is implemented. Prevents rewriting storage plumbing for each new format.

- [x] **Entity lookup extensions / `FloorIndex`** — `rooms.where((r) => r.id == id).firstOrNull` appears ~15 times. Either add `List<Room>.byId(String)` / `List<Wall>.byId(String)` extensions, or build a `FloorIndex` wrapper inside `DerivedFloorState` that exposes O(1) maps. Reduces risk of inconsistent null-handling and simplifies future optimisation.

## Bugs — deferred fixes

Identified during code review (April 2026).

- [x] **B1 — Double deactivate/activate on keyboard tool switch** (`floor_plan_canvas.dart:438-439, 461-462`) — `_onKeyEvent` manually calls `deactivate()`/`activate()` before `setTool()`, then `ref.listen` fires the same calls again. Harmless now (activate just resets state fields) but incorrect. Fix: remove the explicit calls in `_onKeyEvent`; let `ref.listen` be the single lifecycle driver for all tool changes.

- [x] **B2 — `_WallInterval.otherRoomId` type contract unenforced** (`wall_generator.dart:293, 478`) — The optional positional `otherRoomId` parameter can be null, but line 293 accesses it with `!` guarded only by a kind check. Fix: introduce a sealed `_OverlappingInterval` subtype that carries a non-nullable `otherRoomId`, removing the force-unwrap.

- [x] **B3 — Door/window attachment tolerance is a hardcoded magic number** (`wall_generator.dart:397, 414`) — `_doorsForSegment` and `_windowsForSegment` use `wp.from - 0.5` / `wp.to + 0.5` (0.5 mm) to decide whether an opening falls on a sub-segment. This number is independent of `AppConfig.snapToleranceMm` and of `_tol = 1.0` used elsewhere in the same file. Fix: replace the literal with a named constant (`_openingAttachTol = 1.0`) aligned with `_tol`, or pass config down and derive from `snapToleranceMm / 150` (the default).

- [x] **B4 - A RenderFlex overflowed by 21 pixels on the right. The relevant error-causing widget was: Row Row:file:///C:/Users/JonBo/IdeaProjects/Floorytime/lib/ui/panels/properties_panel.dart:1461:12  The overflowing RenderFlex has an orientation of Axis.horizontal.

-[x] **B5 - When exporting to PNG the .png extension is not added to the filename

- [x] **B6 - When exporting to PNG labels and dimensions are missing from the PNG

- [x] **B7 — `_isSpacePanning` can get stuck when canvas loses focus** (`floor_plan_canvas.dart`) — If the OS or a dialog takes focus while Space is held, no `KeyUpEvent` fires and the flag stays `true`. The cursor stays as `grab` and the next left-click pans instead of using the active tool. Fix: add a `FocusNode` listener in `initState` that resets `_isSpacePanning` / `_isPanning` whenever focus is lost.

- [x] **B8 — `_activeHandler.onKeyEvent` return value ignored for non-Escape keys** (`floor_plan_canvas.dart:464`) — `onKeyEvent` returns `bool` (consumed) but that value is discarded at the general-key fallthrough. Handlers cannot prevent canvas default behaviour for Delete/Enter. Fix: `if (_activeHandler.onKeyEvent(...)) return;`


## Refactoring — deferred

Identified during code review (April 2026).

- [x] **R1 — Drag-threshold update pattern repeated 4× in `onPointerMove`** (`select_handler.dart:468-509`) — `ia.mmCurrent = mm; if (distance > threshold) ia.didMove = true;` appears identically for `_MovingRoom`, `_MovingDoor`, `_MovingWindow`, `_MovingRooms`, and `_MovingZone`. Extract a `_Draggable` mixin with `mmCurrent`, `didMove`, `anchorScreen`, and `updateDrag(mm, screen)` to remove the duplication and prevent the threshold from drifting.

- [x] **R2 — ToolHandler method signatures are too wide** (`tool_handler.dart:63-88`) — All 5 event methods pass `(event, canvas, rooms, walls, boundaries, config)` separately. Adding a new entity type requires 5 method signature edits × 6 handler classes. Introduce a `ToolContext` value object bundling `rooms`, `walls`, `boundaries`, and `config`; new entity types become one-field additions.

- [x] **R3 — `SelectHandler` is 1046 lines handling 9 interaction subtypes** (`select_handler.dart`) — The sealed `_Interaction` hierarchy is sound, but all commit methods live alongside all dispatch logic. Each new interaction type grows both. Decompose: keep `SelectHandler` as the dispatcher; move commit logic into `_RoomSelectInteractions`, `_DoorWindowInteractions`, and `_ZoneInteractions` collaborator classes.

- [x] **R4 — `FloorCommand` base class to replace `replaceActiveFloor` boilerplate** — All 23 command `execute()` methods call `Command.replaceActiveFloor(current, modifiedFloor)`. Add a `FloorCommand` abstract base with `Floor modifyFloor(FloorPlan, Floor)` so commands only implement the one line that actually changes something, and the multi-floor plumbing is invisible to command authors.

- [x] **R5 — Open up `ToolRegistry` and exporter registry to registration** — `ToolRegistry.create()` and `exporterRegistryProvider` use hardcoded lists. Adding a tool or exporter requires editing those factories directly. Add a `ToolRegistry.register(ToolRegistration)` method and a parallel `ExporterRegistry` class with the same API.

- [x] **R6 — `PlaceDoorHandler` and `PlaceWindowHandler` share ~80% of code** (`place_door_handler.dart`, `place_window_handler.dart`) — Both have identical `activate`/`deactivate` (null out `_ghostWall`/`_ghostPosition`), identical no-op `onPointerMove`/`onPointerUp`, identical `cursor` and `highlightedWallId`, and an identical `_clampedPosition` helper. Only `onPointerDown`, `onHover`, and ghost-override getters differ. Extract a `PlaceOpeningHandler` abstract base (or `_GhostWallMixin`) carrying the shared state and default implementations.

## Architecture — deferred improvements

Identified during code review (April 2026).

- [x] **A1 — `closeTo` uses strict `<` not `<=`** (`geometry.dart:29`) — `(x - other.x).abs() < epsilon` excludes points exactly `epsilon` mm apart. Change to `<=`. The default epsilon is 0.01 mm so impact is negligible, but it is technically wrong at the boundary.

- [x] **A2 — No model-layer constraints on `Room`, `Door`, `FloorWindow`** — Constructors accept invalid values (negative dimensions, `positionAlongWall > 1.0`, `widthMm = 0`). Validation only exists in tool handlers, so `fromJson` can silently load corrupt state. Add `assert` guards in debug mode; full fix: factory constructors that clamp to valid ranges.

- [x] **A3 — Door/window carry `wallId` but not `roomId` directly** — `DeleteRoomCommand` uses `Wall.idBelongsToRoom(wallId, roomId)` string-matching to find doors/windows belonging to a deleted room. Changing the wall ID scheme requires updating `idBelongsToRoom` and auditing all callers. Storing `roomId` directly on `Door` and `FloorWindow` would make this a trivial equality check.

- [x] **A4 — Snap timer not cleared on tool deactivation** (`floor_plan_canvas.dart:66-74`) — `_snapTimer` is only cancelled in `dispose()`. If snap fires during a move and the user switches tools within the 400 ms window, the magnet icon stays lit past the point where it's meaningful. The `ref.listen` tool-change callback should cancel the timer and reset `snapActiveProvider` to false.

- [x] **A5 — `Door` and `FloorWindow` have no common `Opening` interface** (`models/door.dart`, `models/floor_window.dart`) — Both carry `wallId`, `positionAlongWall`, and `widthMm`, but there is no shared base class or interface. Adding a third opening type (e.g., a pass-through or vent) requires updating `WallGenerator`, `HitTester`, `OverlayPainter`, and `FloorPlanPainter` independently. Introduce a sealed `Opening` base with those three shared fields; `Door` and `FloorWindow` become subtypes, and iteration/rendering collapses to one loop over `Opening`.

- [x] **A6 — `AppConfig.overriddenBy` re-enumerates every field** (`config/app_config.dart:79-95`) — The method is logically equivalent to `replacement ?? this`, but spells out all 12 fields explicitly. When a new config field is added and `copyWith` is updated, `overriddenBy` is easy to forget, and the missing field will be silently sourced from `replacement` anyway (since the method copies the full object). Fix: replace the body with `return replacement ?? this;` — or, if partial-field merging is ever needed, add a comment explaining the intent so the next field addition isn't overlooked.

- [x] **A7 — Geometric tolerances are scattered and inconsistent** — Three independent tolerance values appear in the codebase with no cross-reference: `_tol = 1.0` mm in `WallGenerator` (shared-edge detection), `0.5` mm in `_doorsForSegment`/`_windowsForSegment` (opening attachment), and `0.01` mm in `GeometryUtils` (`closeTo` epsilon). None of these are derived from `AppConfig.snapToleranceMm`. Introduce named constants in a shared location (`AppConstants` or a `Tolerances` class) and document which tolerance governs which decision.


## Refactoring — from April 2026 code analysis

- [ ] **R7 — `FloorPlanPainter` has 22 constructor parameters** (`canvas/floor_plan_painter.dart:57–80`) — The 9 nullable selection IDs + 2 sets + ghost fields could be grouped into a `PainterSelection` value object, cutting the constructor to ~14 parameters and making intent clearer.

- [ ] **R8 — `ToolHandler` overlay surface has 20+ nullable/empty properties** (`canvas/tool_handler.dart:103–167`) — Every handler returns `null`/empty for ~18 properties it doesn't use, and `FloorPlanCanvas.build` polls all of them every rebuild. A `ToolOverlayData` value object produced once per event and cached would be cleaner and scale better as new overlay features are added.

- [x] **R9 — Room mutation pattern repeated across 8+ commands** — `floor.rooms.map((r) => r.id == roomId ? r.copyWith(...) : r).toList()` appears identically in `MoveRoomCommand`, `ResizeRoomCommand`, `RenameRoomCommand`, and others. Add a `static Floor updateRoom(Floor, String id, Room Function(Room) fn)` helper to `FloorCommand` to DRY this up.


## Tests — deferred

Identified during April 2026 code analysis.

- [x] **T1 — Soft boundary commands have no tests** — `AddSoftBoundaryCommand`, `DeleteSoftBoundaryCommand`, `MoveZoneCommand`, `MoveZoneVertexCommand`, `UpdateSoftBoundaryCommand` are all untested. Cover: append/remove by ID, vertex translation, label/style update.

- [x] **T2 — Window commands have no tests** — `AddWindowCommand`, `UpdateWindowCommand`, `DeleteWindowCommand` are untested. Cover: append with correct `roomIds`, field update, remove by ID.

- [x] **T3 — Multi-room and overlap commands have no tests** — `DeleteRoomsCommand`, `MoveRoomsCommand`, `DeleteOverlapWallCommand` are untested. Cover: cascade deletion of openings, simultaneous multi-room move, overlap ref insertion.

- [x] **T4 — `DeleteRoomCommand` roomIds fast-path untested** (`commands/delete_room_command.dart:31–33`) — Tests cover the wall-ID string-matching fallback but not the `Opening.roomIds` path added in the A3 fix.

- [x] **T5 — `CommandHistory` trim path untested** (`commands/command_history_test.dart`) — No test executes more than `maxUndoHistory` commands to verify the oldest entry is dropped correctly and undo/redo still works across the trim boundary.

- [x] **T6 — `WallGenerator` overlap scenarios untested** — The shared-edge / overlapping-room paths (`_overlappedIntervals`, overlap ref exclusion) have no dedicated tests. Cover: partial overlap, full containment, overlap ref preventing wall generation.

- [x] **T7 — Export bounds calculation untested** — `PngExporter._bounds()` and `SvgExporter` bounds have no tests for rooms at negative coordinates, single-room plans, or that the 300 mm padding is sufficient for dimension label clearance.

- [x] **T8 — Canvas state zoom clamping untested** — `canvasStateProvider` has min/max zoom bounds; no unit test verifies they are enforced when zooming beyond limits.


## User Experience

- [x] **U1 - When exporting to PNG the dialogue box takes a long time to open.  Can the performance be improved?  Can we have some sort of "busy" indicator so show the user something is happening


## April 2026 Code Analysis — Bugs & Performance

- [x] **B9 (HIGH) — Reference layer force-unwrap crash** (`lib/state/reference_layer_provider.dart`)
  `updateOpacity`, `updateScale`, `setOffset`, and `toggleLock` each null-check `state.layer`
  then access `state.layer!` again inside the `copyWith` closure, which re-reads `this.state`.
  Fix: capture `final l = state.layer!;` before the closure and close over `l`.

- [x] **B10 (MEDIUM) — `activeFloorIndex` out-of-bounds silently returns wrong floor** (`lib/models/floor_plan.dart`)
  The `activeFloor` getter clamps the index, so a corrupted index returns the wrong floor with
  no error signal. Add `assert(activeFloorIndex < floors.length)`.

- [x] **B11 (MEDIUM) — File I/O swallows all errors silently** (`lib/storage/file_storage_service.dart`)
  `catch (_)` in save/load paths discards all error information. Users get a silent failure with
  no explanation. Log the exception and surface a user-visible message.

- [x] **P1 (MEDIUM) — `shouldRepaint` O(n) list comparison in `SunHoursPainter` and `SunlightPainter`**
  `old.rooms != rooms` and `old.walls != walls` use value equality — O(n) per frame during
  animation. Fixed by switching to `identical()`, matching `FloorPlanPainter`.

- [x] **P2 (MEDIUM) — `SunHoursProvider` recomputes 97-sample geometry on every date change**
  (`lib/state/sun_hours_provider.dart`) For large plans this is thousands of geometry checks per
  date change. Cache results keyed by `(latitude, date, floor.hashCode)` and invalidate only
  when floor geometry changes.

- [ ] **P3 (MEDIUM) — `SunlightPainter` recomputes trapezoid geometry every animation frame**
  (`lib/canvas/sunlight_painter.dart`) During 60fps animation, trapezoid geometry is recalculated
  for every opening every frame. Memoize by `(azimuth rounded to 1°, roomId)`.

- [x] **R10 (LOW) — Duplicated sun direction calculation**
  Identical `_sunDir` logic in `lib/state/sun_hours_provider.dart` and
  `lib/canvas/sunlight_painter.dart`. Extract to `SolarCalculator` as a static method.

- [x] **R11 (MEDIUM) — Export pipeline requires manual type-switching for new formats**
  `StorageActions.export` contains `if (exporter is PngExporter)` / `if (exporter is PdfExporter)`
  branches. Adding a new format that needs a `BuildContext` requires editing `StorageActions`.
  Fix: add a `bool needsContext` flag to `FloorPlanExporter` and a
  `exportWithContext(FloorPlan, BuildContext)` default that delegates to `export()`.

- [x] **R12 (LOW) — Opening `roomIds` backward-compatibility is fragile**
  (`lib/commands/delete_room_command.dart`) Falls back to wall ID string-parsing for old files.
  If the wall ID format changes, old files silently orphan openings. Add a one-time migration
  on load that populates missing `roomIds` from parsed IDs and marks the file dirty.

---

## Code-quality review — April 2026 (round 2)

### Bugs

- [ ] **B1 (HIGH) — `activeFloor` assert contradicts its own clamp**
  `lib/models/floor_plan.dart:44` — getter both asserts the index is in range *and* clamps it.
  Assert implies "this must never happen"; clamp implies "handle it gracefully". Pick one:
  throw `StateError` in debug / clamp in release, or drop the assert and only clamp.

- [x] **B2 (MEDIUM) — Degenerate walls silently drop rendering**
  `lib/utils/geometry_utils.dart` / `lib/canvas/sunlight_painter.dart:106` — `GeometryUtils.wallBasis()`
  returns null for zero-length walls; callers skip rendering without any log or warning.
  Add a `debugPrint` / `assert` at the call site so malformed geometry is visible in dev.

- [x] **B3 (MEDIUM) — External wall with empty `roomIds` silently loses sun-hours**
  `lib/state/sun_hours_provider.dart:138` — missing null guard before `hours.containsKey(roomId)`.
  An external wall whose `roomIds` is empty contributes nothing and no error is surfaced.
  Add: `if (roomId == null || !hours.containsKey(roomId)) continue;`

- [x] **B4 (LOW) — `Room.fromJson` clamps dimensions independently, diverging from saved state**
  `lib/models/room.dart:46` — `width`/`height` are clamped in `fromJson` but `x`/`y` are not.
  A deserialized room may differ from what was written; validate the full rect consistently.

- [ ] **B5 (LOW) — `FloorWindow.heightMm` lower bound of 1 mm is architecturally nonsensical**
  `lib/models/floor_window.dart:43` — clamp allows a 1 mm window height.
  Document the intent or raise to a sensible minimum (e.g. 300 mm).

### Refactoring

- [x] **R1 (HIGH) — `_SunDirectionPainter` manually recomputes sun direction**
  `lib/canvas/floor_plan_canvas.dart:1262` — duplicates the vector math already in
  `SolarCalculator.sunDirection()`. Replace with a call to the utility.

- [x] **R2 (HIGH) — `Wall.idBelongsToRoom()` string-matching duplicated in three places**
  `lib/commands/delete_room_command.dart:33`, `lib/canvas/hit_tester.dart`,
  `lib/canvas/wall_generator.dart` — consolidate into a single utility call.

- [x] **R3 (MEDIUM) — Contract for empty `roomIds` is undocumented and inconsistently handled**
  `lib/state/sun_hours_provider.dart:138` treats empty as a silent no-op;
  `lib/commands/delete_room_command.dart:32` treats it as a fallback.
  Add a doc comment on `Opening.roomIds` declaring the invariant.

- [x] **R4 (MEDIUM) — Resize-handle hit detection mixed into `SelectHandler.onPointerDown`**
  `lib/canvas/tool_handlers/select_handler.dart` — calls `HitTester.resizeHandleAtPoint()`
  directly instead of asking `HitTester.hitTest()` to return a typed result.
  Mixing levels of abstraction makes adding new hit-test kinds harder.

- [x] **R5 (MEDIUM) — `OverlayPainter.paint()` is 400+ lines**
  `lib/canvas/overlay_painter.dart` — ghost rectangles, handles, door/window ghosts,
  boundaries, and measurements all live in one monolithic method.
  Split into focused helper painters or private draw-methods.

- [ ] **R6 (LOW) — `_parseSoftBoundaryStyle()` silently falls back to `dashed`**
  `lib/models/app_config.dart:113` — switch has no explicit `default` case comment.
  Add `// unknown values fall back to dashed` or an explicit default with an assert.

- [x] **R7 (LOW) — Sweep-angle normalisation uses a `while` loop instead of modulo**
  `lib/canvas/hit_tester.dart:399` — `while (sweep > pi) sweep -= 2 * pi;` is
  error-prone and inefficient. Replace with `sweep = sweep % (2 * pi) - pi;` or equivalent.

### Modularity / Extensibility

- [x] **M1 (HIGH) — Room tint palette hardcoded as 8-colour `const` list**
  `lib/canvas/floor_plan_painter.dart:239` — adding a 9th tint requires a code change.
  Move to `AppConfig` or a provider so it can be extended without recompiling.

- [x] **M2 (MEDIUM) — No painter registry; adding a canvas view duplicates wiring**
  `lib/canvas/` — rendering is tightly coupled to `FloorPlanCanvas`. Adding an elevation
  or section view requires duplicating all painter composition. Define a `PainterRegistry`
  analogous to `ExportRegistry`.

- [ ] **M3 (MEDIUM) — Tool handlers require hand-editing the central registry**
  `lib/canvas/tool_handlers/` — new tools must be manually added to the registry.
  Add a self-registration interface so each handler declares its own tool type.

- [x] **M4 (LOW) — `SunlightPainter` geometry cache is private; can't be shared**
  `lib/canvas/sunlight_painter.dart:132` — the mm-space geometry cache is internal.
  A future elevation painter needing the same wall geometry would have to duplicate it.
  Lift the cache to a shared Riverpod provider.

### Performance

- [x] **P1 (MEDIUM) — `SunHoursPainter.shouldRepaint` `identical()` never short-circuits**
  `lib/canvas/sun_hours_painter.dart:95` — `derivedFloorProvider` always produces a new
  list reference so `!identical(old.rooms, rooms)` is always true.
  Use `.select()` in the widget to subscribe to room *content*, not the list reference.

- [x] **P2 (MEDIUM) — `FloorPlanPainter.shouldRepaint` comparisons not ordered by cost**
  `lib/canvas/floor_plan_painter.dart:1165` — 20+ fields compared sequentially.
  Move `!identical(rooms, old.rooms)` and `!identical(walls, old.walls)` to the front
  to short-circuit most frames where nothing changed.

- [x] **P3 (MEDIUM) — Any config change triggers a full wall re-derivation**
  `lib/canvas/wall_generator.dart:16` / `lib/state/derived_floor_provider.dart` —
  changing grid size or snap tolerance causes `WallGenerator.generate()` to re-run
  even though wall topology hasn't changed. Cache topology separately from config.

- [x] **P4 (LOW) — All 8 resize handles recomputed every frame**
  `lib/canvas/overlay_painter.dart` — handle positions recalculated unconditionally.
  Memoize by selected room bounds so they're only recomputed on selection or resize.

---

## Code-quality review — May 2026 (round 3)

### Bugs

- [x] **B1 (HIGH) — Unsafe `rooms.first` in all three exporter `_bounds()` helpers**
  `lib/export/svg_exporter.dart:66`, `lib/export/png_exporter.dart:224`, `lib/export/pdf_exporter.dart:133` —
  all seed the bounding-box loop with `rooms.first`, which crashes if called on an empty list.
  The public `export()` methods guard against empty rooms, but these private helpers do not.
  Fix: replace the seed pattern with `rooms.fold(...)` or `rooms.map(...).reduce(...)`.

- [ ] **B2 (MED) — Wall-ID encoder uses `_` as separator but room IDs may contain `_`**
  `lib/canvas/wall_generator.dart` — wall IDs are encoded as `${roomId}_${side}_${from}_${to}`.
  Splitting on `_` breaks if room IDs ever contain underscores (e.g. test fixtures, manual data).
  `double.tryParse` silently returns null and the wall is dropped with no error.
  Fix: use a delimiter that can't appear in a UUID (e.g. `|`), or split only on the last two underscores.

- [x] **B3 (LOW) — `_pointInPolygon` is undefined for points exactly on a horizontal edge**
  `lib/canvas/hit_tester.dart:594` — strict `<=`/`>` comparisons with no epsilon.
  Axis-aligned floor plan edges are horizontal/vertical, so this hits regularly.
  Fix: add epsilon to `y` comparisons, or switch to the winding-number algorithm.

### Refactoring

- [x] **R1 (MED) — `_bounds()` bounding-box logic triplicated across all three exporters**
  `lib/export/svg_exporter.dart:66`, `lib/export/png_exporter.dart:224`, `lib/export/pdf_exporter.dart:133` —
  character-for-character identical. One bug fix or padding change must be applied three times.
  Fix: extract `static Rect2D _roomBounds(List<Room> rooms, double paddingMm)` into a shared `ExporterUtils` class.

- [ ] **R2 (MED) — `TextPainter` allocated on every label draw**
  `lib/canvas/canvas_painter_utils.dart:16,39` — `paintCentredText` and `paintRotatedText`
  each allocate `TextPainter` + `TextSpan` + `TextStyle` per call, called per-room per-frame during animation.
  Fix: accept a reusable `TextPainter` parameter for bulk callers, or cache painters keyed by `(text, fontSize, color, bold)`.

- [x] **R3 (LOW) — `computeDoorGeo` trig recomputed at three independent call sites**
  `lib/canvas/hit_tester.dart:276,445,509` — door geometry (basis, atan2, sin/cos) recalculated
  identically in `hitTest`, `hitTestAll`, and `hitTestWallOpening` on every pointer-move frame.
  Fix: cache `DoorGeo` on the `Door` object and invalidate when door fields change, or pre-compute in `WallGenerator`.

### Modularity / Extensibility

- [ ] **M1 (MED) — `WallGenerator` internal helpers are untestable**
  `lib/canvas/wall_generator.dart` — all helper methods (`_sharedEdge`, `_coveredIntervals`,
  `_overlappedIntervals`) are private statics; only `generate()` is reachable from tests.
  Fix: annotate helpers with `@visibleForTesting`, or restructure as a class so tests can exercise them directly.

- [ ] **M2 (LOW) — `SunSimSettings.kNzCities` is hardcoded in the model file**
  `lib/models/sun_sim_settings.dart` — adding cities for other regions requires a code change.
  Fix: move to a JSON asset or a separate provider loaded at startup.

### Performance

- [ ] **P1 (MED) — `derivedFloorProvider` rebuilds walls on every floor mutation, including label edits**
  `lib/state/derived_floor_provider.dart` — watches `floorPlanProvider.select((p) => p.activeFloor)`;
  any room mutation (label, color) triggers O(rooms²) wall regeneration.
  Fix: introduce a `_FloorLayoutVersion` hash over room IDs + positions + thicknesses and only
  call `WallGenerator.generate` when it changes.

- [ ] **P2 (LOW) — Zone hatch-line loop allocates two `Offset` objects per line**
  `lib/canvas/floor_plan_painter.dart` (zone hatching section) — for large zones this is
  thousands of allocations per frame. Fix: use `canvas.drawRawPoints` with a pre-allocated
  `Float32List`, or cache the hatch `Path` on the `Zone` model.

- [ ] **P3 (LOW) — `SunHoursPainter` recomputes 8640 time-slots on the main isolate on every date change**
  `lib/state/sun_hours_provider.dart` — for large plans this causes a visible hitch when scrubbing the date.
  Fix: move `_computeSunHours` to a background isolate via `compute()`, or add an LRU cache
  keyed by `(latitude, northAngle, wallHash, date)`.

