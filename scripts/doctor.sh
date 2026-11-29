#!/usr/bin/env bash
# Health check for the SketchUp Architect Kit.
#   bash scripts/doctor.sh           every check, with the fix for each failure (exit 1 if any fails)
#   bash scripts/doctor.sh --brief   one line for the start of a session (always exit 0)
set -uo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLOMADA="$KIT/plomada"
BRIEF=0
[ "${1:-}" = "--brief" ] && BRIEF=1

VERSION="$(sed -n "s/.*VERSION = '\(.*\)'.*/\1/p" "$PLOMADA/extension/plomada/version.rb" 2>/dev/null)"
FAILS=()
NOTES=()
ok()   { [ $BRIEF -eq 1 ] || printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { NOTES+=("$*"); [ $BRIEF -eq 1 ] || printf '  \033[33m!\033[0m %s\n' "$*"; }
bad()  { FAILS+=("$*"); [ $BRIEF -eq 1 ] || printf '  \033[31m✗\033[0m %s\n' "$*"; }
json_get() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" "$KIT/studio/install.json" 2>/dev/null | head -1; }

case "$(uname -s)" in
  Darwin) OS=mac ;;
  MINGW*|MSYS*|CYGWIN*) OS=win ;;
  *) OS=other ;;
esac

if [ "$OS" = other ]; then
  [ $BRIEF -eq 1 ] && echo "SketchUp kit: this OS isn't supported (macOS or Windows only)." || echo "macOS or Windows only."
  exit 0
fi

YEAR="$(json_get sketchup_year)"
if [ "$OS" = mac ]; then
  [ -z "$YEAR" ] && YEAR="$(ls -d /Applications/SketchUp\ 20[0-9][0-9] 2>/dev/null | sed -E 's/.*SketchUp (20[0-9]{2})$/\1/' | sort -n | tail -1)"
  PLUGINS="$HOME/Library/Application Support/SketchUp $YEAR/SketchUp/Plugins"
  EXE="$PLOMADA/.venv/bin/plomada-mcp"
  TOKEN="$HOME/.local/share/Plomada/bridge.token"
  running() { pgrep -xq SketchUp; }
  listening() { lsof -nP -iTCP:7883 -sTCP:LISTEN >/dev/null 2>&1; }
else
  APPDATA_U="$(cygpath -u "${APPDATA:-}" 2>/dev/null || echo "${APPDATA:-}")"
  LOCAL_U="$(cygpath -u "${LOCALAPPDATA:-}" 2>/dev/null || echo "${LOCALAPPDATA:-}")"
  [ -z "$YEAR" ] && YEAR="$(ls -d "/c/Program Files/SketchUp/SketchUp 20"[0-9][0-9] 2>/dev/null | sed -E 's/.*SketchUp (20[0-9]{2})$/\1/' | sort -n | tail -1)"
  PLUGINS="$APPDATA_U/SketchUp/SketchUp $YEAR/SketchUp/Plugins"
  EXE="$PLOMADA/.venv/Scripts/plomada-mcp.exe"
  TOKEN="$LOCAL_U/Plomada/bridge.token"
  running() { tasklist.exe 2>/dev/null | grep -qi '^SketchUp.exe'; }
  listening() { netstat.exe -ano 2>/dev/null | grep -E '127\.0\.0\.1:7883 .*LISTENING' -q; }
fi

[ $BRIEF -eq 1 ] || printf '\n\033[1mSketchUp Architect Kit: doctor\033[0m  (kit %s, Plomada %s)\n\n' "$KIT" "$VERSION"

# install ------------------------------------------------------------------------
if [ -z "$YEAR" ]; then bad "SketchUp isn't installed (need SketchUp Pro 2025 or 2026)"
else ok "SketchUp $YEAR"; fi

if [ -f "$PLUGINS/plomada.rb" ] && [ -f "$PLUGINS/plomada/version.rb" ]; then
  INSTALLED="$(sed -n "s/.*VERSION = '\(.*\)'.*/\1/p" "$PLUGINS/plomada/version.rb")"
  if [ "$INSTALLED" = "$VERSION" ]; then ok "extension $INSTALLED in SketchUp's Plugins"
  else bad "the extension in SketchUp is $INSTALLED but the kit has $VERSION: run the installer again"; fi
else
  bad "the Plomada extension isn't in SketchUp's Plugins folder: run the installer"
fi

if [ -x "$EXE" ]; then ok "bridge built"
else bad "the Python bridge isn't built: run the installer"; fi

EXE_JSON="$EXE"   # how the path appears inside ~/.claude.json
[ "$OS" = win ] && EXE_JSON="$(cygpath -w "$EXE" 2>/dev/null | sed 's/\\/\\\\/g')"
if [ -f "$HOME/.claude.json" ] && grep -qF "$EXE_JSON" "$HOME/.claude.json" 2>/dev/null; then
  ok "registered with Claude Code as 'sketchup'"
elif [ -f "$HOME/.claude.json" ] && grep -q '"sketchup"' "$HOME/.claude.json" 2>/dev/null; then
  bad "Claude's 'sketchup' server points somewhere else (was the kit folder moved?): run the installer again"
else
  bad "not registered with Claude Code: run the installer"
fi

if [ -f "$HOME/.claude/skills/plomada/SKILL.md" ]; then ok "Plomada skill installed"
else bad "Plomada's skill isn't in ~/.claude/skills/plomada: run the installer"; fi

# live ---------------------------------------------------------------------------
LIVE=0
if running; then
  if listening; then ok "SketchUp is open and Plomada is listening on 7883"; LIVE=1
  else bad "SketchUp is open but Plomada isn't listening: restart SketchUp, or Extensions > Plomada > Restart server"; fi
else
  warn "SketchUp is closed: open it before modelling"
fi
if [ -f "$TOKEN" ]; then ok "bridge token present"
elif [ ${#FAILS[@]} -eq 0 ]; then warn "no bridge token yet: it appears the first time SketchUp loads the extension"; fi

# studio -------------------------------------------------------------------------
PROFILE="$KIT/studio/profile.md"
if [ -f "$PROFILE" ] && grep -qi 'Setup status: *complete' "$PROFILE"; then ok "studio profile complete"
elif [ -f "$PROFILE" ]; then warn "onboarding isn't finished: type 'onboard' in Claude"
else warn "no studio profile yet: type 'onboard' in Claude"; fi

# summary ------------------------------------------------------------------------
if [ $BRIEF -eq 1 ]; then
  if [ ! -f "$KIT/studio/install.json" ] && [ ${#FAILS[@]} -gt 0 ]; then
    echo "SketchUp kit: not installed yet. Tell the user to type 'onboard'."
  elif [ ${#FAILS[@]} -gt 0 ]; then
    echo "SketchUp kit: ${#FAILS[@]} problem(s): ${FAILS[0]}. Run 'bash scripts/doctor.sh' for all."
  elif [ $LIVE -eq 1 ]; then
    extra=""; [ ${#NOTES[@]} -gt 0 ] && extra=" Note: ${NOTES[0]}."
    echo "SketchUp kit: ready. SketchUp $YEAR is open, Plomada $VERSION is listening.$extra"
  else
    echo "SketchUp kit: installed. ${NOTES[0]:-}."
  fi
  exit 0
fi

echo
if [ ${#FAILS[@]} -eq 0 ]; then echo "All required checks pass."; exit 0; fi
echo "${#FAILS[@]} check(s) failed. Fix: bash scripts/install.sh (macOS) or scripts\\install.ps1 (Windows), then restart SketchUp and Claude Code."
exit 1
