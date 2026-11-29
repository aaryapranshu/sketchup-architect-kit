#!/usr/bin/env bash
# Installs (or repairs) the SketchUp Architect Kit on macOS.
#   0. checks the machine: SketchUp Pro, uv, the claude CLI, disk space
#   1. copies Plomada's extension into SketchUp's Plugins folder
#   2. builds Plomada's Python bridge (uv sync)
#   3. registers the bridge with Claude Code as the MCP server "sketchup" (user scope)
#   4. installs Plomada's agent skill to ~/.claude/skills/plomada
#   5. writes studio/install.json
# Safe to run again: each step replaces what it installed before.
#
#   bash scripts/install.sh              install
#   bash scripts/install.sh --check      preflight only, changes nothing
#   bash scripts/install.sh --dry-run    print what it would do
#   bash scripts/install.sh --year 2025  pick the SketchUp version (default: the newest installed)
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLOMADA="$KIT/plomada"
UV_PIN="0.11.25"   # the uv version Plomada's lockfile is made with
MODE=install
YEAR=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) MODE=check ;;
    --dry-run) MODE=dry ;;
    --year) YEAR="${2:-}"; shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 64 ;;
  esac
  shift
done

ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; }
step() { printf '\n\033[1m[%s] %s\033[0m\n' "$1" "$2"; }
run()  { if [ "$MODE" = dry ]; then printf '    would run: %s\n' "$*"; else "$@"; fi; }

VERSION="$(sed -n "s/.*VERSION = '\(.*\)'.*/\1/p" "$PLOMADA/extension/plomada/version.rb")"
FAIL=0

# ---------------------------------------------------------------- 0. preflight
step 0 "Preflight"
if [ "$(uname -s)" != Darwin ]; then
  bad "This script is for macOS. On Windows run: powershell -ExecutionPolicy Bypass -File scripts\\install.ps1"
  exit 1
fi
ok "macOS $(sw_vers -productVersion) on $(uname -m); kit at $KIT"
case "$KIT" in
  *"/Library/Mobile Documents/"*|*"/CloudStorage/"*|"$HOME/Desktop"*|"$HOME/Documents"*)
    warn "The kit is in a folder that may sync to iCloud or another cloud drive. Plomada's environment holds thousands of small files; move the kit to e.g. ~/sketchup-architect-kit if syncing gets slow." ;;
esac

free_kb=$(df -Pk "$HOME" | awk 'NR==2 {print $4}')
free_gb=$(awk -v k="$free_kb" 'BEGIN {printf "%.1f", k/1048576}')
if [ "$free_kb" -lt 524288 ]; then
  bad "Only ${free_gb} GB free on disk. The bridge needs about 0.5 GB. Free some space first."; FAIL=1
elif [ "$free_kb" -lt 3145728 ]; then
  warn "${free_gb} GB free. Enough for the kit; SketchUp, scene images and OBJ exports need several GB more."
else
  ok "${free_gb} GB free"
fi

UV="$(command -v uv || true)"
[ -z "$UV" ] && [ -x "$HOME/.local/bin/uv" ] && UV="$HOME/.local/bin/uv"
[ -z "$UV" ] && [ -x "$HOME/.cargo/bin/uv" ] && UV="$HOME/.cargo/bin/uv"
if [ -n "$UV" ]; then ok "uv $("$UV" --version | awk '{print $2}')"
else bad "uv is not installed. Install it with:  curl -LsSf https://astral.sh/uv/install.sh | sh   then run this again."; FAIL=1; fi

CLAUDE="$(command -v claude || true)"
[ -z "$CLAUDE" ] && [ -x "$HOME/.local/bin/claude" ] && CLAUDE="$HOME/.local/bin/claude"
[ -z "$CLAUDE" ] && [ -x "$HOME/.claude/local/claude" ] && CLAUDE="$HOME/.claude/local/claude"
if [ -n "$CLAUDE" ]; then ok "claude CLI at $CLAUDE"
else bad "The claude CLI isn't on PATH. Install Claude Code (docs.claude.com/en/docs/claude-code), then run this again."; FAIL=1; fi

if [ -z "$YEAR" ]; then
  YEAR="$( { ls -d /Applications/SketchUp\ 20[0-9][0-9] 2>/dev/null; ls -d "$HOME/Library/Application Support/SketchUp 20"[0-9][0-9] 2>/dev/null; } \
    | sed -E 's/.*SketchUp (20[0-9]{2})$/\1/' | sort -n | tail -1 || true)"
fi
APP="/Applications/SketchUp $YEAR/SketchUp.app"
SUPPORT="$HOME/Library/Application Support/SketchUp $YEAR"
PLUGINS="$SUPPORT/SketchUp/Plugins"
if [ -z "$YEAR" ]; then
  bad "SketchUp isn't installed. Install SketchUp Pro 2025 or 2026 (the free trial works), open it once and sign in, then run this again."; FAIL=1
else
  if [ -d "$APP" ]; then ok "SketchUp $YEAR at $APP"
  else warn "SketchUp $YEAR's app wasn't found in /Applications/SketchUp $YEAR/ (its settings folder exists). If it lives elsewhere, that's fine."; fi
  if [ "$YEAR" -lt 2024 ]; then bad "SketchUp $YEAR is too old. Plomada needs 2024 or newer (tested on 2025 and 2026)."; FAIL=1
  elif [ "$YEAR" -eq 2024 ]; then warn "SketchUp 2024 is supported by feature detection but untested. 2025 or 2026 is safer."; fi
  if [ -d "$SUPPORT" ]; then ok "SketchUp $YEAR has been opened before (settings folder exists)"
  else bad "SketchUp $YEAR has never been opened. Open it once, sign in with the account that holds the Pro licence, quit it, then run this again."; FAIL=1; fi
  if pgrep -xq SketchUp; then warn "SketchUp is open. Quit it (Cmd+Q) and reopen it after the install so it loads the extension."; fi
  for other in su_mcp.rb sketchup_mcp_server.rb sketchup_mcp.rb; do
    [ -e "$PLUGINS/$other" ] && warn "Another SketchUp MCP plugin is installed ($other). It can stay, but Claude will use Plomada as 'sketchup'."
  done
