---
name: refine
description: Improve an existing SketchUp model with Ruby through Plomada's execute_ruby - turn repeated loose geometry into components, organise tags and hierarchy, rename in English, apply materials with correct texture direction, fix inside-out faces, smooth terrain, cut details like joints, chamfers and channels. Use for "fix this model", "make the windows components", "organise the tags", "apply materials", "clean up", "the terrain looks faceted", or any change to geometry Plomada didn't build.
---

# Refine

This is the workflow an architect used to clean up a messy kindergarten model in one evening instead
of two or three days: components, organisation, materials, site, details, one precise task at a time.
What made it work was that **the architect named the problems and approved every step**. Claude's
own diagnosis caught some issues and missed obvious ones (a ceiling too low, a window through a wall).

## Before anything

1. `status`, then `execute_ruby(code="1 + 1")`. If it's refused, Refine mode is off: the user ticks
   **Extensions > Plomada > Settings > Allow execute_ruby**. Don't try to switch it on yourself.
2. The model must be saved once (File > Save). Ask if `inspect` says `saved: false`. Without that,
   there are no backups.
3. Run the survey: pass the whole of `.claude/skills/refine/inspect.rb` as `execute_ruby`'s code.
   It is read-only. Keep its numbers: they're the "before" for every step.

## 1. Diagnose together, then plan, then stop

1. Summarise the survey in plain words: repeated groups that should be components, loose geometry at
   the root, generic names, untagged objects, unpainted faces, inside-out suspects, heavy imported
   geometry. Look at a `capture_view` too.
2. **Ask the architect what they've noticed.** Their list matters more than yours. Prompt for the
   things AI review misses: ceiling heights, windows through walls, faces inside out, stray
   geometry, parts on the wrong tag.
3. Merge both lists into **one numbered plan, ordered easy wins first**: components → organisation
   → materials → site → details. Each item says what changes, how you'll verify it, and whether it
   touches geometry.
4. **Make no changes until they approve the plan.** Then do one item per step: backup, change,
   verify, show, wait for the go-ahead.

## 2. Every step

1. Backup: `export_model(path=projects/<p>/backups/<YYYYMMDD-HHMM>-<step>.skp, format="skp")`.
2. Explore read-only first (a small `execute_ruby` that only counts and lists). Then mutate.
3. Mutate in one `execute_ruby` call per sub-task. Each call is one Ctrl+Z, and anything that raises
   is rolled back completely.
4. Verify with numbers: run `inspect.rb` again and compare (components, faces, tags, unpainted,
   inside-out). Organisation and material steps must leave `faces_total` unchanged. Then
   `capture_view` framed on what changed, and show it.
5. Report in three lines: what changed (counts), what you checked, what's next. Wait.

## Ruby rules (Plomada enforces some of these, the rest keep the model safe)

- **Banned words, anywhere in the code, comments and strings included:** `system`, `exec`, `spawn`,
  `fork`, `exit`, `abort`, backticks, `%x`, `Thread.new`, `Sketchup.quit`. Plomada refuses the call
  if any appears. Write "structure", not "structural system".
- **10-second limit.** Loops are interrupted at 10 s and the call rolls back. Work in batches (for
  example 200 instances per call) and say how many batches remain. Use `entities.build { |b| ... }`
  for bulk geometry.
- **Lengths:** SketchUp works in inches internally. Write every length as `120.mm`, and read back
  with `.to_mm`.
- **Return a small Hash** as the last expression (it comes back as `result`). `puts` for progress.
  Output is capped at 64 KB, so return counts and a few examples, never whole entity lists.
- **No dialogs, ever:** no `UI.messagebox`, `UI.inputbox`, `model.save`, `Sketchup.open_file`,
  `Sketchup.file_new`. A modal dialog freezes the server.
- **Leave Plomada's objects to Plomada.** Anything with the `plomada` attribute dictionary was built
  from a plan. Change its geometry with Plomada's tools (`set_wall_height`, `move_opening`,
  `set_material`…), never with Ruby, or the next rebuild silently undoes your work. Renaming or
  re-tagging them is cosmetic and is lost on rebuild: say so, and do it last.
- Validate everything first, then mutate. If something's unexpected, `raise` with a clear message:
  the whole call rolls back.

## Recipes (how to think about each category)

**Components (the biggest win).** Loose pieces that repeat (a window as separate frame and glass
groups, columns with base plates, roof brackets) become one component per type.
- Candidates: the survey's `repeated_groups` (same face count, edge count and size). For loose
  geometry at the root, group it first by connectivity (`face.all_connected`).
- Show the types you found with counts and a capture, and get a yes ("I found 2 window types: 64 of
  type A, 38 of type B").
- Per type: make one definition from the first copy (`group.to_component`). Place the others with
  `entities.add_instance(definition, copy.transformation)` **only when the copy's internal geometry
  matches** (same local bounds). Then copy over tag and material, and erase the old copy. Copies
  that don't line up get reported, not forced.
- Verify: instance count per definition = copies found, `faces_total` unchanged within the
  definition's face count, and a capture.

**Organisation.** No geometry changes in this step.
- English tag names, tag folders (`model.layers.add_folder`, SketchUp 2021+), and a nested hierarchy
  the user approves, e.g. Site > Building > Level 00 / Level 01 > Structure, Walls, Windows, Roof.
- Meaningful names instead of `Group#18`. Structure tagged as structure, not as windows.
- Verify: `faces_total` identical, no untagged containers left, and the tag list shown to the user.

**Materials.**
- Load SketchUp's bundled materials: find `.skm` files under
  `Sketchup.find_support_file("Materials")`, then `model.materials.load(path)`.
- Paint per component definition (one change updates every instance).
- **Grain direction:** wood runs along each piece's longest side. For each face, align the texture
  with `face.position_material` along the piece's long axis.
- Curved surfaces: position the texture per face so it continues around the curve without
  stretching.
- Glass: transparent material with alpha around 0.3.
- After painting, run the inside-out check. Grey patches where a material should show are reversed
  faces: `face.reverse!` and repaint.

**Inside-out faces.** The survey's `inside_out_suspects` is a heuristic. Confirm visually with a
monochrome capture: View > Face Style > Monochrome shows back faces in blue-grey. Reverse only the
faces you've confirmed, then verify again.

**Site.**
- Faceted terrain: the cheap fix is softening and smoothing the edges between faces under about
  20°. A rebuild as one clean surface is a bigger job, so offer it as an option.
- Berms, ramps with landings, garden beds: get dimensions and a reference image first.
- Never add planting or features in areas the user didn't name.

**Details** (chamfers, floor grilles, joints, channels).
- Restate as numbers and get a yes: width, depth, **direction** ("cut 10 mm down into the slab", not
  "add joints"), spacing, and what it aligns to ("joints on the column grid").
- Build it in its own group, then check with a section or a close capture that it went the right way.

**Shapes you can't pin down in one sentence** (a pendant lamp, a panel pattern): ask for a sketch
or a reference image before modelling. Offer two or three options, and let the architect choose.
