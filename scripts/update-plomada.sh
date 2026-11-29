#!/usr/bin/env bash
# Replaces the vendored plomada/ with another upstream version.
#   bash scripts/update-plomada.sh v0.7.0      (a tag, branch or commit)
# Keeps plomada/.venv, leaves out upstream's non-MIT images, and prints what changed.
# Then: bash scripts/install.sh (or install.ps1), restart SketchUp and Claude Code, type onboard > repair.
set -euo pipefail
REF="${1:?usage: bash scripts/update-plomada.sh <tag-or-commit>}"
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

git clone --quiet https://github.com/Mats2208/plomada-sketchup-mcp "$TMP/plomada"
git -C "$TMP/plomada" checkout --quiet "$REF"
COMMIT="$(git -C "$TMP/plomada" rev-parse HEAD)"
OLD="$(sed -n "s/.*VERSION = '\(.*\)'.*/\1/p" "$KIT/plomada/extension/plomada/version.rb")"
NEW="$(sed -n "s/.*VERSION = '\(.*\)'.*/\1/p" "$TMP/plomada/extension/plomada/version.rb")"

rsync -a --delete --exclude '.git' --exclude '.venv' --exclude 'docs/img/hotel_*' "$TMP/plomada/" "$KIT/plomada/"

echo "Plomada $OLD -> $NEW ($COMMIT)"
echo "Update THIRD_PARTY.md with the new version and commit, read plomada/CHANGELOG.md for breaking changes,"
echo "then run the installer again."
