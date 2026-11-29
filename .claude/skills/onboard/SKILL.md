---
name: onboard
description: Set up or check the SketchUp Architect Kit - installs it if needed (you run the installer), waits for the user to open SketchUp and allow the Plomada extension, checks that Claude can reach SketchUp, and explains how to use the kit. Builds nothing, opens or changes no model, asks no setup questions. Use for "onboard", "set me up", "install", "is it working", "check the connection", "it's not connecting", "repair".
---

# Onboard

Onboarding does four things and nothing else:
1. Make sure the kit is installed.
2. Get the user to open SketchUp.
3. Check the connection.
4. Explain how to use the kit.

Don't build anything, don't touch the open model, don't interview the user. You do all the work;
the user's only job is SketchUp.

## 1. Installed?

Run `bash scripts/doctor.sh`. On Windows without Git Bash, check instead that
`plomada\.venv\Scripts\plomada-mcp.exe` and `studio\install.json` exist.

If anything is missing or failing, **run the installer yourself**. It's safe to run again.

- macOS: `bash scripts/install.sh`
- Windows: `powershell -ExecutionPolicy Bypass -File scripts\install.ps1`

Allow up to 10 minutes: the first run downloads Python packages.

When its preflight reports something:
- **uv missing:** run the install command it prints, then the installer again.
- **SketchUp missing or never opened:** stop and tell the user. Only they can do this: install
  SketchUp Pro 2025 or 2026 (a trial works), open it once, and sign in.
- **Anything else:** fix it if you can, or say exactly what the user needs to do.

## 2. SketchUp (the user's part)

Tell them, in three short lines:
1. Open SketchUp. If it was open during the install, quit it completely and open it again.
2. If SketchUp asks whether to load an extension it can't identify, allow **Plomada**.
3. Say "done" when SketchUp is open.

Wait for them.

## 3. Check the connection

- If `mcp__sketchup__status` exists in this session, call it. Working means `connected`,
  `protocol 1` and `capabilities.pro: true`.
- Otherwise the tools haven't loaded into this chat yet. Run the check script, which talks to
  SketchUp the same way:
  - macOS or Git Bash: `scripts/check`
  - Windows PowerShell: `& "<kit>\plomada\.venv\Scripts\python.exe" -I "<kit>\scripts\check_connection.py"`

It prints WORKING, NOT CONNECTED (exit 1), NOT USABLE (exit 2) or NOT INSTALLED (exit 3).

**If it's not working,** work through the fixes it prints with the user, one at a time, and check
again after each:
1. SketchUp is closed: open it.
2. The extension didn't load: allow it, or go to Extensions > Extension Manager, enable Plomada,
   and restart SketchUp.
3. A dialog is open in SketchUp: close it.
4. Still failing: Extensions > Plomada > Restart server.

Not Pro means SketchUp Free or Go. Plomada can't work there; say so plainly. After two failed
rounds, run `bash scripts/doctor.sh` and read `~/.claude/skills/plomada/reference/troubleshooting.md`.

**When it works,** report it in two or three lines: working, the Plomada version, and whether
Refine mode is on.

## 4. How to use it

**If the check went through the script** (no `mcp__sketchup__*` tools in this chat), say first:
"To start working, open a **new chat in the kit folder** (`<kit path>`): in the Claude desktop app,
Code > Local > that folder; in a terminal, `cd` there and run `claude`. The SketchUp tools load in
new chats."

Then give them this, short:

- **Start a project:** "New project Villa Shah". Put the drawings (DWG or DXF), sections and
  elevations (PDF or image) in the folder it creates.
- **Build:** "Build the ground floor from ground.dxf, heights from section.pdf." I read the drawing,
  show you what I understood and a table of every height, and build only after your yes.
- **Change:** "Move window V3 600 mm left", "Make the living room walls 3300 high". One task per message.
- **Clean up any model:** "Make every window a component", "Organise the tags", "Apply materials".
  This needs Refine mode: SketchUp > Extensions > Plomada > Settings > Allow execute_ruby.
- **Check:** "Check the model against the drawings."
- **Outputs:** "Make the scenes and export the drawing set."
- **Tips:** numbers rather than adjectives; a sketch or photo for any unusual shape; a fresh chat
  for each phase. Every change I make is one Ctrl+Z in SketchUp.
- **If it stops working:** type **onboard** again.
