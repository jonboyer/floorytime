# Sunlight Simulation — Feature Plan

## Goal

Let the user see how natural light moves through their floor plan across the day and year. The core output is a floor-level illumination overlay: coloured patches on the floor showing where direct sunlight falls at a chosen date and time, based on the building's real-world location and orientation.

---

## What we already have

| Data | Source |
|---|---|
| Room footprints (mm, axis-aligned) | `Floor.rooms` |
| External wall positions | `WallGenerator` |
| Window positions, widths, and heights on external walls | `FloorWindow.positionAlongWall`, `.widthMm`, `.heightMm` |
| Wall normals (CCW perpendicular of each wall segment) | `GeometryUtils.wallBasis` |

What we **don't** have yet:

- Geographic location (latitude / longitude)
- Building orientation — which compass direction is "up" on the plan
- Ceiling / floor-to-ceiling height (needed to compute how far light penetrates)
- Any concept of time or date in the model

---

## Physics model

### Solar position

All users are in New Zealand (southern hemisphere). The sun always passes across the **northern** sky; walls facing north receive the most direct light. Latitudes are negative (e.g. Auckland −36.9°, Invercargill −46.4°). The physics formulas work identically — no special-casing is needed.

Time is treated as local solar time. Timezone conversion is not implemented; the ±15 min error for NZ users is acceptable for residential planning purposes.

Given latitude φ, date (day-of-year n), and local solar time t, two angles fully describe the sun:

- **Altitude** α — angle above the horizon (0° = sunrise/sunset, 90° = overhead)
- **Azimuth** θ — compass bearing of the sun (0° = North, 90° = East, 180° = South, 270° = West)

Standard short-form approximations (accurate to ±1° for residential use):

```
declination δ  = 23.45° × sin(360/365 × (n − 81))
hour_angle  H  = 15° × (t − 12)          // t in decimal hours, solar time
altitude    α  = arcsin(sin φ · sin δ + cos φ · cos δ · cos H)
azimuth     θ  = arccos((sin δ − sin α · sin φ) / (cos α · cos φ))
             θ → 360° − θ  if H > 0      // afternoon correction
```

The sun is above the horizon when α > 0. At α ≤ 0 there is no illumination.

### From compass direction to plan coordinates

Our mm-space has x increasing right and y increasing down. If the user sets `northAngleDeg` = degrees clockwise from plan-up to true north:

```
// Sun unit vector in (East, North) compass frame
sunE  =  sin(θ)
sunN  =  cos(θ)

// Rotate by northAngleDeg to align compass with plan
sunPlanX =  sunE  · cos(northAngleDeg) + sunN · sin(northAngleDeg)
sunPlanY = −sunE  · sin(northAngleDeg) + sunN · cos(northAngleDeg)

// Flip Y because plan-y is south-positive (y increases downward)
sunDir = Offset(sunPlanX, −sunPlanY)   // direction FROM building TO sun in plan coords
```

A wall faces the sun when `dot(wallOutwardNormal, sunDir) > 0`.

Light travels into the room in direction `lightDir = −sunDir`.

### Floor illumination trapezoid

For a window on a sun-facing wall:

```
windowLeft  = wallCenter − (widthMm/2) · wallAlong
windowRight = wallCenter + (widthMm/2) · wallAlong

penetrationDepth D = ceilingHeightMm / tan(α)   // how far light reaches on floor
```

The illuminated polygon (in plan mm-space):

```
vertices = [
  windowLeft,
  windowRight,
  windowRight + D · lightDir,
  windowLeft  + D · lightDir,
]
```

This polygon is then **clipped to the room rectangle** so light doesn't bleed through walls.

When α is very low (< 5°) the depth is enormous — clamp to a sensible maximum (e.g. 3× the room diagonal).

---

## New data model

### `SunSimSettings` (stored on `FloorPlan`)

```dart
class SunSimSettings {
  final double latitude;          // degrees, always negative for NZ (e.g. −36.9 for Auckland)
  final double northAngleDeg;     // degrees CW from plan-up = true north
  final double ceilingHeightMm;   // global value, default 2500; same for all rooms
  final bool   compassLocked;     // when true, compass rose cannot be dragged
}
```

`northAngleDeg` is the single most important field — it determines which walls face the sun. `latitude` drives altitude calculations. No `longitude` field: timezone conversion is out of scope.

### `SunSimState` (ephemeral Riverpod state, not persisted)

```dart
class SunSimState {
  final bool isActive;
  final DateTime dateTime;       // date + time (local solar time for now)
}
```

The `dateTime` has a date (controls declination / season) and a time (controls hour angle). These are the only two moving parts the user interacts with during a session. Time is interpreted as local solar time — no timezone offset is applied.

---

## UI design

### Activation

A **Sun** toggle button in the main toolbar (or a dedicated toolbar row). When off, zero performance cost — the simulation layer is simply not painted.

### Settings panel

When sunlight simulation is active, a compact side panel appears (similar to the existing Properties panel) with:

| Control | Detail |
|---|---|
| **City** | Dropdown of major NZ population centres (see list below); selecting a city sets latitude automatically |
| **Date** | Date picker or month/day stepper |
| **Time** | Slider 0–24 h, labelled in hours, with a play/pause button for animation |
| **North angle** | Read-only display of current `northAngleDeg`; set by dragging the compass rose on the canvas |
| **Ceiling height** | Number field, default 2500 mm, applies to all rooms |

**Built-in NZ city list** (city → latitude):

