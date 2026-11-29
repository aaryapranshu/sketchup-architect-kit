# SketchUp Architect Kit

Claude models in SketchUp for you. Give it your AutoCAD drawings, sections and elevations, or just
describe the building, and it builds the model: real walls, openings, slabs, stairs and roofs, to
the millimetre. It also cleans up models you already have, and exports scenes and drawing sets.

You stay the architect. It asks before it builds, shows you every step, and learns your office's
standards as you correct it.

## Setup: one command, then "onboard"

SketchUp Pro must be installed and opened once. Then paste one line:

**Windows:** open PowerShell (Start menu, type "PowerShell"; no admin needed) and paste:

```powershell
irm https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.ps1 | iex
```

**Mac:** open Terminal and paste:

```bash
curl -fsSL https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.sh | bash
```

It installs what's missing (Git on Windows, uv, Claude Code), downloads the kit to your home folder,
puts Plomada into SketchUp and connects it to Claude. Then:

1. Reopen SketchUp. **Extensions > Plomada** appears.
2. Open the **Claude desktop app > Code > Local**, pick the `sketchup-architect-kit` folder in your
   home folder (the setup copies its path to your clipboard). Or in a terminal: `cd ~/sketchup-architect-kit` and `claude`.
3. Type **onboard**.

Onboarding tests the connection with a sample house, asks about your office standards, then builds
one of your own drawings with you, so you see how accurate it is before you rely on it. Running the
setup command again updates the kit and repairs the install.

## What you need

- **SketchUp Pro 2025 or 2026** (Mac or Windows). Pro, not Free or Go. The free trial works.
- **Claude Code** (the `claude` command), signed in.
- About **1 GB of free disk** for the kit, plus room for your exports.
- For the calibration step: one real project's **floor plan (DWG or DXF)**, its **section** and an
  **elevation** (PDF or image), and a screenshot of a SketchUp model you consider well made.

## What it does

| You say | It does |
|---|---|
| "Build the ground floor from plan.dwg, heights from the section" | Reads the drawing, shows you what it understood and a numbers table, builds on your yes, then checks itself |
| "The sheet has all the floors side by side" | Finds each drawing on the sheet, splits them on a shared origin so the floors stack |
| "Move window V3 600 to the left" | One precise edit, one Ctrl+Z |
| "Make every window a component" / "organise the tags" | Refine mode: cleans up any model, including ones it didn't build |
| "Apply materials, grain along the long side" | Loads SketchUp's materials and orients textures piece by piece |
| "Check the model against the drawings" | Measured checks (heights, openings, stairs, faces), then asks what you see |
| "Export the scenes and the drawing set" | Room and exterior scenes, images, plans, elevations, sections, axonometrics |

More in [docs/prompt-cookbook.md](docs/prompt-cookbook.md).

## How it stays accurate

- **No invented numbers.** Every height and thickness comes from your drawings, your studio profile
  or you, and it shows you the table before building.
- **Look, then build.** It reads and renders each drawing, previews the plan it inferred, lists
  everything it was unsure about, and waits for your yes.
- **Exact geometry.** Walls, junctions and openings are solved by code (Plomada), not drawn freehand
  by the AI: closed solids, real holes with reveals, one undo step per change.
- **One task at a time,** each verified with counts and a capture.
- **It learns.** Every correction you make is written to `studio/lessons.md` and applied from then on.

## Honest limits

- A drawing made with no special preparation (walls as double lines, doors with swings) gives a
  **draft** that it reviews with you. Drawings on Plomada's layer standard are exact.
- It doesn't read single-line walls, stairs, slabs or furniture from ordinary drawings. It adds
  those from what it reads on the plan, and confirms them with you.
- Stairs are solid, without railings. Walls curve in plan only. The terrain is flat.
- It can't read heights off a plan. They come from your sections and elevations, or from your
  studio defaults.
- Refine mode lets Claude run Ruby inside SketchUp. It's off until you switch it on in
  Extensions > Plomada > Settings. Every run is one undo step, system commands are blocked, and
  Claude Code asks before each run. Use it on your own machine, not one your company locks down.

## What's inside

```
CLAUDE.md                 the operating rules Claude follows in this folder
.claude/skills/           onboard · build · refine · check
.claude/settings.json     pre-approved safe tools, and a health check at session start
plomada/                  Plomada, the SketchUp MCP server and extension (MIT, vendored)
scripts/                  install.sh (Mac) · install.ps1 (Windows) · doctor.sh · dxf tools · update-plomada.sh
studio/                   your profile, lessons and layer mapping (created during onboarding)
projects/                 your projects: drawings in, models and exports out (never committed)
docs/prompt-cookbook.md   prompts that work
```

**Plomada** does the heavy lifting: it turns plans into exact SketchUp geometry. It's by Mats2208
([plomada-sketchup-mcp](https://github.com/Mats2208/plomada-sketchup-mcp), MIT). This kit adds the
installer, the drawing tools, the accuracy rules, the onboarding and the Refine workflow. Details
in [THIRD_PARTY.md](THIRD_PARTY.md).

## If something breaks

```
bash scripts/doctor.sh
```

It checks every part and says how to fix what's wrong. Or type **onboard** and choose repair.
On Windows, use `powershell -ExecutionPolicy Bypass -File scripts\install.ps1` to reinstall.
