# Floorytime — Floor Plan Generator Requirements

## Platform
- Flutter (single codebase for web browser + Windows desktop)

## Units & Grid
- Metric (mm/m)
- Rooms snap to a 100mm grid
- Rooms also snap to each other when edges are roughly aligned (edge-to-edge snapping only, not corner-to-corner)

## Core Canvas & Rooms
- User drags rectangles onto a canvas to define floor spaces
- Each rectangle can be labeled; default label is "Room"
- Labels can be renamed or deleted by the user
- Multiple labels can coexist within a merged shape (each sub-room retains its own label)

## Walls

### External Walls
- Any edge of a rectangle not touching another rectangle
- Thickness defined in config file

### Internal Walls
- Auto-generated where two rectangles share a (roughly aligned) edge
- Thickness defined in config file
- User can click an internal wall to delete it, joining the two rooms
- If a wall containing a door is deleted, the door is deleted with it

### Soft Boundaries
- Added inside a merged shape to indicate a logical separation without a physical wall
- Use case: kitchen vs. dining in open-plan space, different floor coverings, etc.
- Style is a global setting (not per-boundary), user-configurable via menu
- Style options: dashed line, dotted, coloured, hatched

## Doors
- Dragged onto any wall (internal or external)
- Display swing arc (standard architectural symbol)
- Size defined in config file
- Doors on internal walls are valid (doorway between two rooms)
- If the wall a door is on is deleted, the door is deleted

## Windows (Ranch Sliders)
- Dragged onto external walls only
- User-defined size (any size)
- Standard Ranch Slider architectural symbol

## Sunlight & Orientation
- User rotates the floor plan to set North
- Shaded floor overlay showing where sunlight falls through windows at different times of day
- _(Phase 2 feature)_

## Dimensions & Measurements
- Each room displays its own dimensions
- Overall floor area displayed
- Dimension visibility is toggleable (show/hide)

## Undo / Redo
- Full undo/redo history

## Configuration File
Settings defined in a config file:
- Internal wall thickness
- External wall thickness
- Default door size

## Themes
- Light theme
- Dark theme

## Export _(Phase 2)_
- Export as PDF, PNG, or SVG
- User chooses whether to include labels and dimensions
- "Clean / no annotations" export option available

## Save / Load
- Save floor plan locally as JSON
- Abstracted save interface for future integrations (API calls, third-party services)
- Load a previously saved floor plan
- JSON structure uses a `floors` array from day one (to support multi-storey later without breaking changes)

## Multi-storey
- Single floor for now
- Architecture designed to support multiple floors in a future phase

## MVP Scope (Phase 1)
Must-have for first working version:
- Draw rooms (rectangles), default label "Room", rename/delete labels
- Auto internal/external walls with configurable thickness
- Delete internal walls (joins rooms, retains individual labels)
- Snap to 100mm grid + snap-to-room edge alignment
- Doors (swing arc) on any wall, deleted with their wall
- Windows (Ranch Sliders, user-sized) on external walls only
- Soft boundaries with global style setting
- Dimensions per room + total floor area (toggleable)
- Undo/redo
- Save/load JSON
- Light/dark theme

## Phase 2 Scope
- Export (PDF, PNG, SVG) with annotation options
- North orientation + sunlight shaded overlay simulation
- Multi-storey support