| City | Latitude |
|---|---|
| Whangarei | −35.7° |
| Auckland | −36.9° |
| Hamilton | −37.8° |
| Tauranga | −37.7° |
| Rotorua | −38.1° |
| Gisborne | −38.7° |
| New Plymouth | −39.1° |
| Napier | −39.5° |
| Whanganui | −39.9° |
| Palmerston North | −40.4° |
| Wellington | −41.3° |
| Nelson | −41.3° |
| Christchurch | −43.5° |
| Queenstown | −45.0° |
| Dunedin | −45.9° |
| Invercargill | −46.4° |

### North direction handle

A compass rose rendered in the bottom-left corner of the canvas (outside the floor plan area, always visible when simulation is active). Behaviour:

- **Unlocked:** the rose can be dragged in a circle to rotate north. A rotation handle sits at the tip of the N arrow; dragging it updates `northAngleDeg` live.
- **Locked:** a small padlock icon on the rose. When locked, drag gestures on the rose are ignored — prevents accidentally nudging the orientation while panning the canvas. The lock state is stored in `SunSimSettings.compassLocked` and persists with the file.
- A lock/unlock tap target (the padlock icon itself) toggles the lock regardless of state.
- The rose is only shown while sunlight simulation is active, so it does not clutter the normal editing view.

### Animation

A **Play** button runs through 5 am → 9 pm in real time at ×60 speed (one simulated minute per real second, so a full day takes 13 real seconds). The time slider updates as it plays.

---

## Canvas rendering

A new `SunlightPainter` (or an extra layer in the existing painter stack) renders on top of room fills but below walls and labels — so walls and room names remain legible.

**Openings that admit light**

`FloorWindow` entries and `Door` entries where `type == DoorType.sliding` are both treated as light-admitting openings. Hinged doors are opaque. In code, the renderer iterates `wall.windows` and `wall.doors.where((d) => d.type == DoorType.sliding)` identically — both contribute a trapezoid using `widthMm` as the opening width.

**Per opening, per frame:**

1. Compute `α` (altitude) and `θ` (azimuth) for the current `dateTime` and `latitude`.
2. If α ≤ 0: skip (night).
3. For each light-admitting opening on each external wall:
   a. Check `dot(wallNormal, sunDir) > 0` — wall faces sun.
   b. Compute illuminated trapezoid (openingLeft/Right + penetrationDepth).
   c. Clip trapezoid to the owning room's bounding rect.
   d. Fill the clipped polygon with a translucent warm-yellow (`Color(0x33FFD54F)` or similar).
4. Optionally: rooms with no light-admitting openings or none sun-facing get a slightly darker fill to indicate shadow.

Light does **not** bleed through hinged doorways into adjacent rooms.

The sun direction arrow can be drawn on the canvas as a thin line from the centre of the plan toward the sun azimuth, with an icon at the tip.

### Performance

The illumination geometry only needs to be recomputed when `dateTime`, `northAngleDeg`, `latitude`, or `ceilingHeightMm` changes. During animation the time changes every frame — computation per frame involves:

- One trig call (solar position): fast.
- One pass over all windows (typically < 20): fast.
- Clip each trapezoid to a rectangle: trivial.

No async work needed; everything runs synchronously in the painter.

---

## Persistence

`SunSimSettings` is stored on `FloorPlan` (serialised to JSON) so the location and orientation persist with the file. The active date/time is **not** persisted — it defaults to the current local date at noon on load.

A new `UpdateSunSimSettingsCommand` handles changes (latitude, northAngleDeg, ceilingHeightMm, compassLocked) so they are undoable.

---

## Implementation phases

### Phase 1 — North direction + solar position display

- Add `northAngleDeg` to `FloorPlan` (default 0).
- Add compass rose overlay on canvas, draggable to set north.
- Add sunlight simulation toggle to toolbar.
- Implement `SolarCalculator` utility (altitude + azimuth from lat, date, time).
- Render a sun-direction arrow on the canvas. No floor illumination yet.

**Deliverable:** user can orient the plan and see which direction the sun is currently.

### Phase 2 — Floor illumination

- Add full `SunSimSettings` (latitude, ceilingHeightMm, compassLocked).
- Implement `SunlightPainter` drawing illuminated trapezoids per light-admitting opening (`FloorWindow` + `DoorType.sliding`).
- Add simulation settings panel.
- Clip illumination to room bounds.
- Add per-room shadow darkening for rooms with no direct light.

**Deliverable:** the main visual feature — coloured light patches on the floor moving with the time slider.

### Phase 3 — Animation + sun hours summary

- Play/pause animation over the day.
- **Sun hours overlay:** compute for each room how many hours of direct sunlight it receives on the chosen date. Display as a number badge on the room fill or as a heatmap colour.
- Seasonal shortcuts: buttons for solstices + equinoxes.
- Export: optionally bake the sun overlay into the PNG/PDF export.

---

## Resolved decisions

1. **Timezone handling.** ~~Resolved~~: use local solar time throughout. Timezone conversion is not implemented. The ±15 min error is acceptable for residential planning.

2. **North angle UX.** ~~Resolved~~: draggable compass rose on canvas, visible only while simulation is active. Includes a lockable padlock icon to prevent accidental rotation while panning.

3. **Shadow from walls (inter-room).** ~~Resolved~~: light is clipped to the room that owns the opening. Light does not bleed through doorways. Ranch sliders (`DoorType.sliding`) admit light into their own room only.

4. **Multi-storey.** ~~Resolved~~: out of scope. Simulate the active floor only.

5. **Ceiling height per room.** ~~Resolved~~: one global ceiling height for the whole plan. No per-room variation.

6. **Southern hemisphere.** ~~Resolved~~: New Zealand only. App assumes southern hemisphere throughout; the sun always passes through the northern sky. No northern-hemisphere support needed.

7. **Location picker.** ~~Resolved~~: built-in dropdown of 16 major NZ population centres (see city list in Settings panel section above). No network call, no free-text entry.
