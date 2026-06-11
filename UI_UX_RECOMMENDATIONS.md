# UI/UX Recommendations — Floorytime

*Reviewed against the current codebase (April 2026). Items marked ✅ are fully implemented.*

---

## Completed

| § | Item |
|---|---|
| 1.1 | ✅ Tool labels — icon + text label + shortcut key shown in toolbar |
| 1.3 | ✅ Empty-canvas prompt — centred hint shown until the first room is drawn |
| 2.1 | ✅ Door hinge/swing schematic icons replace opaque "Top/Bottom/Left/Right" text |
| 1.2 | ✅ Shortcut badge on tool buttons — small key badge in bottom-right of each `ToolButton`; `?` AppBar icon opens keyboard shortcuts dialog |
| 1.4 | ✅ Plan summary in empty properties panel — shows room count, total area, door/window/zone counts when nothing is selected |
| 2.3 | ✅ Numeric steppers on dimension fields — `−` / `+` buttons flanking Width and Height fields in `_RoomProperties` |
| 2.4 | ✅ Room X / Y position fields — X pos and Y pos stepper fields added to `_RoomProperties` |
| 2.5 | ✅ Properties panel collapses entirely when nothing is selected |
| 2.6 | ✅ Delete button de-emphasised — small trash icon in section header, error colour on hover only |
| 3.1 | ✅ Fit-to-screen / zoom-to-selection button + `Home` key |
| 3.2 | ✅ Tappable zoom % in status bar — click opens a dialog to type an exact zoom percentage |
| 3.3 | ✅ Status bar cursor coordinates in metres — formatted as `x: 1.23 m` instead of raw mm |
| 3.5 | ✅ Selection colour warm teal on light theme — `selectionColor` changed to `#00796B`; `snapLineColor` to `#0288D1` |
| 4.1 | ✅ Shift-to-constrain square — hold Shift while drawing to force equal sides |
| 4.2 | ✅ Ghost suppressed below drag threshold — no ghost on misclicks |
| 5.2 | ✅ Wall highlight in Door/Window tool — hovered placement wall glows |
| 6.1 | ✅ "Soft Boundary" renamed to "Zone" throughout UI; icon changed to `Icons.polyline` |
| 6.3 | ✅ Zone vertex editing — drag individual zone vertices via `_MovingZoneVertex` in `SelectHandler` |
| 7.1 | ✅ Theme toggle uses `Icons.dark_mode` / `Icons.light_mode` |
| 7.2 | ✅ Plan name editable — tap AppBar title to rename (pencil icon affordance) |
| 7.3 | ✅ Undo/redo tooltips show the last command description (e.g. "Undo: Move Room") |
| 8.1 | ✅ Per-room pastel colour tints — deterministic from room ID, adapts to dark theme |
| 8.2 | ✅ Minimum rendered wall thickness (1.5 px) prevents walls disappearing at low zoom |
| 8.3 | ✅ Selection confirmation pulse — ripple ring expands and fades on selection change |
| 8.4 | ✅ Corner resize handles shown at 40% opacity on room hover (before selection) |
| 8.5 | ✅ Dimension labels suppressed when an adjacent room wall would overlap them |
| 5.3 | ✅ Opening distance-from-start label — `_DoorProperties` and `_WindowProperties` show `positionAlongWall × wallLength` in mm |
| 6.2 | ✅ In-canvas hint during zone drawing — floating pill shown while `boundaryInProgress` is non-empty |
| 9 | ✅ Copy / duplicate room — `Ctrl+D`, also in properties panel |
| 9 | ✅ Multi-select + group move — `Shift+click`, marquee drag, snapped group move |
| 9 | ✅ Snap to element edges — `SnapEngine` aligns room edges to neighbours |
| 9 | ✅ Confirm before deleting room with openings — `Delete` key and context-menu delete show a confirmation dialog when a room has attached doors/windows |
| B.1 | ✅ Trackpad / scroll-wheel zoom — `_onPointerSignal` handles `PointerScrollEvent` for both mouse wheel and trackpad; already implemented. |
| B.2 | ✅ Right-click context menu on canvas — right-clicking a room in select mode shows Rename / Duplicate / Delete menu |
| B.3 | ✅ Undo stack depth in tooltip — undo/redo tooltips now show step count (e.g. "3 steps") |
| B.4 | ✅ Collapsible properties panel sections — `_Section` is now a `StatefulWidget` with expand/collapse chevron |
| B.5 | ✅ Double-click to rename room in-canvas — double-tap detection in `_onPointerDown` opens rename dialog |
| A.1 | ✅ Dirty-state indicator — `•` prefix on plan name in AppBar when unsaved changes exist |
| A.2 | ✅ Save feedback — "Saved" `SnackBar` after silent `Ctrl+S` save |
| A.3 | ✅ Empty canvas: open-file affordance — "Open an existing plan" tap target alongside draw hint |
| A.4 | ✅ Delete key on selected zone — `Delete` removes a selected `SoftBoundary` via `DeleteSoftBoundaryCommand` |

