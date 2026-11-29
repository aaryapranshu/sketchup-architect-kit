# SketchUp Architect Kit

Claude models in SketchUp for you. Give it your AutoCAD drawings, sections and elevations, or just
describe the building, and it builds the model: real walls, openings, slabs, stairs and roofs, to
the millimetre. It also cleans up models you already have, and exports scenes and drawing sets.

You stay the architect. It asks before it builds, shows you every step, and learns your office's
standards as you correct it.

## What you need

- **SketchUp Pro 2025 or 2026**, opened once and signed in. Pro, not Free or Go. The trial works.
- **The Claude desktop app** (claude.ai/download) on a **paid plan**: Pro, Max, Team or Enterprise.
  The free plan doesn't include Claude Code.
- About **1 GB of free disk**, plus room for your exports.

## Setup: Claude does it

1. Open the Claude desktop app > **Code** > **Local**, and pick any folder (your user folder is fine).
2. Paste the message for your computer and send it.

   **Windows:**

   > Set up the SketchUp Architect Kit on this computer. Run this in PowerShell, allowing up to 10 minutes: `irm https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.ps1 | iex` Then follow the next steps it prints and check the SketchUp connection for me.

   **Mac:**

   > Set up the SketchUp Architect Kit on this computer. Run this in the terminal, allowing up to 10 minutes: `curl -fsSL https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.sh | bash` Then follow the next steps it prints and check the SketchUp connection for me.

3. Click **Allow** when Claude asks to run it (and **Yes** if Windows asks to install Git).
   Claude installs everything: Git, Python tools, Claude Code's command line, the kit,
   and Plomada inside SketchUp.
4. When Claude asks: open SketchUp, **allow the Plomada extension** if SketchUp asks, and say "done".
   Claude checks the connection and tells you it's working.
5. Open a **new chat in the `sketchup-architect-kit` folder** (Code > Local > that folder; Claude
   copies its path to your clipboard). That's where you work from now on. The SketchUp tools load in
   new chats.

Type **onboard** in that folder any time. It checks the connection (and repairs the install if
needed) and shows how to use the kit. It doesn't build or change anything.

Prefer to run the setup yourself? Paste the same command into PowerShell or Terminal.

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
bootstrap.ps1 / .sh       the one-command setup Claude runs for you
scripts/                  install.sh (Mac) · install.ps1 (Windows) · check (connection) · doctor.sh · dxf tools · update-plomada.sh
studio/                   your standards, lessons and layer mapping (filled in as you work)
projects/                 your projects: drawings in, models and exports out (never committed)
docs/prompt-cookbook.md   prompts that work
```

**Plomada** does the heavy lifting: it turns plans into exact SketchUp geometry. It's by Mats2208
([plomada-sketchup-mcp](https://github.com/Mats2208/plomada-sketchup-mcp), MIT). This kit adds the
setup, the connection check, the drawing tools, the accuracy rules and the Refine workflow. Details
in [THIRD_PARTY.md](THIRD_PARTY.md).

## If something breaks

Type **onboard** in the kit folder: Claude checks the connection, repairs the install if needed,
and tells you what to do on the SketchUp side. By hand:

```bash
scripts/check            # is Claude connected to SketchUp? prints WORKING or what to fix
bash scripts/doctor.sh   # checks every part of the install
```

Running the setup command again also updates the kit and repairs the install.
