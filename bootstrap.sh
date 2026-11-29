#!/usr/bin/env bash
# SketchUp Architect Kit - one-command setup for macOS.
#
# Paste this into Terminal (Applications > Utilities > Terminal):
#
#   curl -fsSL https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.sh | bash
#
# It installs whatever is missing (uv, Claude Code), puts the kit in ~/sketchup-architect-kit, and
# runs its installer. Safe to run again: it updates the kit and repairs the install.
# SketchUp Pro must already be installed and opened once.
set -euo pipefail

REPO="https://github.com/aaryapranshu/sketchup-architect-kit"
KIT="$HOME/sketchup-architect-kit"
export PATH="$HOME/.local/bin:$PATH"

say()  { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
stop() { printf '\n\033[31m%s\nThen paste the same command again.\033[0m\n' "$*"; exit 1; }

[ "$(uname -s)" = Darwin ] || stop "This is the macOS setup. On Windows, use bootstrap.ps1 (see the README)."
printf '\033[1;32mSketchUp Architect Kit setup\033[0m\n'

say "SketchUp"
SU="$(ls -d /Applications/SketchUp\ 20[0-9][0-9] 2>/dev/null | sort | tail -1 || true)"
[ -n "$SU" ] || stop "SketchUp Pro is not installed. Install SketchUp Pro 2025 or 2026 (the free trial works), open it once and sign in."
echo "Found ${SU#/Applications/}"

say "uv (runs the Python part of Plomada)"
if ! command -v uv >/dev/null 2>&1; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
  command -v uv >/dev/null 2>&1 || stop "uv did not install. Check the internet connection."
fi
uv --version

say "Claude Code"
if ! command -v claude >/dev/null 2>&1; then
  curl -fsSL https://claude.ai/install.sh | bash
  command -v claude >/dev/null 2>&1 || stop "Claude Code did not install. Check the internet connection."
fi
# The Claude Code installer doesn't add itself to PATH; do it so 'claude' works in every new window.
RC="$HOME/.zshrc"; [ "${SHELL##*/}" = bash ] && RC="$HOME/.bash_profile"
if ! grep -qs 'HOME/.local/bin' "$RC"; then
  printf '\n# Claude Code and uv\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$RC"
  echo "Added ~/.local/bin to your PATH in $RC"
fi
echo "claude $(claude --version)"

say "The kit"
if [ -d "$KIT/.git" ]; then
  git -C "$KIT" pull --ff-only
elif xcode-select -p >/dev/null 2>&1; then
  git clone --depth 1 "$REPO.git" "$KIT"
else
  # No developer tools (git) on this Mac: download the kit as an archive instead.
  mkdir -p "$KIT"
  curl -fsSL "$REPO/archive/refs/heads/main.tar.gz" | tar -xz --strip-components 1 -C "$KIT"
fi
[ -f "$KIT/scripts/install.sh" ] || stop "Could not download the kit to $KIT."
echo "Kit at $KIT"

say "Installing Plomada into SketchUp and connecting it to Claude"
SAK_FROM_BOOTSTRAP=1 bash "$KIT/scripts/install.sh" || stop "The installer stopped. Fix what it says above."

printf '%s' "$KIT" | pbcopy 2>/dev/null || true
cat <<EOF

Installed. Next steps:

  1. Open SketchUp. If it was open, quit it (Cmd+Q) and open it again.
     If SketchUp asks whether to load an extension it can't identify, allow Plomada.
  2. Once SketchUp is open, check the connection (prints WORKING, or what to fix):
       $KIT/scripts/check
  3. Start working in a NEW Claude chat in the kit folder: $KIT (copied to your clipboard).
     Claude desktop app: Code > Local > choose that folder (Cmd+Shift+G, then paste).
     Terminal: cd ~/sketchup-architect-kit && claude
     The SketchUp tools load in new chats. Type "onboard" there any time to recheck.

You need a paid Claude plan (Pro, Max, Team or Enterprise). The free plan doesn't include Claude Code.
EOF
