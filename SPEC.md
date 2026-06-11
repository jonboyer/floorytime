# Floorytime — Complete Rebuild Specification

This document is a self-contained specification for Floorytime, a browser/desktop floor-plan
designer. It is intended to be sufficient for a rebuild in any language and UI toolkit without
reference to the original Flutter/Dart source.

---

## Table of Contents

1. [Product Overview](#1-product-overview)
2. [Coordinate System & Units](#2-coordinate-system--units)
3. [Data Models](#3-data-models)
4. [State Architecture](#4-state-architecture)
5. [Command System (Undo/Redo)](#5-command-system-undoredo)
6. [Wall Generation Algorithm](#6-wall-generation-algorithm)
7. [Snap Engine](#7-snap-engine)
8. [Hit Testing](#8-hit-testing)
9. [Tool System](#9-tool-system)
10. [Canvas Rendering](#10-canvas-rendering)
11. [Persistence & File Format](#11-persistence--file-format)
12. [Export System](#12-export-system)
13. [UI Layout](#13-ui-layout)
14. [Sun Simulation](#14-sun-simulation)
15. [Reference Layer](#15-reference-layer)
16. [Keyboard Shortcuts](#16-keyboard-shortcuts)
17. [Configuration & Constants](#17-configuration--constants)
18. [Critical Invariants](#18-critical-invariants)
19. [Data-Flow Walkthrough](#19-data-flow-walkthrough)

---

## 1. Product Overview

Floorytime is a 2-D floor plan designer targeting web browsers and Windows desktop. Its core
workflow is:

1. **Draw rectangular rooms** by clicking and dragging.
2. **Walls are derived automatically** — the app computes shared (internal) and perimeter
   (external) walls from room geometry at runtime; they are never stored.
3. **Place doors and windows** on walls by clicking in door/window placement mode.
4. **Draw soft-boundary zones** (e.g., "open-plan kitchen/dining") as labelled polylines.
5. **Full undo/redo** via a snapshot-based command history.
6. **Save/load** to a JSON file (`.ftyjson`).
7. **Sun simulation** overlay showing which rooms receive direct sunlight at a given time and
   latitude.

### Non-goals (Phase 2 only)

- Multi-storey editing UI (data model already supports multiple floors)
- 3-D/elevation views
- BIM/IFC import-export

---

## 2. Coordinate System & Units

- All spatial values are stored and computed in **millimetres (mm)**.
- The canvas origin (0, 0) is the top-left of the virtual plan sheet.
- Positive x is rightward; positive y is downward (screen convention).
- A single `zoom` scalar (px/mm) converts mm coordinates to screen pixels:
  ```
  screenX = mmX * zoom + panOffsetX
  screenY = mmY * zoom + panOffsetY
  ```
- Inverse (screen → mm):
  ```
  mmX = (screenX - panOffsetX) / zoom
  mmY = (screenY - panOffsetY) / zoom
  ```
- The status bar displays cursor coordinates in **metres** (divide mm by 1000).

---

## 3. Data Models

All models are **immutable** value objects. Every mutation returns a new copy (`copyWith` style).

### 3.1 Primitive Geometry

#### Point2D
```
Point2D { x: float, y: float }   // mm
```
Operations: `+`, `-`, `* scalar`, `distanceTo(other)`, `closeTo(other, epsilon)`.  
Serialised as `{ "x": float, "y": float }`.

#### Rect2D
```
Rect2D { x: float, y: float, width: float, height: float }  // mm, axis-aligned
```
Derived properties: `right`, `bottom`, `topLeft`, `topRight`, `bottomLeft`, `bottomRight`,
`center`, `area`.  
Methods: `contains(Point2D)`, `overlaps(Rect2D)`.  
Serialised as `{ "x": f, "y": f, "width": f, "height": f }`.

#### Segment *(runtime-only, never serialised)*
```
Segment { start: Point2D, end: Point2D }
```
Properties: `length`, `midpoint`, `isHorizontal`, `isVertical`.

---

### 3.2 Enumerations

```
WallType       : internal | external
DoorType       : hinged | sliding
DoorSwing      : left | right
DoorHinge      : top | bottom    (hinged only; which end of wall the hinge is on)
SoftBoundaryStyle : dashed | dotted | coloured | hatched
ZoneFillStyle  : none | solid | hatched
ToolMode       : select | drawRoom | placeDoor | placeWindow | drawSoftBoundary | measure
RoomSide       : top | right | bottom | left    (has .opposite property)
```

---

### 3.3 Room

```
Room {
  id            : string   // UUID v4
  label         : string   // display name
  bounds        : Rect2D   // position and size in mm
  labelOffset   : Point2D  // offset of label from bounds centre (mm)
  isLabelVisible: bool     // default true
  colorOverride : string?  // CSS hex e.g. "#E8D5B7", null = palette default
}
```

Constraints enforced on creation/resize:
- `bounds.width` clamped to `[300, 100000]` mm
- `bounds.height` clamped to `[300, 100000]` mm

---

### 3.4 SoftBoundary

A logical zone without physical walls (open-plan area, garden zone, etc.).

```
SoftBoundary {
  id                 : string   // UUID
  label              : string
  points             : Point2D[]  // polyline vertices (≥ 2 points)
  styleOverride      : SoftBoundaryStyle?
  colorOverride      : string?  // CSS hex
  fillStyleOverride  : ZoneFillStyle?
}
```

---

### 3.5 Wall *(runtime-derived, never persisted)*

```
Wall {
  id          : string        // deterministic (see §6)
  type        : WallType
  segment     : Segment       // mm-space line (start → end)
  thickness   : float         // mm
  roomIds     : string[]      // 1 room for external, 2 rooms for internal
  doors       : Door[]        // openings attached to this wall segment
  windows     : FloorWindow[]
  edgeSide    : RoomSide?     // internal walls only: which side of roomIds[0]
  isOverlapping: bool         // external wall that passes through another room's interior
}
```

Derived properties:
- `isInternal` — type == internal
- `isExternal` — type == external
- `rendersAsInternal` — true if isInternal OR isOverlapping (draws thicker/lighter)

---

### 3.6 DeletedWallRef *(persisted)*

Records that the user deliberately deleted an internal wall between two adjacent rooms, so
WallGenerator can skip regenerating it.

```
DeletedWallRef { roomIdA: string, roomIdB: string, edgeSide: RoomSide }
```

---

### 3.7 DeletedOverlapRef *(persisted)*

Records that the user deleted an overlapping external wall segment.

```
DeletedOverlapRef { ownerRoomId: string, otherRoomId: string, side: RoomSide }
```

---

### 3.8 Opening (abstract base)

```
Opening {
  id                  : string  // UUID
  wallId              : string  // deterministic wall ID (see §6)
  positionAlongWall   : float   // normalised 0.0–1.0 along wall segment
  widthMm             : float   // clear opening width ≥ 100 mm
  roomIds             : string[] // which room(s) own the wall
}
```

`belongsToRoom(roomId)` — checks roomIds first, falls back to wallId string matching for
files saved before the roomIds field was introduced.

---

### 3.9 Door (extends Opening)

```
Door extends Opening {
  type   : DoorType    // hinged | sliding
  swing  : DoorSwing   // left | right
  hinge  : DoorHinge   // top | bottom (ignored for sliding)
}
```

Minimum widthMm: 100 mm. Default: 900 mm.

**Serialisation:**
```json
{
  "id": "uuid",
  "wallId": "...",
  "positionAlongWall": 0.5,
  "type": "hinged",
  "swing": "left",
  "hinge": "top",
  "widthMm": 900,
  "roomIds": ["room-a", "room-b"]
}
```

---

### 3.10 FloorWindow (extends Opening)

```
FloorWindow extends Opening {
  heightMm : float  // frame height (for future elevation view), default 1200 mm
}
```

Default widthMm: 1200 mm.

**Serialisation:**
```json
{
  "id": "uuid",
  "wallId": "...",
  "positionAlongWall": 0.3,
  "widthMm": 1200,
  "heightMm": 1200,
  "roomIds": ["room-a"]
}
```

---

### 3.11 Floor

One storey. Plans may have multiple floors but the UI currently edits one at a time.

```
Floor {
  id                  : string  // UUID
  label               : string  // e.g. "Ground Floor"
  levelMm             : float   // elevation above datum (Phase 2 use), default 0
  rooms               : Room[]
  doors               : Door[]
  windows             : FloorWindow[]
  softBoundaries      : SoftBoundary[]
  deletedWallRefs     : DeletedWallRef[]
  deletedOverlapRefs  : DeletedOverlapRef[]
}
```

Derived: `openings` = doors + windows (combined list).

On load, if any door/window has empty `roomIds`, auto-populate from wallId parsing
(`_migrateRoomIds`).

---

### 3.12 AppConfig (user-configurable, stored per document)

```
AppConfig {
  internalWallThicknessMm    : float   // default 100
  externalWallThicknessMm    : float   // default 200
  doorWidthMm                : float   // default 900
  windowWidthMm              : float   // default 1200
  gridSizeMm                 : float   // default 100
  snapToleranceMm            : float   // default 150
  alignmentToleranceMm       : float   // default 200
  softBoundaryStyle          : SoftBoundaryStyle  // default dashed
  softBoundaryColor          : string  // default "#888888"
  softBoundaryDashPattern    : float[] // default [8.0, 4.0]
  dimensionsVisible          : bool    // default true
  defaultRoomLabel           : string  // default "Room"
}
```

---

### 3.13 SunSimSettings

```
SunSimSettings {
  latitude        : float  // decimal degrees, default -36.9 (Auckland NZ)
  northAngleDeg   : float  // compass rotation, default 0.0
  ceilingHeightMm : float  // default 2500
  compassLocked   : bool   // prevent accidental rotation, default false
}
```

NZ city presets (name → latitude): Auckland -36.9, Wellington -41.3, Christchurch -43.5,
Dunedin -45.9, Hamilton -37.8, Tauranga -37.7, Napier -39.5, Palmerston North -40.4.

---

### 3.14 FloorPlan (root document)

```
FloorPlan {
  id                : string    // UUID
  name              : string    // document title
  createdAt         : datetime  // ISO-8601
  modifiedAt        : datetime
  schemaVersion     : int       // current: 1
  config            : AppConfig
  floors            : Floor[]
  activeFloorIndex  : int
  sunSimSettings    : SunSimSettings
}
```

Accessor: `activeFloor` = `floors[activeFloorIndex]`.

---

### 3.15 ReferenceLayer *(runtime-only, not persisted)*

```
ReferenceLayer {
  image       : decoded raster image
  offsetX     : float  // mm, position of top-left corner
  offsetY     : float  // mm
  scaleMmPerPx: float  // default ≈ 16.93 (1:100 scale at 150 DPI)
  opacity     : float  // 0–1, default 0.5
  locked      : bool   // if true, canvas drag doesn't move image
}
```

Derived: `widthMm = image.width * scaleMmPerPx`, `heightMm = image.height * scaleMmPerPx`.

Default scale derivation: `100 × 25.4 / 150 ≈ 16.93 mm/px` (100 mm per cm at 150 DPI).

---

## 4. State Architecture

State is split into five independent stores. Each store is read-only to consumers; mutations go
through notifier methods.

### 4.1 FloorPlan Store

Holds the entire document (`FloorPlan`). The only mutation path is:

```
execute(command)  → applies command, records snapshot in history, marks dirty
undo()           → pops history, marks dirty
redo()           → pops history forward, marks dirty
load(plan)        → replaces state, clears history
replace(plan)     → ephemeral update without history (e.g. live compass drag preview)
```

### 4.2 History Store

Internal state:
```
HistoryState {
  canUndo          : bool
  canRedo          : bool
  undoDescription  : string?  // human label of the next undoable command
  redoDescription  : string?
  undoCount        : int
  redoCount        : int
}
```

The underlying `CommandHistory` stores a list of `(before: FloorPlan, after: FloorPlan,
description: string)` tuples. A cursor tracks the current position.

- `execute(cmd, plan)` → applies cmd, saves `(plan, result, desc)`, advances cursor, trims
  redo stack, returns result.
- `undo(plan)` → cursor--, returns `entries[cursor].before`.
- `redo(plan)` → returns `entries[cursor+1].after`, cursor++.
- Max entries: 100 (oldest evicted FIFO).

### 4.3 Derived Floor Store *(computed, not writable)*

Recomputes whenever `FloorPlan` changes. Holds:

```
DerivedFloorState {
  floor            : Floor           // the active floor
  walls            : Wall[]          // runtime-computed by WallGenerator
  roomAreas        : Map<id, float>  // bounds.width × bounds.height per room
  totalFloorAreaMm2: float
}
```

Only subscribes to wall-thickness config fields so other config changes don't force a
full recompute.

### 4.4 Canvas UI Store

Ephemeral UI state (does **not** affect the document):

```
CanvasState {
  currentTool : ToolMode        // active tool
  selection   : Selection?      // selected entity (sealed class, see §9)
  hover       : Selection?      // entity under cursor
  zoom        : float           // px/mm, default 0.08
  panOffset   : { x, y }        // screen-space translation in px
}
```

Notifier methods:
- `setTool(mode)` — switches tool, clears hover/selection
- `select(s?)` / `hover(s?)`
- `zoom(factor, focalPointPx)` — multiplicative, keeps focal point stationary:
  ```
  newZoom = clamp(oldZoom * factor, minZoom, maxZoom)
  panOffset += focalPoint * (1 - factor)   // approximate; exact formula in §10
  ```
- `pan(deltaPx)`
- `setPanAndZoom(zoom, pan)` — atomic update to prevent double-render
- `fitToScreen(rooms, canvasSizePx, paddingPx)` — computes zoom/pan to fit all rooms

Supporting derived values:
- `cursorMm` — current cursor position in mm (null when outside canvas)
- `snapActive` — bool, true for ~400 ms after any snap fires (visual indicator)
- `snapEnabled` — bool, toggled by G key; if false, only grid snap applies (no edge snap)

### 4.5 Save State Store

```
SaveState {
  lastSavedPath : string?  // null if never saved
  isDirty       : bool     // modified since last save/load
}
```

`markDirty()` called by FloorPlan store after every execute/undo/redo.  
`markSaved(path)` called after successful save.  
`reset()` called on new plan.

### 4.6 Sun Simulation Store

```
SunSimState {
  isActive        : bool
  isPlaying       : bool       // animation playing
  dateTime        : datetime   // current sim time
  northAngleLive  : float?     // non-null only during compass drag
}
```

Animation: samples 5:00–21:00, 1 simulated minute per ~17 ms frame (~60× speedup).

Computed derived value `sunHours: Map<roomId, float>`:
- Caches last 8 results keyed by (latitude, northAngle, date, walls hash).
- Samples every 10 minutes between 05:00–21:00 on the selected date.
- For each sample: compute solar position, determine which external walls face sun, credit
  rooms that have openings on those walls with 10/60 = 0.167 hours.

### 4.7 Reference Layer Store

```
ReferenceLayerState {
  layer          : ReferenceLayer?
  isCalibrating  : bool
  calibPoint1    : Point2D?  // first calibration point (mm)
}
```

Notifier: `setLayer`, `removeLayer`, `updateOpacity`, `updateScale`, `move(dx, dy)`,
`setOffset(x, y)`, `toggleLock`, `startCalibration`, `cancelCalibration`,
`addCalibrationPoint(mmPoint)`, `applyCalibration(p1, p2, realDistanceMm)`.

### 4.8 Theme Store

Single value: `ThemeMode` (light | dark | system). Toggled by a button in the app bar.

### 4.9 Layers / Properties Panel Visibility

Two booleans: `layersPanelVisible` (default false), `propertiesPanelVisible` (default true).

---

## 5. Command System (Undo/Redo)

### 5.1 Base Classes

```
abstract Command {
  FloorPlan execute(FloorPlan current)
  string description
}

abstract FloorCommand extends Command {
  Floor modifyFloor(Floor floor)
  // execute() = replaceActiveFloor(current, modifyFloor(current.activeFloor))
}
```

`replaceActiveFloor(plan, newFloor)` — returns a copy of `plan` with
`plan.floors[plan.activeFloorIndex]` replaced by `newFloor`.

`CompositeCommand(commands[])` — folds all commands in sequence; appears as a single undo
step with the description of the first command.

### 5.2 All Concrete Commands

#### Room commands
| Command | Description | Effect |
|---------|-------------|--------|
| `AddRoomCommand(room)` | "Add room" | Appends room to floor.rooms |
| `DeleteRoomCommand(roomId)` | "Delete room" | Removes room; also removes its doors, windows, deletedWallRefs |
| `MoveRoomCommand(roomId, newBounds)` | "Move room" | Updates bounds |
| `ResizeRoomCommand(roomId, newBounds)` | "Resize room" | Updates bounds (clamped) |
| `RenameRoomCommand(roomId, newLabel)` | "Rename room" | Updates label |
| `DuplicateRoomCommand(sourceRoomId)` | "Duplicate room" | Copies room with new UUID, offset by (500, 500) mm |
| `UpdateRoomColorCommand(roomId, colorHex?)` | "Update room color" | Sets colorOverride (null to reset) |
| `MoveRoomsCommand(roomIds[], deltas[])` | "Move rooms" | Batch move, CompositeCommand internally |
| `DeleteRoomsCommand(roomIds[])` | "Delete rooms" | Batch delete |

#### Wall commands
| Command | Description | Effect |
|---------|-------------|--------|
| `DeleteWallCommand(roomIdA, roomIdB, edgeSide)` | "Delete wall" | Appends DeletedWallRef |
| `DeleteOverlapWallCommand(ownerRoomId, otherRoomId, side)` | "Delete overlap wall" | Appends DeletedOverlapRef |

#### Door commands
| Command | Description | Effect |
|---------|-------------|--------|
| `AddDoorCommand(door)` | "Add door" | Appends to floor.doors |
| `DeleteDoorCommand(doorId)` | "Delete door" | Removes from floor.doors |
| `UpdateDoorCommand(doorId, patch)` | "Update door" | Merges type/swing/hinge/width patch |
| `MoveDoorCommand(doorId, newWallId, newPosition)` | "Move door" | Updates wallId + positionAlongWall |

#### Window commands
| Command | Description | Effect |
|---------|-------------|--------|
| `AddWindowCommand(window)` | "Add window" | Appends to floor.windows |
| `DeleteWindowCommand(windowId)` | "Delete window" | Removes from floor.windows |
| `UpdateWindowCommand(windowId, patch)` | "Update window" | Merges width/height patch |
| `MoveWindowCommand(windowId, newWallId, newPosition)` | "Move window" | Updates wallId + positionAlongWall |

#### Soft boundary commands
| Command | Description | Effect |
|---------|-------------|--------|
| `AddSoftBoundaryCommand(boundary)` | "Add zone" | Appends to floor.softBoundaries |
| `DeleteSoftBoundaryCommand(boundaryId)` | "Delete zone" | Removes from floor.softBoundaries |
| `UpdateSoftBoundaryCommand(boundaryId, patch)` | "Update zone" | Merges label/points/style/color/fill |
| `MoveSoftBoundaryCommand(boundaryId, delta)` | "Move zone" | Translates all points |
| `MoveZoneVertexCommand(boundaryId, vertexIndex, newPoint)` | "Move zone vertex" | Updates one point |

#### Document commands
| Command | Description | Effect |
|---------|-------------|--------|
| `RenamePlanCommand(newName)` | "Rename plan" | Updates FloorPlan.name |
| `UpdateConfigCommand(config)` | "Update settings" | Updates FloorPlan.config |
| `UpdateSunSimSettingsCommand(settings)` | "Update sun settings" | Updates FloorPlan.sunSimSettings |

---

## 6. Wall Generation Algorithm

`WallGenerator` is a pure function: `(Floor, internalThicknessMm, externalThicknessMm) → Wall[]`.
It is called every time the active floor changes and the result is never stored.

### 6.1 Deterministic Wall IDs

**Internal wall** ID format:
```
"internal:{minRoomId}:{maxRoomId}:{side}"
```
where `minRoomId`/`maxRoomId` are the two room IDs sorted lexicographically, and `side` is the
`RoomSide` of the *first* room (the one whose right/top/etc. edge the wall is on).

Example: rooms `"aaa"` and `"bbb"` sharing right edge of `"aaa"`:
```
"internal:aaa:bbb:right"
```

**External wall** ID format:
```
"external:{roomId}:{side}:{segIndex}"
```
where `segIndex` is the index of this segment on that side (there can be multiple if a room has
gaps on one side due to adjacent rooms).

### 6.2 Shared Edge Detection

For every pair of rooms (A, B):

1. For each of the 4 sides of A, check if A's edge on that side is coincident with B's opposite
   edge within `wallAdjacencyTolMm = 1 mm`.
2. Compute the 1-D overlap on the perpendicular axis. If overlap > 1 mm, a shared edge exists.
3. Check `floor.deletedWallRefs` — if a `DeletedWallRef` exists for this (A, B, side) triple,
   skip.
4. Otherwise, create an internal `Wall`:
   - `type = internal`
   - `thickness = internalThicknessMm`
   - `segment` = the overlapping portion (start → end, left-to-right or top-to-bottom)
   - `roomIds = [idA, idB]`
   - `edgeSide` = the side of room A

### 6.3 External Wall Generation

For each room R, for each of its 4 sides:

1. Collect all shared edges on this side (from step 6.2).
2. Sort them along the wall direction.
3. Find the "gaps" — portions of the room edge not covered by any shared edge.
4. For each gap segment, check `floor.deletedOverlapRefs`. If not deleted, generate an external wall:
   - Determine if the gap segment passes through the interior of any *other* room.
   - If yes: `isOverlapping = true`, renders as internal.
   - `type = external`, `thickness = externalThicknessMm`, `roomIds = [R.id]`.

### 6.4 Opening Attachment

For each `Door` and `FloorWindow` in the floor:
- Find the `Wall` whose deterministic ID matches the opening's `wallId`.
- Add the opening to `wall.doors` / `wall.windows`.
- If no wall matches (wall was deleted), the opening is orphaned and invisible.

---

## 7. Snap Engine

Called during `DrawRoomHandler` and `SelectHandler` (drag/resize) to produce snapped
coordinates plus guide lines.

### 7.1 `snapPoint(point, anchor, rooms, config) → Point2D`

1. **Grid snap**: round `point.x` and `point.y` independently to nearest `config.gridSizeMm`
   multiple.
2. **Edge snap** (only if `snapEnabled`): for each room R (excluding the dragged room):
   - Collect candidate snap X-values: `R.bounds.left`, `R.bounds.right`
   - Collect candidate snap Y-values: `R.bounds.top`, `R.bounds.bottom`
   - If `|point.x - candidate| < config.snapToleranceMm` AND the rooms have non-zero vertical
     overlap (> `config.alignmentToleranceMm`), override `result.x = candidate`.
   - Same logic for Y.
3. Return snapped point.

### 7.2 `snapPointWithLines(...)` → `(Point2D, Segment[])`

Same as above, but also returns the guide line segments to draw on the overlay:
- One horizontal segment if Y was snapped to an edge.
- One vertical segment if X was snapped to an edge.

### 7.3 `snapMoveRect(rect, rooms, config) → Rect2D`

Snaps all four edges of a rectangle independently (used when moving a room):
1. Snap `rect.left`, `rect.right`, `rect.top`, `rect.bottom` to nearby room edges.
2. Apply only the closest snap per axis, preserve rectangle dimensions (translate without
   distorting).

---

## 8. Hit Testing

All hit tests work in mm-space. Tolerance = `AppConstants.hitTolerancePx / zoom` mm.

### 8.1 Priority Order

```
hitTest(point, rooms, walls, boundaries, zoom) → HitTestResult?
```

Check in this order (first match wins):
1. **Resize handle** — if a single room is selected, check 8 handle positions first
2. **Door** — check all doors on all walls
3. **Window** — check all windows on all walls
4. **Wall** (internal/overlapping only, not plain external)
5. **Soft boundary** — check polyline proximity
6. **Room** — point-in-rect check

### 8.2 HitTestResult Types

```
HitDoor      { door, wall }
HitWindow    { window, wall }
HitWall      { wall }
HitSoftBoundary { boundary }
HitRoom      { room }
HitResizeHandle { room, handle: ResizeHandle }
```

### 8.3 Resize Handles

8 handles around a selected room's bounding box:

```
ResizeHandle: topLeft | top | topRight | right | bottomRight | bottom | bottomLeft | left
```

Handle positions (mm):
```
topLeft     = { bounds.left,             bounds.top             }
top         = { bounds.left + width/2,   bounds.top             }
topRight    = { bounds.right,            bounds.top             }
right       = { bounds.right,            bounds.top + height/2  }
bottomRight = { bounds.right,            bounds.bottom          }
bottom      = { bounds.left + width/2,   bounds.bottom          }
bottomLeft  = { bounds.left,             bounds.bottom          }
left        = { bounds.left,             bounds.top + height/2  }
```

### 8.4 Door Geometry (DoorGeo)

For a hinged door on a wall segment:

```
DoorGeo {
  hinge    : Point2D  // pivot point on wall
  leafEnd  : Point2D  // end of door leaf (fully open position)
  startAngle: float   // arc start angle (radians)
  sweepAngle: float   // arc sweep (radians, typically π/2)
}
```

- `positionAlongWall` maps to a point on the wall segment.
- `swing` (left/right) and `hinge` (top/bottom of wall endpoint) determine which side
  the door opens.
- The arc radius = `door.widthMm`.

For a sliding door: draw two parallel lines (door track) centred on position, extending
`widthMm/2` each direction along wall.

### 8.5 Wall Geometry Utilities

```
WallBasis {
  length: float    // mm
  wdx, wdy: float  // unit vector along wall (start → end)
  pdx, pdy: float  // unit vector perpendicular (CCW 90°)
}

pointAtT(segment, t) → Point2D  // segment.start + t * length * (wdx, wdy)
wallOutwardSign(wall, basis) → float  // +1 outward, -1 inward relative to owning room
```

`projectOntoSegment(point, segment) → float` — unclamped normalised t.  
`clampOpeningPosition(point, segment, widthMm) → float` — clamped so opening fits on wall.  
`pointToSegmentDistance(point, segment) → float` — shortest distance, clamped to segment ends.

---

## 9. Tool System

### 9.1 Selection (sealed class)

```
Selection =
  | RoomSelection      { roomId: string }
  | MultiRoomSelection { roomIds: Set<string> }
  | WallSelection      { wallId: string }
  | DoorSelection      { doorId: string }
  | WindowSelection    { windowId: string }
  | SoftBoundarySelection { boundaryId: string }
```

### 9.2 ToolHandler Interface

Every tool implements:

```
ToolHandler {
  activate(canvas)
  deactivate(canvas)
  onPointerDown(event, canvas, context)
  onPointerMove(event, canvas, context)
  onPointerUp(event, canvas, context)
  onHover(event, canvas, context)
  onKeyEvent(event, canvas, context) → bool   // return true to consume
  cursor(canvasState) → MouseCursor

  // Overlay data (polled by renderer)
  ghostRect(rooms, config) → Rect2D?
  additionalGhostRects(rooms, config) → Rect2D[]
  ghostRoomIds → Set<string>
  marqueeRect → Rect2D?
  isMovingGhost → bool
  showHandles → bool

  // Door ghost
  ghostDoorWall → Wall?
  ghostDoorPosition(config) → float?
  ghostDoorWidthOverride → float?
  ghostDoorSwing → DoorSwing

  // Window ghost
  ghostWindowWall → Wall?
  ghostWindowPosition(config) → float?
  ghostWindowWidthOverride → float?
  ghostWindowId → string?

  // Soft boundary ghost
  boundaryInProgress → Point2D[]
  boundaryGhostEnd → Point2D?

  // Snap guides
  snapLines → Segment[]
  zoneGhostPoints → Point2D[]?

  // Measure tool
  measureStart → Point2D?
  measureEnd → Point2D?
  measureGhost → Point2D?

  highlightedWallId → string?
}
```

`ToolCanvas` — interface the canvas provides to handlers:
```
ToolCanvas {
  context       // UI context for dialogs
  mounted       // whether canvas is still alive
  canvasState   // current CanvasState
  refresh(fn)   // setState equivalent
  toMm(offset)  // screen coords → mm
  execute(cmd)  // dispatch command
  select(s?)    // update selection
  hover(s?)     // update hover
}
```

`ToolContext` — read-only data bundle per event:
```
ToolContext {
  rooms       : Room[]
  walls       : Wall[]
  boundaries  : SoftBoundary[]
  config      : AppConfig
}
```

### 9.3 Tool Registry

A registry maps `ToolMode → ToolHandler` and stores metadata:

```
ToolRegistration {
  mode              : ToolMode
  handler           : ToolHandler
  icon              : Icon
  tooltip           : string    // "Draw Room  (R)"
  shortcutKey       : Key?
  shortcutLabel     : string?   // "R"
  shortcutDescription: string?  // "Draw room"
  showDividerBefore : bool
}
```

Built-in registrations (in order):
| Key | Mode | Tooltip |
|-----|------|---------|
| S | select | Select  (S) |
| R | drawRoom | Draw Room  (R) |
| D | placeDoor | Place Door  (D) |
| W | placeWindow | Place Window  (W) |
| B | drawSoftBoundary | Zone  (B) |
| M | measure | Measure  (M) |

### 9.4 SelectHandler Behaviour

**Hover:** on every mouse move, run `hitTest` and set hover.

**Click (no drag):**
- Hit nothing → deselect
- Hit door → `DoorSelection`
- Hit window → `WindowSelection`
- Hit wall (internal/overlapping) → `WallSelection`
- Hit soft boundary → `SoftBoundarySelection`
- Hit room → `RoomSelection`

**Ctrl+click room:** toggle in/out of `MultiRoomSelection`.

**Drag (after threshold 4 px):**
- On `RoomSelection` — move room (dispatch `MoveRoomCommand` on release)
- On `MultiRoomSelection` — move all (dispatch `MoveRoomsCommand`)
- On `HitResizeHandle` — resize room (dispatch `ResizeRoomCommand`)
- On `DoorSelection` — slide door along wall (dispatch `MoveDoorCommand`)
- On `WindowSelection` — slide window along wall (dispatch `MoveWindowCommand`)
- On `SoftBoundarySelection` — move boundary (dispatch `MoveSoftBoundaryCommand`)
- On empty space — start marquee (rubber-band selection)

**Marquee completion:** select all rooms whose bounding-box centre falls inside the marquee.

**Double-click room:** open rename dialog → `RenameRoomCommand`.

**Right-click room:** context menu with Rename / Duplicate / Delete options.

**Delete key (with room selected):** if room has openings, show confirmation dialog first.

**Shift+drag while drawing:** constrain room to square (DrawRoomHandler).

**Arrow keys (nudge):** 10 mm per press, 100 mm with Shift.

### 9.5 DrawRoomHandler Behaviour

- `onPointerDown`: record anchor point.
- `onPointerMove`: compute rect from anchor → current (snapped via SnapEngine), update
  `ghostRect`. If Shift held, force square.
- `onPointerUp`: if rect ≥ `minRoomSizeMm` in both dimensions, dispatch `AddRoomCommand`.
  Select the new room. Return to select tool.

### 9.6 PlaceDoorHandler Behaviour

- `onHover`: find nearest wall (external or internal). Show `ghostDoorWall` + ghost position.
- `onPointerDown`: place door at current ghost position → dispatch `AddDoorCommand`. Return
  to select tool.
- Ghost door tracks cursor position along wall; position is clamped so the full opening width
  fits within the wall segment.

### 9.7 PlaceWindowHandler Behaviour

Same as PlaceDoor, but:
- Only attaches to **external** walls (not internal).
- `ghostWindowId` is populated during drag to allow in-progress sizing.

### 9.8 DrawBoundaryHandler Behaviour

- `onPointerDown`: add point to `boundaryInProgress`.
- `onHover`: update `boundaryGhostEnd` (live preview of next segment).
- **Enter key**: if `boundaryInProgress.length ≥ 2`, dispatch `AddSoftBoundaryCommand`.
  Clear state.
- **Escape**: cancel and clear state.

### 9.9 MeasureHandler Behaviour

- First click: set `measureStart`.
- Mouse move: update `measureGhost`.
- Second click: set `measureEnd`. Display distance = `measureStart.distanceTo(measureEnd)` in mm.
- Third click or Escape: reset.
- No commands dispatched (read-only).

---

## 10. Canvas Rendering

The canvas is a resizable widget that renders everything via a custom 2-D painter.

### 10.1 Layer Stack (bottom to top)

1. **Grid** — dotted or line grid at `config.gridSizeMm` intervals
2. **Reference layer** — semi-transparent background image (if loaded)
3. **Floor plan** — rooms, walls, soft boundaries, doors, windows, room labels, dimensions
4. **Sun illumination** — if sun sim active: floor-level shading of lit areas
5. **Sun hours badges** — room label overlays showing estimated daily sun hours
6. **Sun direction** — compass rose + animated sun disk
7. **Rulers** — top ruler (X axis), left ruler (Y axis), graduated in metres
8. **Scale bar** — bottom-left, shows e.g. "5 m"
9. **Overlay** — ghosts, resize handles, selection highlight, snap guide lines, marquee, measure

### 10.2 Room Rendering

- Fill rectangle with `room.colorOverride` or a default palette colour (cycling through a
  set of muted colours based on room index).
- Stroke the rectangle outline.
- Draw room label at `bounds.centre + labelOffset` if `isLabelVisible`.
- If `config.dimensionsVisible`: draw dimension annotations on each side (width in mm or m).

### 10.3 Wall Rendering

**External walls** (not isOverlapping):
- Draw a rectangle centred on the wall segment, extending `externalThicknessMm/2` outward
  from the room's perimeter edge.
- Fill with a dark colour (exterior wall colour from theme).

**Internal walls** (and isOverlapping):
- Draw a rectangle centred on the shared edge, `internalThicknessMm` thick.
- Fill with a lighter colour (interior wall colour from theme).
- Selected or hovered: highlight outline.

### 10.4 Door Rendering

**Hinged door:**
- Draw a line from hinge point to leaf end (the door leaf).
- Draw an arc from the closed position to the open position (quarter-circle, radius = widthMm).
- Draw a gap in the wall segment where the door opening is.

**Sliding door:**
- Draw two parallel lines along the wall showing the track and panel.
- Draw a gap in the wall.

### 10.5 Window Rendering

- Draw a gap in the wall segment.
- Draw three parallel lines across the gap (frame + glazing symbol).

### 10.6 Soft Boundary Rendering

- Draw a polyline connecting all `points`.
- Style:
  - `dashed` — dashed line with `softBoundaryDashPattern`
  - `dotted` — dotted line
  - `coloured` — solid coloured line
  - `hatched` — diagonal hatching fill
- Label at centroid of points.

### 10.7 Overlay Rendering

The overlay painter reads from the active tool handler and draws:

- **Ghost rectangle** — dashed rect during room drawing
- **Ghost door/window** — translucent symbol at cursor
- **Marquee** — dashed rectangle during rubber-band selection
- **Resize handles** — 8 filled circles at handle positions around selected room
- **Soft boundary in-progress** — live polyline with ghost segment to cursor
- **Snap lines** — blue/green guide lines (returned by SnapEngine)
- **Selection highlight** — coloured outline + animated pulse on entity
- **Measure line** — line between two points with distance label

### 10.8 Grid Rendering

Draw lines or dots at every `config.gridSizeMm` interval within the visible viewport.
Only draw grid cells that fall within the viewport bounds (avoid rendering millions of lines
on large plans at low zoom).

### 10.9 Rulers

Horizontal ruler at top, vertical ruler at left. Tick marks at regular mm intervals (spacing
adapts to zoom so there are always 5–15 visible ticks across the ruler). Labels in metres.

### 10.10 Scale Bar

Bottom-left of canvas. Select a round number of metres that fits in ~100 px. Draw a bar and
label, e.g. "⎢—————⎢ 5 m".

### 10.11 Zoom & Pan

```
screenPos = mmPos * zoom + panOffset

// Zoom around focal point focalPx:
newZoom = clamp(oldZoom * factor, minZoom, maxZoom)
newPan  = focalPx - (focalPx - oldPan) * (newZoom / oldZoom)
```

Pan inputs:
- Scroll wheel → zoom by `zoomStep = 0.1` factor
- Middle-mouse drag → pan
- Space + left-drag → pan
- Two-finger pinch (touch) → zoom + pan simultaneously

`fitToScreen(rooms, canvasSizePx, paddingPx)`:
1. Compute union bounding box of all rooms.
2. Compute zoom = min(canvasWidth / bbWidth, canvasHeight / bbHeight) × (1 - padding/canvas).
3. Compute pan so bounding box centre maps to canvas centre.

---

## 11. Persistence & File Format

### 11.1 File Extension

`.ftyjson` ("Floorytime JSON"). Plain UTF-8 JSON, pretty-printed.

### 11.2 Full JSON Schema

```json
{
  "id": "UUID string",
  "name": "My House",
  "createdAt": "2025-01-15T09:00:00.000Z",
  "modifiedAt": "2025-05-30T14:30:00.000Z",
  "schemaVersion": 1,
  "config": {
    "internalWallThicknessMm": 100,
    "externalWallThicknessMm": 200,
    "doorWidthMm": 900,
    "windowWidthMm": 1200,
    "gridSizeMm": 100,
    "snapToleranceMm": 150,
    "alignmentToleranceMm": 200,
    "softBoundaryStyle": "dashed",
    "softBoundaryColor": "#888888",
    "softBoundaryDashPattern": [8.0, 4.0],
    "dimensionsVisible": true,
    "defaultRoomLabel": "Room"
  },
  "floors": [
    {
      "id": "UUID",
      "label": "Ground Floor",
      "levelMm": 0,
      "rooms": [
        {
          "id": "UUID",
          "label": "Living Room",
          "bounds": { "x": 0, "y": 0, "width": 5000, "height": 4000 },
          "labelOffset": { "x": 0, "y": 0 },
          "isLabelVisible": true,
          "colorOverride": null
        }
      ],
      "doors": [
        {
          "id": "UUID",
          "wallId": "external:room-uuid:right:0",
          "positionAlongWall": 0.4,
          "type": "hinged",
          "swing": "left",
          "hinge": "top",
          "widthMm": 900,
          "roomIds": ["room-uuid"]
        }
      ],
      "windows": [
        {
          "id": "UUID",
          "wallId": "external:room-uuid:top:0",
          "positionAlongWall": 0.5,
          "widthMm": 1200,
          "heightMm": 1200,
          "roomIds": ["room-uuid"]
        }
      ],
      "softBoundaries": [
        {
          "id": "UUID",
          "label": "Kitchen Area",
          "points": [
            { "x": 0, "y": 0 },
            { "x": 3000, "y": 0 },
            { "x": 3000, "y": 2000 }
          ],
          "styleOverride": null,
          "colorOverride": null,
          "fillStyleOverride": null
        }
      ],
      "deletedWallRefs": [
        {
          "roomIdA": "UUID-A",
          "roomIdB": "UUID-B",
          "edgeSide": "right"
        }
      ],
      "deletedOverlapRefs": [
        {
          "ownerRoomId": "UUID",
          "otherRoomId": "UUID-B",
          "side": "top"
        }
      ]
    }
  ],
  "activeFloorIndex": 0,
  "sunSimSettings": {
    "latitude": -36.9,
    "northAngleDeg": 0.0,
    "ceilingHeightMm": 2500.0,
    "compassLocked": false
  }
}
```

### 11.3 Load-time Migrations

On loading a file:
1. Clamp all room bounds to `[300, 100000]` mm.
2. For any door/window with empty `roomIds`, extract the room ID from `wallId` using
   the deterministic ID format and populate `roomIds`.
3. If `schemaVersion` is missing, treat as version 0 (same as above).

### 11.4 Save Triggers

- **Ctrl+S** — save to `lastSavedPath` (show Save As dialog if no path)
- **Ctrl+Shift+S** — Save As
- **File > Save / Save As** in file toolbar

---

## 12. Export System

```
FloorPlanExporter {
  mimeType     : string
  fileExtension: string
  label        : string
  export(plan) → Uint8List
  exportFromContext(plan, context) → Uint8List  // for text rendering
  withSunConfig(config?) → FloorPlanExporter    // configure sun overlay
}
```

Planned exporters (not all implemented in v1):
- **JSON** (`.ftyjson`) — re-export the save file
- **PNG** — raster render of the floor plan
- **SVG** — vector render
- **PDF** — PDF with optional layers

Export workflow:
1. User triggers export from file toolbar.
2. Select format from dialog.
3. Call `exporter.exportFromContext(plan, context)`.
4. Pass bytes to storage service `exportBytes(bytes, filename, mimeType)`.

---

## 13. UI Layout

```
┌─────────────────────────────────────────────────────────────────────────┐
│  AppBar: [plan name (clickable, dirty dot)] [fit] [undo] [redo]         │
│          [shortcuts] [theme toggle] [settings]                          │
├─────────────────────────────────────────────────────────────────────────┤
│  FileToolbar: [New] [Open] [Save] [Save As] [Export ▾]                  │
├────────┬────────────┬────────────────────────────┬─────────┬────────────┤
│ Tool   │ Layers     │                            │ Sun Sim │ Properties │
│ bar    │ Panel      │      FloorPlanCanvas        │ Panel   │ Panel      │
│ (vert) │ (optional) │      (expandable)           │(visible │ (optional) │
│        │            │                            │ if sim  │            │
│ S      │            │                            │ active) │            │
│ R      │            │                            │         │            │
│ D      │            │                            │         │            │
│ W      │            │                            │         │            │
│ B      │            │                            │         │            │
│ M      │            │                            │         │            │
├────────┴────────────┴────────────────────────────┴─────────┴────────────┤
│  StatusBar: [cursor x/y m] [snap icon] [tool label]   [area m²] [zoom%] │
└─────────────────────────────────────────────────────────────────────────┘
```

### 13.1 AppBar

- **Plan name** — click to open rename dialog. Shows a `•` prefix and bold text when dirty
  (`isDirty = true`).
- **Fit/Zoom** button — if a room is selected: zoom to that room; otherwise fit all rooms.
  Icon changes between `fit_screen` and `center_focus_strong` accordingly.
- **Undo / Redo** buttons — disabled when nothing to undo/redo. Tooltips show
  `"Undo: {description} · {n} steps (Ctrl+Z)"`.
- **Shortcuts** — opens keyboard shortcuts dialog (table of key → action).
- **Theme toggle** — switches light/dark mode.
- **Settings** — opens `AppConfig` dialog.

### 13.2 File Toolbar

Horizontal row below app bar. Buttons: New, Open, Save, Save As, Export (with dropdown for
format selection).

### 13.3 Vertical Tool Bar

Left side, icons stacked vertically. Each button shows the icon; hovering shows tooltip with
shortcut. Active tool is highlighted.

### 13.4 Layers Panel (toggle visible)

Left of canvas. Lists all entities on the active floor. Entity types grouped (rooms, openings,
zones). Clicking an entity selects it. Visibility toggles per entity (if implemented).

### 13.5 Properties Panel (right, toggle visible)

Displays editable properties of the currently selected entity. Panel content switches on
selection type:

**Room selected:**
- Name (text input)
- Position: X, Y (number inputs, mm)
- Size: W, H (number inputs, mm, clamped)
- Colour picker (with reset-to-default option)
- Label visible toggle

**Door selected:**
- Type: hinged / sliding (radio/select)
- Swing: left / right
- Hinge: top / bottom (only for hinged)
- Width (number input, mm)
- Delete button

**Window selected:**
- Width (number input, mm)
- Height (number input, mm)
- Delete button

**Soft boundary selected:**
- Name (text input)
- Style (select: dashed/dotted/coloured/hatched)
- Colour picker
- Fill style (none/solid/hatched)
- Delete button

### 13.6 Sun Simulation Panel (right, visible when sim active)

- On/Off toggle
- Play/Pause button (for animated playback)
- Date picker
- Hour slider (0–24, shows current hour)
- City preset buttons (Auckland, Wellington, etc.)
- North angle input (degrees)
- Latitude input (decimal degrees)
- Ceiling height input (mm)
- Compass lock toggle

### 13.7 Status Bar

24 px tall bar at bottom. Left to right:
- Cursor position: `x: {m} m   y: {m} m` (fixed 180 px width)
- Snap icon (grid_on/grid_off); dim when not snapping, bright + primary colour during active snap
- Active tool label (animated crossfade on change)
- Spacer
- Total floor area: `{n.n} m²`
- Divider
- Zoom: `–` button, `{n}%` (clickable to enter exact %, defaults 5–1000%), `+` button

---

## 14. Sun Simulation

### 14.1 Solar Position Algorithm

Given latitude (°) and datetime:

1. Compute day-of-year `N`.
2. Compute solar declination `δ = 23.45° × sin(360/365 × (N - 81))` (degrees).
3. Compute hour angle `H = 15° × (localHour - 12)`.
4. Compute solar altitude `h`:
   ```
   sin(h) = sin(lat) × sin(δ) + cos(lat) × cos(δ) × cos(H)
   ```
5. Compute solar azimuth `A` (compass bearing from north):
   ```
   cos(A) = (sin(δ) - sin(lat) × sin(h)) / (cos(lat) × cos(h))
   A in [0, 360) with sign correction for afternoon
   ```

Returns `SolarPosition { azimuthDeg, altitudeDeg }`.

### 14.2 Sun Direction Vector

```
northAngleDeg = sunSimSettings.northAngleDeg  // compass orientation of the plan
relAzimuth = azimuthDeg - northAngleDeg
dx = sin(relAzimuth in radians)
dy = -cos(relAzimuth in radians)  // y flipped (screen coords)
```

### 14.3 Room Illumination Logic

For each sample time:
- If `altitudeDeg ≤ 0`: skip (below horizon).
- Compute sun direction vector `(dx, dy)`.
- For each external wall with at least one door or window:
  - Compute wall outward normal (perpendicular pointing outside the room).
  - `dot = wallNormal · sunDirection`. If `dot > 0`: wall faces sun.
  - Mark the room(s) adjacent to this wall as "receiving sun" at this sample.
- Accumulate 10/60 hours per marked room per sample.

### 14.4 Rendering

When sun sim is active:
- Draw translucent yellow/orange shading on floors of rooms that are currently receiving sun.
- Show sun-hour badges on room labels (e.g. "☀ 4.3 h").
- Show compass rose widget (fixed position, bottom-left of canvas) with north arrow and
  rotating sun disk position.
- Optionally animate the sun disk moving across the compass face during playback.

---

## 15. Reference Layer

A background raster image (PNG/JPEG) or PDF page that can be loaded as a tracing guide.

### 15.1 Loading

- Accept PNG, JPEG, PDF (first page only in Phase 1).
- Decode to a raster image.
- Default position: (0, 0) mm top-left.
- Default scale: `16.93 mm/px` (1:100 architectural drawing scanned at 150 DPI).

### 15.2 Calibration

Two-point scale calibration:
1. User clicks "Calibrate" in Reference Layer panel.
2. User clicks first point on canvas (mm position recorded).
3. User clicks second point on canvas.
4. Dialog asks for the real distance between these points (mm).
5. New `scaleMmPerPx = realDistanceMm / pixelDistance`.

### 15.3 Interaction

- If `locked = false`: dragging the image in select mode moves it (updates offsetX/Y).
- Opacity adjustable via slider.
- Lock button prevents accidental moves.

---

## 16. Keyboard Shortcuts

| Key(s) | Action |
|--------|--------|
| S | Switch to Select tool |
| R | Switch to Draw Room tool |
| D | Switch to Place Door tool |
| W | Switch to Place Window tool |
| B | Switch to Zone (soft boundary) tool |
| M | Switch to Measure tool |
| Home | Fit to screen; if room selected, zoom to selection |
| Space + drag | Pan canvas |
| Arrow keys | Pan canvas (nothing selected) or nudge room 10 mm |
| Shift + Arrow | Pan faster / nudge room 100 mm |
| Escape | Cancel action / return to Select tool / deselect |
| Delete / Backspace | Delete selected entity (confirmation if room has openings) |
| Ctrl+Z | Undo |
| Ctrl+Y / Ctrl+Shift+Z | Redo |
| Ctrl+A | Select all rooms |
| Ctrl+Shift+A | Deselect all |
| Ctrl+D | Duplicate selected room(s) |
| Ctrl+0 | Zoom to 100% |
| Ctrl+S | Save |
| Ctrl+O | Open |
| G | Toggle snap on/off |
| Shift + drag (draw) | Constrain room to square |
| Shift + click | Add to / remove from multi-selection |
| Enter | Finish drawing zone (DrawBoundaryHandler) |
| Double-click room | Rename room |
| Right-click room | Context menu: Rename / Duplicate / Delete |
| ? | Show keyboard shortcuts dialog |
| Scroll wheel | Zoom in/out at cursor position |

---

## 17. Configuration & Constants

### 17.1 AppConfig Defaults (user-configurable, stored in document)

| Field | Default | Range |
|-------|---------|-------|
| internalWallThicknessMm | 100 | > 0 |
| externalWallThicknessMm | 200 | > 0 |
| doorWidthMm | 900 | ≥ 100 |
| windowWidthMm | 1200 | ≥ 100 |
| gridSizeMm | 100 | > 0 |
| snapToleranceMm | 150 | ≥ 0 |
| alignmentToleranceMm | 200 | ≥ 0 |
| softBoundaryStyle | dashed | enum |
| softBoundaryColor | #888888 | CSS hex |
| softBoundaryDashPattern | [8.0, 4.0] | [onMm, offMm] |
| dimensionsVisible | true | bool |
| defaultRoomLabel | "Room" | string |

### 17.2 AppConstants (non-configurable)

| Constant | Value | Notes |
|----------|-------|-------|
| defaultZoom | 0.08 px/mm | Starting zoom |
| minZoom | 0.01 px/mm | ~80 m visible on 800 px canvas |
| maxZoom | 5.0 px/mm | |
| zoomStep | 0.1 | Multiplicative per scroll tick |
| minRoomSizeMm | 300 | Both dimensions |
| maxRoomSizeMm | 100000 | 100 m |
| minOpeningWidthMm | 100 | Doors and windows |
| maxUndoHistory | 100 | Oldest evicted FIFO |
| hitTolerancePx | 8 | Scales with zoom: hitTol / zoom mm |
| resizeHandleSizePx | 8 | Handle circle diameter |
| dragThresholdPx | 4 | Min move before drag starts |
| degenerateEpsilonMm | 0.01 | Treat as zero length |
| wallAdjacencyTolMm | 1.0 | Shared-edge detection tolerance |
| saveFileExtension | "ftyjson" | |
| snapActiveDurationMs | 400 | Flash duration of snap indicator |
| doubleClickMaxMs | 350 | Max time for double-click |
| doubleClickMaxDeltaPx | 20 | Max movement for double-click |

### 17.3 Theme

Seed colour: `#8B7355` (warm brown). Material Design 3 colour scheme generated from seed.
Both light and dark variants. Custom semantic colours for floor plan rendering:

| Token | Light | Dark |
|-------|-------|------|
| roomFill | warm cream | dark slate |
| roomStroke | medium grey | light grey |
| internalWall | medium grey, semi-transparent | lighter grey |
| externalWall | dark grey | near-white |
| doorColor | accent brown | accent warm |
| windowColor | sky blue | light blue |
| selectionColor | primary blue | primary blue |
| hoverColor | primary blue 50% opacity | same |
| gridColor | very light grey | very dark grey |
| dimensionText | medium grey | medium grey |

---

## 18. Critical Invariants

These must hold at all times. Violating them causes subtle bugs that are hard to reproduce.

1. **All spatial values in mm.** Never store pixels. Convert via `zoom` only for rendering.

2. **Immutable models.** No entity is modified in place. All changes return new copies.
   The undo system depends on this — it stores FloorPlan snapshots.

3. **Walls are runtime-only.** `WallGenerator` is called after every floor change and its
   output is not persisted. Never try to save a `Wall` object.

4. **Deterministic wall IDs.** The IDs must be computed identically from the same room data,
   every time, on every machine. Opening `wallId` fields must continue to resolve after
   the user closes and reopens the file. Any change to the ID algorithm must include a
   migration that rewrites existing `wallId` values.

5. **roomIds on openings must be populated.** The legacy fallback (parsing wallId) is only
   for files that pre-date the field. New openings always receive correct `roomIds`.

6. **Snap priority: grid first, then edge.** Do not snap to edges when snap is disabled (G
   key). When snap is enabled and an edge is within tolerance, edge snap overrides grid snap.

7. **No state mutation during rendering.** Painters are pure functions of the current state.
   They must not call setters, dispatch commands, or trigger reactive updates.

8. **Command execute is pure.** `Command.execute(plan)` takes a FloorPlan and returns a new
   FloorPlan. It has no side effects. This is required for the undo snapshot system.

9. **WallAdjacencyTolMm must match opening-attachment tolerance.** The tolerance used to
   detect shared edges must equal the tolerance used to match openings to walls, otherwise
   a wall and its opening can get out of sync.

10. **Room bounds clamped on creation and resize.** Width and height must always be in
    `[minRoomSizeMm, maxRoomSizeMm]`. Enforce at the command level, not the UI level.

---

## 19. Data-Flow Walkthrough

### Drawing a room end-to-end

```
1.  User presses R
    → canvasState.setTool(drawRoom)
    → canvas calls DrawRoomHandler.activate()

2.  User clicks and holds at (screen 200, 150)
    → toMm(200, 150) = (anchor.x, anchor.y) in mm
    → DrawRoomHandler.onPointerDown stores anchor

3.  User drags to (screen 350, 280)
    → DrawRoomHandler.onPointerMove:
        rawRect = Rect2D(anchor, current)
        snappedCorner = SnapEngine.snapPoint(current, anchor, rooms, config)
        ghostRect = Rect2D(anchor, snappedCorner)
        canvas.refresh()

4.  OverlayPainter reads handler.ghostRect → draws dashed rectangle

5.  User releases mouse
    → DrawRoomHandler.onPointerUp:
        if (ghostRect.width >= 300 && ghostRect.height >= 300):
          room = Room(id: uuid(), label: config.defaultRoomLabel, bounds: ghostRect, ...)
          canvas.execute(AddRoomCommand(room))
          canvas.select(RoomSelection(room.id))
          canvasState.setTool(select)

6.  canvas.execute → floorPlan.notifier.execute(cmd)
    → history.notifier.execute(cmd, currentFloorPlan):
        newFloorPlan = cmd.execute(currentFloorPlan)
        history.push(before: currentFloorPlan, after: newFloorPlan, desc: "Add room")
        return newFloorPlan
    → floorPlan.state = newFloorPlan
    → saveState.markDirty()

7.  derivedFloor recomputes:
    → WallGenerator(floor, config) → new Wall[]
    → roomAreas updated
    → totalFloorAreaMm2 updated

8.  FloorPlanPainter re-renders with new room and its generated walls

9.  StatusBar shows updated total area

10. AppBar title shows "•" dirty indicator
```

### Undo

```
1.  User presses Ctrl+Z
    → floorPlan.notifier.undo()
    → history.notifier.undo(currentFloorPlan):
        cursor--
        return entries[cursor].before
    → floorPlan.state = entries[cursor].before (room is gone)
    → saveState.markDirty()
    → derivedFloor recomputes without the room
    → canvas repaints
```

### Placing a door

```
1.  User presses D → tool = placeDoor

2.  User moves cursor near an external wall segment
    → PlaceDoorHandler.onHover:
        nearest = HitTester.nearestExternalWallAtPoint(mmPos, walls, zoom)
        t = GeometryUtils.clampOpeningPosition(mmPos, nearest.segment, config.doorWidthMm)
        handler.ghostDoorWall = nearest
        handler.ghostDoorPosition = t
        canvas.refresh()

3.  OverlayPainter draws door ghost on wall

4.  User clicks
    → PlaceDoorHandler.onPointerDown:
        door = Door(
          id: uuid(), wallId: nearest.id,
          positionAlongWall: t,
          type: hinged, swing: left, hinge: top,
          widthMm: config.doorWidthMm,
          roomIds: nearest.roomIds
        )
        canvas.execute(AddDoorCommand(door))
        canvas.select(DoorSelection(door.id))
        canvasState.setTool(select)

5.  WallGenerator re-attaches door to wall on next recompute
    → FloorPlanPainter renders door symbol
```

---

*End of specification. Version: 2026-05-30.*
