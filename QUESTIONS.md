# Floorytime — Questions

Please fill in your answers below each question.

---

**1. Tech stack**
Any preference? e.g., React + SVG/Canvas, plain HTML5 Canvas, Konva.js, Fabric.js? For the Windows desktop version — Electron, or a standalone native app?

> _Answer:_
FLutter, unless you can think of a good reason why javascript would be better
---

**2. Grid & snap**
Should rooms snap to a grid? If so, what increment (e.g., every 100mm, every 0.5ft)?

> _Answer:_
Rooms should snap to each other (if they would touch) but otherwise to a 100mm grid.
---

**3. Units**
Metric (mm/m) or imperial (ft/in)?

> _Answer:_
metric
---

**4. Room merge**
When you delete an internal wall, do the two rooms fully merge into one (single label), or do they each retain their own label within the merged shape?

> _Answer:_
Retain own label.  But the user should be able to delete the label.
---

**5. Soft boundaries**
What should they look like? (dashed line, dotted, coloured, hatched?)

> _Answer:_
Any of these.  User should be able to change this in a menu.
---

**6. Doors**
Should they show a swing arc (standard architectural symbol), or just a gap in the wall? Can a door sit on an internal wall between two rooms?

> _Answer:_
Swing arc.  Yes, a door can sit on an internal wall.
---

**7. Sunlight simulation**
Simple directional arrows showing light entry angle, or a shaded floor overlay showing where sunlight falls?

> _Answer:_
Shaded overlay.
---

**8. North**
Does the user rotate a compass rose, or rotate the entire floor plan to set North?

> _Answer:_
Rotate the floor plan
---

**9. Export**
Should exports include labels and dimensions, or just geometry? Do you want a "clean / no annotations" export option?

> _Answer:_
User should be able to decide.  Yes, we want a "no annotations" export option.
---

**10. Save format**
Preference for local file format? (JSON would be the most flexible for future API use.)

> _Answer:_
JSON
---

**11. Multi-storey**
Single floor only for now, or should the architecture support multiple floors later?

> _Answer:_
Single floor for now but we will want multiple floors later.
---

**12. Undo / redo**
Required?

> _Answer:_
Yes
---

**13. MVP scope**
Which features are must-have for a first working version vs. can come later?

> _Answer:_
The floor areas, doors, windows, wall deletion, labels et are must have.  Export, rotation, sunlight etc later.
> 