fi

ODA_BIN=""
for app in /Applications/ODAFileConverter*.app "$HOME/Applications/ODAFileConverter"*.app; do
  [ -x "$app/Contents/MacOS/ODAFileConverter" ] && ODA_BIN="$app/Contents/MacOS/ODAFileConverter"
done
if [ -n "$ODA_BIN" ]; then ok "ODA File Converter found: DWG files open directly"
else warn "No ODA File Converter: give Claude DXF files (AutoCAD: Save As > DXF), or install the free ODA File Converter from opendesign.com and run this again to read DWG directly."; fi

EXE="$PLOMADA/.venv/bin/plomada-mcp"
if [ -n "$CLAUDE" ] && [ -f "$HOME/.claude.json" ] && grep -q '"sketchup"' "$HOME/.claude.json" && ! grep -qF "$EXE" "$HOME/.claude.json"; then
  warn "Claude already has an MCP server called 'sketchup' that isn't this kit's. It will be replaced."
fi

if [ "$MODE" = check ]; then
  echo
  if [ "$FAIL" -eq 0 ]; then echo "Preflight passed. Run: bash scripts/install.sh"; else echo "Fix the ✗ items above, then run this again."; fi
  exit "$FAIL"
fi
if [ "$FAIL" -ne 0 ]; then echo; echo "Fix the ✗ items above, then run this again."; exit 1; fi

# ---------------------------------------------------------------- 1. extension
step 1 "SketchUp extension (Plomada $VERSION)"
run mkdir -p "$PLUGINS"
run rm -rf "$PLUGINS/plomada"
run cp "$PLOMADA/extension/plomada.rb" "$PLUGINS/"
run cp -R "$PLOMADA/extension/plomada" "$PLUGINS/"
ok "copied plomada.rb and plomada/ to $PLUGINS"

# ---------------------------------------------------------------- 2. bridge
step 2 "Python bridge (uv sync; downloads Python packages the first time)"
if [ "$MODE" = dry ]; then
  printf '    would run: (cd %s && %s tool run --from uv==%s uv sync)\n' "$PLOMADA" "$UV" "$UV_PIN"
else
  if ! (cd "$PLOMADA" && "$UV" tool run --from "uv==$UV_PIN" uv sync --quiet); then
    warn "the pinned uv $UV_PIN failed; trying the installed uv"
    (cd "$PLOMADA" && "$UV" sync --quiet)
  fi
  [ -x "$EXE" ] || { bad "uv sync did not produce $EXE"; exit 1; }
  ok "bridge: $EXE"
fi

# ---------------------------------------------------------------- 3. Claude Code
step 3 "Register with Claude Code (MCP server 'sketchup', user scope)"
if [ "$MODE" = dry ]; then
  printf '    would run: claude mcp remove sketchup -s user; claude mcp add-json -s user sketchup {"type":"stdio","command":"%s"%s}\n' \
    "$EXE" "${ODA_BIN:+,\"env\":{\"PLOMADA_ODA\":\"$ODA_BIN\"}}"
else
  JSON="$("$PLOMADA/.venv/bin/python" -I -c 'import json,sys
cfg = {"type": "stdio", "command": sys.argv[1], "args": []}
if sys.argv[2]:
    cfg["env"] = {"PLOMADA_ODA": sys.argv[2]}
print(json.dumps(cfg))' "$EXE" "$ODA_BIN")"
  "$CLAUDE" mcp remove sketchup -s user >/dev/null 2>&1 || true
  "$CLAUDE" mcp add-json -s user sketchup "$JSON" >/dev/null
  ok "registered: $EXE${ODA_BIN:+ (with ODA for DWG)}"
fi

# ---------------------------------------------------------------- 4. skill
step 4 "Plomada's agent skill"
run mkdir -p "$HOME/.claude/skills"
run rm -rf "$HOME/.claude/skills/plomada"
run cp -R "$PLOMADA/skill" "$HOME/.claude/skills/plomada"
ok "installed to ~/.claude/skills/plomada"

# ---------------------------------------------------------------- 5. record
step 5 "Record the install"
if [ "$MODE" != dry ]; then
  "$PLOMADA/.venv/bin/python" -I -c 'import json,sys,datetime
keys = ["kit", "plomada", "plomada_version", "sketchup_year", "plugins", "mcp_command", "oda"]
data = dict(zip(keys, sys.argv[1:]))
data["installed_at"] = datetime.datetime.now().isoformat(timespec="seconds")
open(sys.argv[-1], "w").write(json.dumps(data, indent=1) + "\n")' \
    "$KIT" "$PLOMADA" "$VERSION" "$YEAR" "$PLUGINS" "$EXE" "$ODA_BIN" "$KIT/studio/install.json"
fi
ok "studio/install.json"

[ "${SAK_FROM_BOOTSTRAP:-}" = 1 ] && exit 0
cat <<EOF

Installed. Next:
  1. Open SketchUp (if it was open, quit it with Cmd+Q and open it again). Extensions > Plomada should be there.
  2. Start Claude in this folder: $KIT
     (Claude desktop app: Code > Local > choose this folder. Or Terminal: cd "$KIT" && claude)
     If Claude was already running, quit and reopen it so it loads the 'sketchup' tools.
  3. Type: onboard   (it picks up where it stopped)
EOF
