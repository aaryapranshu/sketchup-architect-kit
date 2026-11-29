---
name: check
description: Check a SketchUp model against its drawings and the studio's standards - measured checks (manifold walls, internal faces, opening counts, heights against the section, stair maths, inside-out faces, loose and untagged geometry), then the architect's own review. Use after every build or big change, and for "check the model", "what's wrong", "does it match the drawings", "QA".
---

# Check

Self-review alone misses what an architect sees in two seconds. So this check has two halves:
measured checks that catch the mechanical errors, then the architect's eyes for everything else.
Never report "looks good" from the first half alone.

## 1. Measured checks

Run the read-only calls in parallel. Report a table: check, expected, found, ✓ or ✗.

**Plomada-built storeys:**
- `model_info(detail=true)`: every walls group `manifold: true` and `internal_faces: 0`.
- Doors, windows and rooms per storey (`get_plan(storey)`) against what the drawing shows (your
  count from `scripts/dxf render`) and against `projects/<p>/plans/<storey>.json`. Any drift means
  someone edited the model or the plan is stale. Say which.
- **Heights**, against the numbers table in `notes.md`:
  - storey elevations and floor-to-floor;
  - clear ceiling height (storey height) against the studio profile's minimum;
  - every opening: sill + height ≤ storey height, and door and window heads where the elevation puts
    them.
  This is the check that catches "the ceiling is too low".
- Stairs: `risers × riser_height` = floor-to-floor, `2R + G` between 600 and 650, and the well open
  in the slab above.
- Roof: present on the top storey only; overhang as specified.

**Any geometry** (needs Refine mode): run `.claude/skills/refine/inspect.rb` and report
inside-out suspects, faces painted only on the back, loose faces and edges at the root, untagged
containers, generic names, unpainted faces, and heavy definitions.

**Visual sweep:**
- `capture_view(view="fit", style="shaded")` and `capture_view(view="fit", style="hidden_line")`.
- `axonometric_scenes()` to see each floor cut open, but only with the user's OK, because it adds
  scenes.

Look for:
- windows or doors poking through a wall face;
- gaps at wall junctions;
- slabs that don't reach the walls;
- a roof floating or cutting into walls;
- a stair that misses its landing or the slab;
- anything floating or buried.

## 2. The architect's eyes

Show the table and the captures, then ask directly: "What do you see that's wrong?" Prompt with the
usual misses (ceiling heights, openings through walls, inside-out faces, wrong tags, a junction
that looks off) and with anything specific to this building.

Their list is the truth. Add it to the plan as numbered fixes, in priority order. Fix one at a time,
re-checking after each.

## 3. Learn

When a fix reveals a rule (this office's window heads are 2400; their wall layer is `MUROS-EXT`;
their sections show finished floor, not structural), append one dated line to `studio/lessons.md`
straight away, so the next model doesn't repeat it.