---

## Remaining Work — Prioritised

Items ordered by **user impact ÷ effort**. Effort: S (< 1 hr), M (half-day), L (day+).

---

### Priority 1 — Moderate effort, high value

#### ~~3.4 Snap indicator~~ ✅
Add a `_snapActive` bool (short-lived `StateProvider<bool>`). Set it true for ~400 ms whenever `SnapEngine` produces a result that differs from the raw grid snap. Show a magnet icon (`Icons.magnet`) in the status bar that lights up when snapping is active.

#### ~~5.1 Door ghost shows sensible default swing~~ ✅
The placement ghost always shows left-swing. Infer a better default: compare the wall's perpendicular direction against the interior of its owning room. If left-swing opens into a corner, flip to right-swing. Alternatively, remember the last-used swing per session.

---

### Priority 2 — Meaningful but more involved

#### 2.2 Units toggle (mm / m / ft) `[L]`
Add a `UnitSystem` enum persisted as a session preference. Thread it into all display and input fields. Internal model stays in mm; only parsing and formatting change at the boundary. Do after §2.4 and §2.3 to know all touch-points.

---

### Priority 3 — Larger scope / deferred

#### 4.3 Keyboard-entry mode for exact room dimensions `[L]`
After pressing `R`, allow typing `3000 × 4000` before clicking to place. Needs a floating input overlay on the canvas and a parsing step.

#### 5.4 Window sill height `[L]`
Add `sillHeightMm` / `headHeightMm` to `FloorWindow`. Show in `_WindowProperties`. Requires model + JSON migration.

#### 7.4 Multi-floor tab bar `[L]`
The `FloorPlan` model supports multiple floors but the UI exposes only one. Add a tab bar showing floor names with a `+` button. Requires `activeFloorIndex` notifier management.

#### 9 Export to PNG / PDF `[L]`
Use Flutter's `PictureRecorder` to rasterise the canvas at high DPI, then encode to PNG or PDF. Most-requested feature in design tools.

#### B.6 Adaptive grid density `[L]`
The grid currently shows one fixed grid size. At low zoom the grid becomes too coarse; at high zoom, too fine. A two-level grid (major/minor lines, like graph paper) that scales with zoom would feel significantly more professional. Update `GridPainter` to draw minor lines at `gridSizeMm` and major lines at `gridSizeMm × 5`.

#### ~~B.7 Ruler overlay~~ ✅
Horizontal and vertical rulers along the canvas edges showing mm scale at current zoom, similar to Figma/Illustrator. Very useful for spatial reasoning without needing to hover to read coordinates.

#### ~~B.8 Measurement tool~~ ✅
A dedicated tool mode (keyboard: `M`) that lets users click two points and displays the distance. Essential for verifying layouts against building regulations and room-to-room clearance requirements.

#### B.9 Canvas background options `[S]`
Architects often prefer cream or light-grey over pure white. Add a background colour option to the config dialog (three presets: white, cream `#FAFAF7`, grey `#F0F0F0`). One field in `AppConfig`, one repaint in `GridPainter`.

---

## Summary: Next 5 Actions

