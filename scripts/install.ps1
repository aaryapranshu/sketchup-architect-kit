<#
.SYNOPSIS
  Installs (or repairs) the SketchUp Architect Kit on Windows.

.DESCRIPTION
  Runs Plomada's own Windows installer from the vendored copy in plomada\ (it copies the
  extension into SketchUp's Plugins folder, runs uv sync, and registers the bridge with
  Claude Code and Claude Desktop as "sketchup"), then installs Plomada's agent skill to
  %USERPROFILE%\.claude\skills\plomada and writes studio\install.json.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -SketchUpYear 2025
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Check
#>
param(
    [string]$SketchUpYear = "",
    [switch]$Check
)

$ErrorActionPreference = "Stop"
$Kit = Split-Path -Parent $PSScriptRoot
$Plomada = Join-Path $Kit "plomada"

function Ok($t)   { Write-Host "  OK  $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  !   $t" -ForegroundColor Yellow }
function Bad($t)  { Write-Host "  X   $t" -ForegroundColor Red }

Write-Host "`n[0] Preflight" -ForegroundColor Cyan
$fail = $false

if (-not $SketchUpYear) {
    $found = Get-ChildItem "C:\Program Files\SketchUp" -Directory -Filter "SketchUp 20*" -ErrorAction SilentlyContinue |
        Sort-Object Name | Select-Object -Last 1
    if ($found) { $SketchUpYear = ($found.Name -replace '\D', '') }
}
if (-not $SketchUpYear) {
    Bad "SketchUp isn't installed under C:\Program Files\SketchUp. Install SketchUp Pro 2025 or 2026 (the trial works), open it once, then run this again."
    $fail = $true
} else {
    Ok "SketchUp $SketchUpYear"
    if ([int]$SketchUpYear -lt 2024) { Bad "SketchUp $SketchUpYear is too old: Plomada needs 2024 or newer."; $fail = $true }
}

if (Get-Command uv -ErrorAction SilentlyContinue) { Ok "uv $((uv --version).Split(' ')[1])" }
else {
    Bad "uv isn't installed. Run:  powershell -ExecutionPolicy ByPass -c `"irm https://astral.sh/uv/install.ps1 | iex`"  then open a new terminal and run this again."
    $fail = $true
}
if (Get-Command claude -ErrorAction SilentlyContinue) { Ok "claude CLI" }
else { Bad "The claude CLI isn't on PATH. Install Claude Code first."; $fail = $true }

if (Test-Path "C:\Program Files\ODA") { Ok "ODA File Converter found: DWG files open directly" }
else { Warn "No ODA File Converter: give Claude DXF files (AutoCAD: Save As > DXF), or install the free ODA File Converter to read DWG directly." }

if ($Check) {
    if ($fail) { Write-Host "`nFix the X items above, then run this again."; exit 1 }
    Write-Host "`nPreflight passed. Run: powershell -ExecutionPolicy Bypass -File scripts\install.ps1"; exit 0
}
if ($fail) { Write-Host "`nFix the X items above, then run this again."; exit 1 }

Write-Host "`n[1-4] Plomada's installer (extension, bridge, Claude Code + Claude Desktop)" -ForegroundColor Cyan
& powershell -ExecutionPolicy Bypass -File (Join-Path $Plomada "scripts\install.ps1") -SketchUpYear $SketchUpYear
if ($LASTEXITCODE -ne 0) { throw "Plomada's installer failed (exit $LASTEXITCODE)" }

Write-Host "`n[5] Plomada's agent skill" -ForegroundColor Cyan
$Skills = Join-Path $env:USERPROFILE ".claude\skills"
New-Item -ItemType Directory -Force $Skills | Out-Null
$Target = Join-Path $Skills "plomada"
if (Test-Path $Target) { Remove-Item -Recurse -Force $Target }
Copy-Item (Join-Path $Plomada "skill") $Target -Recurse
Ok "installed to $Target"

Write-Host "`n[6] Record the install" -ForegroundColor Cyan
$Version = (Select-String -Path (Join-Path $Plomada "extension\plomada\version.rb") -Pattern "VERSION = '(.+)'").Matches[0].Groups[1].Value
$record = [ordered]@{
    kit = $Kit; plomada = $Plomada; plomada_version = $Version; sketchup_year = $SketchUpYear
    plugins = (Join-Path $env:APPDATA "SketchUp\SketchUp $SketchUpYear\SketchUp\Plugins")
    mcp_command = (Join-Path $Plomada ".venv\Scripts\plomada-mcp.exe")
    oda = ""; installed_at = (Get-Date -Format s)
}
$record | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $Kit "studio\install.json")
Ok "studio\install.json"

Write-Host @"

Installed. Three restarts, then you're in:
  1. SketchUp: close it completely and open it again. Extensions > Plomada should be there.
  2. Claude Code: quit it and start it again in this folder ($Kit).
  3. Type: onboard   (it picks up where it stopped)
"@ -ForegroundColor Green
