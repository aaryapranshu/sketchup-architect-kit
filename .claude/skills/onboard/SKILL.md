---
name: onboard
description: Set up the SketchUp Architect Kit end to end, or resume a setup that stopped. Installs Plomada into SketchUp, connects it to Claude Code, verifies it with a test build, interviews the architect for their standards, and calibrates on one of their real drawings. Use when the user types "onboard", "set me up", "install", "setup", "start", or when studio/profile.md is missing or not complete. Also use to repair ("it's not connecting", "reinstall", "update Plomada").
---

# Onboard

The goal: by the end, the architect has watched Claude build one of **their own** drawings correctly
in SketchUp, and the kit knows their standards. Plan on about 20 minutes plus two app restarts.

Talk like a colleague, not a wizard. Short messages. One thing to do at a time. When you need answers,
ask them as a numbered list with your suggested default after each, so "ok" accepts them all.

## 0. Where are we?

Resume, never restart. Work out the stage in this order:

1. If `studio/profile.md` doesn't exist, copy `studio/profile.template.md` to it. Read its `Setup status`.
2. Run `bash scripts/doctor.sh` (on Windows also check `studio/install.json` exists).
3. Check whether the `mcp__sketchup__status` tool exists in this session.

| Finding | Go to |
|---|---|
| Doctor says not installed | §1 |
| Installed, but no `mcp__sketchup__*` tools in this session | §2 (restarts) |
| Tools present, status not yet `verified` | §3 |
| `verified` | §4 |
| `interviewed` | §5 |
| `complete` | Ask what they want: repair/update (§1), redo the interview (§4), calibrate on a new drawing (§5) |

The first time, open with three lines: what's about to happen, roughly how long it takes, and what
they'll need nearby: SketchUp Pro 2025 or 2026 installed, and **one real project's floor plan
(DWG/DXF) plus its section and an elevation (PDF or image)**.

## 1. Install