| # | Item | § | Effort |
|---|---|---|---|
| 1 | Snap indicator (magnet icon in status bar) | 3.4 | M |
| 2 | ~~Door ghost sensible default swing~~ ✅ | 5.1 | M |
| 3 | Units toggle (mm / m / ft) | 2.2 | L |
| 4 | Keyboard-entry mode for exact room dimensions | 4.3 | L |
| 5 | Multi-floor tab bar | 7.4 | L |

---

## New Recommendations — April 2026 Design Review

*Added after a full read of the current UI code. Effort: S (< 1 hr), M (half-day), L (day+).*

---

### C — Workflow & Interaction

#### ~~C.1 Room list panel (Layers panel)~~ ✅
On a plan with 10+ rooms there is no way to find a room by name — you must click around the canvas until you land on it. A collapsible panel along the left side (or as a drawer from the toolbar) listing all rooms by label with a click-to-select would solve this. Think Figma's Layers panel: room name, small colour swatch, and a visibility toggle. The data is already available in `DerivedFloorState`; the UI is new. This becomes essential once multi-storey is added.

#### C.2 `Ctrl+A` — Select all rooms `[S]`
There is no way to select all rooms at once from the keyboard. `Ctrl+A` is universally understood. The handler would push a `MultiRoomSelection` with all room IDs onto `canvasStateProvider`. Four lines of code in `_onKeyEvent`; enormous discoverability win.

#### C.3 Snap grid toggle — `G` key + toolbar indicator `[S]`
Power users frequently want to temporarily free-draw without snapping (e.g., when aligning to an imported image or doing fine adjustments). Today the only option is opening Settings and lowering the snap tolerance. Add a `snapEnabled` bool to `AppConfig` (or as a session-only `StateProvider`). Toggle with `G`. Show a small "snap on/off" indicator in the status bar next to the magnet icon. The `SnapEngine` already gates on `config.snapToleranceMm`; if snap is off simply skip the snap pass.

#### C.4 `Ctrl+D` for duplicate (industry standard) `[S]`
The duplicate shortcut is currently `Ctrl+M`, which conflicts with muscle memory from every other design tool (Figma, Illustrator, Affinity, SketchUp all use `Ctrl+D`). `M` is also used in some tools for "Move". Changing to `Ctrl+D` is a one-line edit in `_onKeyEvent` and a tooltip update. The shortcut table should be updated accordingly. This removes a relearning burden for every experienced user who tries Floorytime.

> **⚠ Web platform constraint:** `Ctrl+D` is reserved by Chrome (and most Chromium-based browsers) for "Bookmark this tab". On the web build this shortcut will be intercepted by the browser before Flutter sees it. `Ctrl+M` must be kept for the web target, or an alternative such as `Ctrl+Shift+D` used instead. Any change here needs to be gated on `kIsWeb`.

#### C.5 `Ctrl+0` — Zoom to 100 % `[S]`
`Home` already fits all rooms; `Ctrl+0` should snap immediately to 100 % zoom (1 px/mm). This is the convention in Figma, Photoshop, and Inkscape. Implement in `_onKeyEvent` as `canvasStateProvider.notifier.setPanAndZoom(1.0, ...)`. Add to the shortcuts table.

#### ~~C.6 Arrow key panning in Select mode~~ ✅
When no text field is focused, pressing arrow keys should nudge the canvas pan by a fixed amount (e.g. 50 px per press, 200 px with Shift). This gives keyboard-centric users a precise way to scroll without touching the mouse. Implement in `_onKeyEvent` before the tool-handler dispatch; guard on `currentTool == ToolMode.select` and no active selection to avoid conflicting with a potential future "nudge selected room" feature.

#### C.7 "Save As" / Save a copy `[S]`
The file toolbar has New / Open / Save but no "Save As". Once a plan has been saved once, `Ctrl+S` silently overwrites the same file — fine for power users, but when exploring variations users often want to branch a copy. Add a "Save As" option to the File toolbar (or behind a dropdown on the Save button). This requires a single extra call to `StorageService.saveAs()` using the same file-picker flow as the initial save.

