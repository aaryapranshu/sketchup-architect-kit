"""Checks the whole chain Claude uses: the Plomada bridge -> SketchUp -> the Plomada extension.

It starts the bridge exactly as Claude does (an MCP server over stdio) and calls its `status`
tool, so it works even in a Claude session that started before the 'sketchup' tools existed.
Read-only: it changes nothing in SketchUp.

    macOS / Git Bash:  scripts/check
    Windows PowerShell:
      & "$HOME\\sketchup-architect-kit\\plomada\\.venv\\Scripts\\python.exe" -I "$HOME\\sketchup-architect-kit\\scripts\\check_connection.py"

Exit codes: 0 working · 1 SketchUp not reachable · 2 reachable but not usable (not Pro, wrong
protocol) · 3 the kit isn't installed.
"""

from __future__ import annotations

import asyncio
import json
import os
import sys
from pathlib import Path

KIT = Path(__file__).resolve().parent.parent
BIN = KIT / "plomada" / ".venv" / ("Scripts" if os.name == "nt" else "bin")
EXE = BIN / ("plomada-mcp.exe" if os.name == "nt" else "plomada-mcp")

FIXES = """What to do:
  1. Open SketchUp (Pro, 2025 or 2026) if it's closed. If it was open during the install, quit it and open it again.
  2. If SketchUp asked whether to load an extension it can't identify, allow Plomada.
  3. Check the menu Extensions > Plomada exists. If not: Extensions > Extension Manager, find Plomada, enable it, restart SketchUp.
  4. Close any dialog open in SketchUp (save prompts, update notices).
  5. Still failing: Extensions > Plomada > Restart server, then check again."""


async def ask_status() -> tuple[bool, str]:
    from mcp import ClientSession, StdioServerParameters
    from mcp.client.stdio import stdio_client

    params = StdioServerParameters(command=str(EXE), args=[], env=dict(os.environ))
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await asyncio.wait_for(session.initialize(), 30)
            result = await asyncio.wait_for(session.call_tool("status", {}), 30)
    text = "\n".join(getattr(c, "text", "") for c in result.content)
    # the field is is_error in mcp 2.x and isError in 1.x
    is_error = getattr(result, "is_error", None)
    if is_error is None:
        is_error = getattr(result, "isError", False)
    return bool(is_error), text


def main() -> int:
    if not EXE.exists():
        print("NOT INSTALLED: Plomada's bridge isn't built in this kit.")
        print("Fix: run the installer (macOS: bash scripts/install.sh; Windows: scripts\\install.ps1), or type 'onboard' in Claude.")
        return 3
    try:
        is_error, text = asyncio.run(ask_status())
    except Exception as exc:  # the bridge didn't start or didn't answer
        print(f"NOT WORKING: the Plomada bridge didn't answer ({type(exc).__name__}: {exc}).")
        print("Fix: run the installer again, then check again.")
        return 3

    try:
        st = json.loads(text)
    except ValueError:
        st = None
    if is_error or not isinstance(st, dict) or not st.get("connected"):
        print("NOT CONNECTED: Claude's side is installed, but SketchUp isn't answering.")
        print(f"Plomada says: {text.strip()[:300]}")
        print(FIXES)
        return 1

    caps = st.get("capabilities") or {}
    ext = st.get("server_version", "?")
    bridge = st.get("bridge_version", "?")
    if st.get("protocol") != 1:
        print(f"NOT USABLE: the SketchUp extension speaks protocol {st.get('protocol')}, the bridge speaks 1.")
        print("Fix: run the installer again (it copies the matching extension), then restart SketchUp.")
        return 2
    if not caps.get("pro"):
        print("NOT USABLE: this SketchUp isn't Pro. Plomada needs SketchUp Pro (Free and Go don't have the Ruby API it uses).")
        return 2

    refine = "on" if st.get("allow_ruby") else "off (turn on in SketchUp: Extensions > Plomada > Settings > Allow execute_ruby)"
    mismatch = f"  NOTE: extension {ext} and bridge {bridge} differ; run the installer again." if ext != bridge else ""
    print("WORKING: Claude can reach SketchUp.")
    print(f"  Plomada extension {ext}, bridge {bridge}; SketchUp Pro: yes; FBX export: {'yes' if caps.get('fbx_export') else 'no'}")
    print(f"  Refine mode (execute_ruby): {refine}")
    if mismatch:
        print(mismatch)
    return 0


if __name__ == "__main__":
    sys.exit(main())