1. Preflight: `bash scripts/install.sh --check` (Windows:
   `powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Check`). Fix each ✗ with the user:
   - **SketchUp missing or never opened:** SketchUp Pro is a paid subscription with a free trial.
     That's their decision; don't push. They install it, open it once, sign in, quit. Then rerun the check.
   - **uv missing:** say what it is (Python's package manager, from Astral), get a yes, then run the
     command the check printed.
   - **Low disk:** tell them how much is free and that the bridge needs about 0.5 GB.
   - **No ODA File Converter:** optional. Without it they save DXF from AutoCAD. Mention it once.
2. Install: `bash scripts/install.sh` (Windows: `powershell -ExecutionPolicy Bypass -File scripts\install.ps1`).
   Show the result in two or three lines, not the whole log.
3. Set `Setup status: installed` in `studio/profile.md`, then go to §2.

## 2. Restarts (the session ends here)

New MCP tools only load when Claude starts. Tell the user exactly this, as a numbered list:

1. Quit SketchUp completely (Cmd+Q on Mac, close every window on Windows) and open it again with a
   **new, empty model**.
2. Check the menu **Extensions > Plomada** is there. If SketchUp asks whether to load an extension
   it can't identify, allow Plomada. If the menu is missing, open Extensions > Extension Manager,
   find Plomada and enable it.
3. Restart Claude in this same folder:
   - **Claude desktop app:** quit the app completely (menu bar / system tray > Quit, not just close
     the window), reopen it, Code > Local > this folder.
   - **Terminal:** type `/exit`, then run `claude` again in this folder.
4. Type **onboard**. Setup continues from here.

Stop and wait. Do nothing else in this session.

**If the tools are still missing after a restart in the desktop app,** the app may not be loading
user-level MCP servers (its docs don't promise it). Use the terminal instead: open PowerShell or
Terminal, `cd` to this folder, run `claude`, type onboard. Note in the profile which one works.

## 3. Verify

1. `mcp__sketchup__status`. It must say `protocol 1` and `capabilities.pro: true`.
   - Not reachable: `bash scripts/doctor.sh`; usually SketchUp is closed, the extension didn't load,
     or a dialog is open in SketchUp. Extensions > Plomada > Restart server fixes most of it.
   - `pro: false`: this is SketchUp Free/Go, and Plomada needs Pro. Stop and say so plainly.
2. **Smoke test, in an empty model.** Confirm the open model is empty or one they don't mind changing
   (`model_info`: zero entities). If it isn't, ask them to do File > New. Never build into their work.
   - `build_from_autocad(dxf_path="<kit>/plomada/tests/fixtures/casa_minimalista.dxf")`
   - `capture_view(view="fit")` and show it.
   - Expected from the build result: walls 4, openings 11 (4 doors, 7 windows), rooms 4,
     manifold true. Then `model_info(detail=true)`: the walls group manifold with 0 internal faces.
     Say how long the build took (about a second on a recent machine).
   - `undo(steps=1)` so the model is empty again.
   If anything differs, run `bash scripts/doctor.sh`, read Plomada's
   `~/.claude/skills/plomada/reference/troubleshooting.md`, and fix it before moving on.
3. **Refine mode (optional).** Explain in two lines: it lets Claude run Ruby inside SketchUp to
   reorganise, componentise and texture models that Plomada didn't build. Each run is one undo
   step, system commands are blocked, and Claude Code asks before every run. Ask if they want it.
   If yes: they tick **Extensions > Plomada > Settings > Allow execute_ruby**, then you run
   `execute_ruby(code="1 + 1")`. Expect `result: "2"`. Record on or off in the profile.
4. Set `Setup status: verified`.

## 4. Interview (their standards)

Three short rounds. Each one is a numbered list with suggested defaults. Write the answers into
`studio/profile.md` as you go, not at the end.

**Round A: who and what.**
1. Role: architect, interior designer, visualiser, student?
2. Typical projects: houses, apartments, commercial, interiors, hospitality, institutional?
3. What they want most: models from DWGs fast, cleaning up existing models, drawing sets and scenes,
   or all three?
4. Where the drawings come from: AutoCAD, ArchiCAD, Revit export, other?
5. What comes after SketchUp: Enscape, V-Ray, D5, Twinmotion, Lumion, Blender, nothing?
6. Where they practise (country). This sets the defaults for Round B.

**Round B: standards in mm.** Propose defaults for their region and let them correct:
floor-to-floor, structural slab, clear ceiling height, external wall, internal wall, door head,
window sill, window head, parapet, default roof (flat/gable/hip + overhang). For example in India:
brick walls 230 external and 115 internal, floor-to-floor 3000 to 3300. Say these are fallbacks
only: the drawings always win.

**Round C: drawings and outputs.**
1. Their layer standard (AIA like `A-WALL`, their own, or mixed). "Send me a DXF and I'll read it"
   is a fine answer; §5 does that anyway.
2. Scene image size (default 1920 × 1080), and whether they want the 2D drawing set exported.
3. Where finished files should go (default `projects/<name>/output/`).
4. A furniture model library, if they have one (optional; Plomada maps blocks to models with
   `mapa_componentes.json`; set it up later).

Set `Setup status: interviewed`.

## 5. Calibrate on their drawing

This is the "sample outputs" step and the proof. Ask them to drop these into
`projects/_calibration/input/` (create it):

1. **One floor plan** of a real past project, DWG or DXF. Messy is fine. That's the point.
2. **That project's section and one elevation**, PDF or image. They carry the heights.
3. **A screenshot of a SketchUp model they consider "done right"** (or the .skp). It's their visual
   standard: level of detail, materials, how components and tags are organised.
4. Optional: the finished SketchUp model of that same project, to compare against.

Then run the `build` skill's pipeline on it, narrating briefly:

1. `scripts/dxf info` and `clusters` on the plan; render it and look at it. Report units, the layers
   you think are walls, doors, windows and rooms, and every warning.
2. Propose the layer mapping. On a yes, save it as `studio/layers.json` (the `layers` argument of
   `plan_from_dxf`, format in `studio/layers.example.json`).
3. Crop to one floor if needed, `plan_from_dxf` with that mapping and the profile's heights, then
   `preview_plan`. Show the preview next to the drawing. List every item the report flags, and
   every difference you can see, as a table.
4. Read the section and the elevation. Build the numbers table (item, value, source) and get a yes.
5. In an empty model: `build_plan`, `capture_view`, then the `check` skill.
6. Ask what's wrong. Fix one thing at a time. Append every correction to `studio/lessons.md`.
7. Score it honestly in the profile's Calibration section: walls and openings right first time,
   corrections needed, anything Plomada can't do for this kind of drawing (see its limits).
8. If they gave a "done right" model, describe its visual standard in the profile in four or five
   lines (materials, detail level, component use, tag structure).

## 6. Finish

Set `Setup status: complete` and the date. Then give them this, adapted to their answers:

- **Start a project:** "New project <name>". Drop the drawings in `projects/<name>/input/`.
- **Build:** "Build the ground floor from plan.dxf. Heights from section.pdf."
- **Refine:** "Make every window a component" or "Organise the tags: Site > Building > Levels".
- **Check:** "Check the model against the drawings."
- **Outputs:** "Make the scenes and export the drawing set."
- **Rules of thumb:** one task per message, numbers over adjectives, a sketch for any odd shape,
  a fresh chat per phase.
- **If something breaks:** `bash scripts/doctor.sh`, or type onboard to repair.