#### C.8 `Ctrl+Shift+A` — Deselect all `[S]`
Once `Ctrl+A` is added, `Escape` remains the only way to deselect. `Ctrl+Shift+A` is the standard "Deselect All" counterpart in Figma and Illustrator. Trivial to add alongside C.2.

---

### D — Canvas & Visual Feedback

#### ~~D.1 Scale bar overlay on canvas~~ ✅
The status bar shows cursor coordinates in metres, which helps, but there is no at-a-glance sense of real-world scale on the canvas itself. A dynamic scale bar in the bottom-left corner of the canvas (similar to a map scale) that shows "1 m" or "5 m" depending on zoom level would dramatically improve spatial reasoning. The bar width in pixels is `targetLengthMm × zoom`; snap to a round number. Update on every zoom change.

#### D.2 Marquee selection box visual `[S]`
Multi-room drag selection already works, but confirm that the rubber-band rectangle (semi-transparent fill + dashed stroke) is rendered during the drag — if not, add it via `ToolHandler.overlayPolygon` or a dedicated overlay painter. Without the visual the feature is invisible to new users who don't know to try it.

#### D.3 Properties panel — animated cross-fade between states `[S]`
When selection changes from a room to a door, the panel instantly replaces its content. An `AnimatedSwitcher` with a 120 ms fade between panel children would feel significantly more polished and signal that the panel is context-dependent rather than broken. The `_PanelShell` `child` already changes on each rebuild — wrapping it in `AnimatedSwitcher` is a one-line addition.

#### D.4 Unit suffix on all numeric property fields `[S]`
`_RoomProperties` X/Y/Width/Height fields show raw integer values (e.g. `3000`) with no unit. Without a label suffix the user cannot know if these are in mm, cm, or m. Add `suffixText: 'mm'` to each `InputDecoration`. If the future units toggle (§2.2) is implemented, this suffix becomes dynamic.

#### D.5 Zoom slider in status bar `[S]`
The status bar zoom control is `−` | `50%` | `+`. This is functional but requires many clicks to change by large amounts. Replace the centre `%` label with a compact slider widget (width ~80 px, logarithmic scale from `minZoom` to `maxZoom`). Keep the click-to-type behaviour on the percentage text as a secondary affordance. A slider communicates the range and current position at a glance.

#### D.6 Config dialog — live preview on canvas `[M]`
When the user opens Settings and changes wall thickness or grid size, they must click Save and then look at the canvas to see the effect. A "Preview" button (or better, live-update mode) that applies changes temporarily to the active plan without pushing to history would dramatically reduce the trial-and-error cycle. On Cancel, revert to the original config. This requires threading a provisional config override through the painter — low model impact, moderate UI wiring.

#### D.7 Selected-room keyboard nudge `[S]`
When a room is selected, pressing arrow keys should move it by 1 grid unit (or 10 mm with no modifier, 1 mm with Shift). This is standard in every vector editor. The nudge would create a `MoveRoomCommand` on key-up (not on every key-repeat, to avoid flooding the undo stack). Guard in `SelectHandler.onKeyEvent` when `_interaction` is null (nothing being dragged).

---

### E — Discoverability & Onboarding

#### E.1 Recent files list `[M]`
After the initial "new plan" welcome, the next time the user opens the app the canvas is blank. There is no "recent files" affordance. Store the last 5 file paths in `SharedPreferences` (web: `localStorage`). Show them in the empty-canvas area alongside the existing "Draw your first room" and "Open an existing plan" prompts. On Windows, also register the file association for `.ftyjson` so double-clicking a file opens it.

#### E.2 Tooltip delay consistency `[S]`
The file toolbar uses `waitDuration: 600 ms` while AppBar `IconButton` tooltips use the Material default (~500 ms). Establish a single constant (e.g. `AppConstants.tooltipDelay = 600 ms`) and apply it everywhere. Inconsistent delays are jarring and make the app feel less cohesive.

#### E.3 "Plan already saved" tooltip on dimmed Save button `[S]`
The Save button dims to 38 % opacity when no changes are pending, which communicates "not needed right now" — but some users interpret dim buttons as broken or unavailable. Override the tooltip when clean: `'Plan saved — no changes to save'`. This removes ambiguity without requiring a design change.

