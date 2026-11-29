---
name: build
description: Build a SketchUp model from architectural drawings (DWG/DXF floor plans, sections, elevations, PDFs or images of plans) or from a written brief, with Plomada, and produce its outputs (scenes, scene images, plans, elevations, sections, axonometrics, exports). Use for "build", "model this", "make the 3D from this DWG", "new project", "add the first floor", "export the drawings / elevations", "make scenes". Load the plomada skill too.
---

# Build

Drawings in, an exact model out. The order below is the point: every shortcut you take here becomes
a mistake the architect finds later. Load the `plomada` skill before the first Plomada call.

## 1. Set up the project

- New project: create `projects/<name>/{input,plans,output,backups}` and `notes.md` (sections:
  Heights, Layer mapping, Storeys, Decisions, Open questions, Done). Ask the user to put the
  drawings in `input/`, or copy the paths they gave you there.
- Existing project: read its `notes.md` first. It is the state of the work.
- The SketchUp model: ask the user to File > Save it as `projects/<name>/<name>.skp` before the first
  build, so backups work. Don't build into a model that holds other work without asking.

## 2. Read every drawing before touching anything

For each DWG/DXF:
1. `scripts/dxf info <file>`. Note the units (and any "header probably lies" warning), the layers,
   xrefs, proxies, far-from-origin geometry, level marks and dimension values.
2. `scripts/dxf clusters <file>`. More than one drawing on the sheet means: list them (with titles)
   and ask which is which floor. Skip anything marked FRAME.
3. `scripts/dxf render <file> projects/<p>/output/_look_<name>.png` (with `--bbox` per cluster) and
   look at the image. Count the rooms, doors and windows you can see. Those counts check the inference.

For each PDF or image (sections, elevations, plans): read it. Extract every height: levels (±0.00,
+3.20…), floor-to-floor, slab, ceiling, sill, head, parapet, roof. Note which drawing each came from.

**Stop and fix the inputs if:**
- xrefs aren't bound: their geometry isn't in the file. Ask for a bound export.
- the plan is in paper space only, or is 3D solids: ask for a model-space 2D export.
- walls are single lines: Plomada can't pair them. Either the user gives wall thicknesses per
  layer/colour and you write the plan JSON (route D), or they redraw on the `PLOMADA-*` layers.

## 3. One storey at a time: split, map, infer

1. **Split:** `scripts/dxf crop <sheet> projects/<p>/input/<storey>.dxf --bbox ... --origin X Y`.
   X Y must be **the same physical point on every floor** (a structural grid intersection, a fixed
   corner). Say which point you used. Floors cropped with different origins won't stack.
2. **Map:** use `studio/layers.json` if this office has one. Otherwise propose a mapping from
   `info` and confirm it. Project-specific changes go in `notes.md`.
3. **Infer:** `plan_from_dxf(path, layers=<mapping>, units=<if the header lies>, door_height,
   window_sill, window_height from the numbers table)`.
4. **Read the whole report.** Show the user a table of everything flagged: unclassified gaps (with
   position and width), dropped records, unpaired linework, assumptions, issues. For each, propose
   the fix. Compare counts with what you saw in the render (rooms, doors, windows). A mismatch is a
   finding, not a rounding error.
5. **What inference never gives you, add by hand from the drawing:** stairs (a `stairs` record on
   the **lower** storey: `start` = midpoint of the bottom riser, `direction_deg`, `width`, `risers`,
   `riser_height`, `going`, `stair_kind` straight/l/u; `risers × riser_height` must equal
   floor-to-floor, i.e. storey height + slab), slabs and balconies, columns, curtain walls, furniture. Read `~/.claude/skills/plomada/reference/plan-input.md`
   for each record's fields. Don't guess a field that isn't there.
6. `preview_plan(plan)`. Look at it next to your render of the drawing. Fix the plan JSON until they
   match, then save it as `projects/<p>/plans/<storey>.json`.

**Image or PDF plans only (no DXF):** route E in the Plomada skill. Read written dimensions first.
Scale from a known element only when there are none, and say which. Every number is ASSUMED until the
user confirms it. Always preview and get a yes.

**Brief only (no drawing):** route D. Write the plan JSON with realistic sizes, preview, confirm.
Offer `write_plan_dxf(open=true)` so they get an AutoCAD drawing of it too.

## 4. The numbers table, then build

Before the first build, show one table and wait for a yes:

| Item | Value (mm) | Source |
|---|---|---|
| Storey N00 floor level | 0 | section A-A, level ±0.00 |
| Floor-to-floor N00→N01 | 3200 | section A-A |
| Wall height (storey_height) | 3000 | 3200 − 200 slab |
| Slab | 200 | section A-A |
| Door head | 2100 | studio profile |
| Window sill / head | 900 / 2100 | elevation N, typical |
| Roof | flat, 600 overhang | ASSUMED, confirm |

Then:
1. Backup if the model has anything in it: `export_model(path=projects/<p>/backups/<stamp>-before-<storey>.skp, format="skp")`.
2. Build lowest storey first: `build_plan(plan, storey="N00", storey_height=..., slab=..., roof=...)`
   or `build_from_autocad(dxf_path, storey=...)` for a Plomada-layer drawing. Pass `elevation`
   explicitly when the section gives levels.
3. `capture_view(view="fit")`, read `warnings`, report the counts from the result.
4. `get_plan(storey)` → overwrite `plans/<storey>.json` (it's what's really in the model now).
5. Run the `check` skill's measured checks for this storey. Then ask the user what they see.
6. Update `notes.md`. Next storey.

## 5. Edits

- Local changes use the edit tools (`move_opening`, `add_opening`, `set_wall_height`, `add_wall`,
  `set_slab`, `add_roof`, `set_material`) with `storey` always passed. Each is one undo step.
- Big changes: edit `plans/<storey>.json` and rebuild that storey with `replace=true`. Rebuilding a
  lower storey doesn't recut the stair well above: rebuild the storey above afterwards.
- A refusal names the record and the measure. Fix that, don't work around it.

## 6. Output

Only once the user is happy with the model:
- `add_terrain(margin=...)` if the site matters.
- `auto_scenes()` makes a camera in every room, four exteriors and an aerial. `axonometric_scenes()`
  makes cut axonometrics per storey.
- `export_scene_images(dir=projects/<p>/output/scenes, width, height)` at the profile's size.
  `style="hidden_line"` gives clean line passes for AI rendering; `soft_objects="hide"` leaves out
  low-poly trees and cars.
- `export_drawings(dir=projects/<p>/output/drawings)`: plans per storey, four elevations, sections,
  axonometrics, at one scale (`px_per_m`, default 110). Custom sections:
  `sections=[{name, axis, at, look}]`.
- `export_model(path, format="obj")` for Blender. On Mac, FBX export isn't available.
- Tell the user where everything went, with paths.

## Honest limits (say them when they apply)

- Stairs are solid massing, without railings. Walls curve in plan only. No double-curved surfaces.
- Three or more walls meeting at one point, and junctions under 5°, are refused. Non-square
  crossings can leave slivers: square them in the plan.
- Gable roofs need a rectangle. Hip roofs take any simple outline without a courtyard.
- The terrain is flat. Furniture is massing boxes unless a model library is set up.
- Plomada's own names are Spanish (`N00_muros`, `MAT_vidrio`, tags `Muros`, `Carpinterias`).
  If the user wants English, that's a Refine task after the build. Rebuilding a storey brings the
  Spanish names back.
