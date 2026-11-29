# Prompt cookbook

Prompts that work, by phase. Adapt the numbers to your project. The pattern behind all of them:
**one precise task per message, numbers instead of adjectives, a picture for anything odd.**

## Starting a project

> New project "Villa Shah". The drawings are in projects/villa-shah/input: ground.dwg, first.dwg,
> section-AA.pdf, elevations.pdf.

> Read every drawing and tell me what you find: units, layers, how many floors, and any problems
> (xrefs, open walls, duplicate lines). Don't build anything yet.

## Building

> Build the ground floor from ground.dxf. Take the heights from section-AA.pdf and show me the
> numbers table before you build.

> The sheet has all three floors side by side. Split it into one file per floor, using grid A/1 as
> the origin on each.

> Floor-to-floor 3200, slab 200. Walls 3000 high. Doors 2100. Window sill 900, head 2100.
> Build N00, then check it against the drawing.

> Add the first floor from first.dxf as N01 with a hip roof, 600 overhang.

> Add the stair from the ground floor plan: L-shaped, 1000 wide, starting at the bottom riser by the
> entrance, 18 risers.

## Fixing what was built

> Window V3 on wall W2 should be 1800 wide, not 1500. Keep its left jamb where it is.

> The living room wall is 3000 high but the section shows a 3300 double-height space there. Fix
> that wall only.

> Undo the last change.

## Refining an existing model

> Look at this model and list what's wrong. Then wait. I'll add my own list, and you'll merge both
> into one prioritised plan. Make no changes yet.

> Step 1 only: every window is loose frame and glass groups. Find the window types, tell me how
> many of each, and wait for my yes before making them components.

> Organise the model: tags in English, hierarchy Site > Building > Level 00 / Level 01 > Structure,
> Walls, Windows, Roof. Don't change any geometry, and prove it with the face count.

> Apply SketchUp's default materials: concrete for slabs, white plaster for walls, oak for window
> frames with the grain along each piece's long side, clear glass. Then check for inside-out faces.

> Cut pour joints 10 mm wide and 10 mm **down** into the ground slab, lined up with the column grid
> in both directions.

> Chamfer the outer slab edge 20 × 20 mm all round.

> Pendant lamp: three arms, 600 long, coming out from a centre point at 120° (like a windmill seen
> from below), hanging 2400 above the floor. Sketch attached.

## Checking

> Check the model against the drawings: heights, openings, stairs, faces. Then ask me what I see.

## Outputs

> Make scenes for every room plus the exteriors, then export them at 3840 × 2160 into output/scenes.

> Export the drawing set: plans, four elevations, sections AA and BB, and the axonometrics.

> Export hidden-line versions of the scenes for an AI render pass, without the trees and cars.

## Habits that save hours

- **List the problems yourself.** Claude's own review misses things you'd spot in two seconds.
- **Ask for the plan first, changes second.**
- **Spell out direction:** down into, up from, along the long side, aligned with the grid.
- **Send a picture:** a sketch or a reference photo saves several rounds of guessing.
- **New chat per phase:** setup, build, refine, materials, site, outputs. `notes.md` carries the state.
- **Save the model before big steps.** Claude makes backups once it has a file to copy.