#### ~~E.4 Contextual properties panel header~~ ✅
The properties panel has no title. When a room is selected the panel shows fields immediately, but a first-time user doesn't know why the right panel changed. Add a small section header at the top of each panel variant: "Room", "Door", "Window", "Zone", "Wall", "Plan" (for the summary). Eight characters of text that dramatically improve the "what am I looking at?" moment.

#### E.5 Status bar active-tool label `[S]`
The left toolbar highlights the active tool, but once the user starts working their eyes are on the canvas. A small label in the status bar (e.g. "Tool: Draw Room") would be a constant reminder of the current mode — particularly useful for new users who accidentally switch tools with a hotkey. Place it between the cursor coordinates and the snap indicator, styled as `labelSmall`.

---

### F — Polish & Consistency

#### F.1 Dirty indicator prominence `[S]`
The current unsaved-change indicator is a `•` dot before the plan name, styled in `primaryColor`. It is subtle. Consider also adding a window-title asterisk convention on Windows (`PlanName *`) and changing the AppBar title text weight to `FontWeight.w600` (vs normal) when dirty. The `•` can remain; the additional cues make the state harder to miss before closing.

#### F.2 Undo/redo near the canvas `[S]`
Undo (`Ctrl+Z`) and Redo (`Ctrl+Y`) work anywhere, but the buttons live in the AppBar — far from where the user's eyes are during canvas work. Consider duplicating small undo/redo buttons in the file toolbar (between Export and the end), or adding them to the status bar. This is a common pattern in drawing tools where toolbar real estate is precious (e.g. macOS Preview).

#### F.3 Snap-line colour legibility on dark theme `[S]`
On the dark canvas (`canvasBackground: #1A1A1A`), the snap line colour is `#00BCD4` (cyan). This is legible. However, the selection colour is the same `#00BCD4`. When a selected room is being dragged and snapping is active, the snap lines and selection outline are indistinguishable. Change the dark-theme snap line to a brighter, more saturated value like `#FFD740` (amber) or `#69F0AE` (green) to create clear contrast with the teal selection.

#### F.4 Progress / loading state for Open `[S]`
Export shows a progress dialog (recently added for U1). Opening a file via `Ctrl+O` does not. For large `.ftyjson` files the file picker and JSON parse may block for a noticeable moment. Apply the same `unawaited(showDialog(...))` pattern used in export: show a "Opening…" dialog during the async load, dismiss in `finally`. Consistent with the export experience.

#### F.5 Keyboard shortcut discoverability in tooltips `[S]`
File toolbar buttons show shortcuts in their tooltips (e.g. `'Save  (Ctrl+S)'`). AppBar `IconButton` tooltips do not (e.g. `'Settings'` has no `(Ctrl+,)` hint). Audit all `IconButton` tooltips and add shortcut hints where one exists. The format is already established: append `  (Shortcut)` with two-space separator. Helps users learn without opening the shortcuts dialog.

---

### Summary: Recommended Next 10 Actions

Ordered by impact-to-effort ratio. All S-effort items can be batched in a single session.

| # | § | Item | Effort |
|---|---|---|---|
| 1 | C.4 | Change duplicate shortcut from `Ctrl+M` to `Ctrl+D` (Windows app only — `Ctrl+D` is reserved by Chrome on web) | S |
| 2 | C.2 | Add `Ctrl+A` select all + `Ctrl+Shift+A` deselect | S |
| 3 | D.4 | Add `mm` suffix to all numeric property fields | S |
| 4 | E.4 | Contextual panel header (Room / Door / Zone / …) | S |
| 5 | E.5 | Active-tool label in status bar | S |
| 6 | C.5 | `Ctrl+0` zoom to 100 % | S |
| 7 | D.7 | Arrow-key nudge for selected room | S |
| 8 | F.3 | Snap-line colour on dark theme (amber/green vs teal) | S |
| 9 | D.1 | Dynamic scale bar on canvas | S |
| 10 | C.3 | Snap toggle (`G` key + status-bar indicator) | S |
