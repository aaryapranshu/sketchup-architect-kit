<#
.SYNOPSIS
  Installs (or repairs) the SketchUp Architect Kit on Windows.

.DESCRIPTION
  0. Checks the machine: SketchUp Pro, uv, the claude CLI, Git Bash, disk space.
  1. Copies Plomada's extension (vendored in plomada\) into SketchUp's Plugins folder.
  2. Builds Plomada's Python bridge (uv sync).
  3. Registers the bridge with Claude Code as the MCP server "sketchup" (user scope).
  4. Installs Plomada's agent skill to %USERPROFILE%\.claude\skills\plomada.
  5. Writes studio\install.json.
  Safe to run again: each step replaces what it installed before.
  Self-contained on purpose: it doesn't call Plomada's own install.ps1, which stops under
  Windows PowerShell 5.1 when 'claude mcp remove' prints to stderr on a fresh machine.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Check
  powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -SketchUpYear 2025
#>
param(
    [string]$SketchUpYear = "",
    [switch]$Check
)

$ErrorActionPreference = "Stop"
$Kit = Split-Path -Parent $PSScriptRoot
$Plomada = Join-Path $Kit "plomada"
$UvPin = "0.11.25"

function Ok($t)   { Write-Host "  OK  $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  !   $t" -ForegroundColor Yellow }
function Bad($t)  { Write-Host "  X   $t" -ForegroundColor Red }
function Step($n, $t) { Write-Host "`n[$n] $t" -ForegroundColor Cyan }

# Native commands write progress and errors to stderr; under 5.1 with "Stop" that would abort us.
function Invoke-Native([scriptblock]$Block) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try { & $Block } finally { $ErrorActionPreference = $old }
}

function Find-Exe($name, [string[]]$extra) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in $extra) { if ($p -and (Test-Path $p)) { return $p } }
    return $null
}

$Version = (Select-String -Path (Join-Path $Plomada "extension\plomada\version.rb") -Pattern "VERSION = '(.+)'").Matches[0].Groups[1].Value
$fail = $false

# ------------------------------------------------------------------ 0. preflight
Step 0 "Preflight"
$freeGb = [math]::Round((Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))).Free / 1GB, 1)
if ($freeGb -lt 0.5) { Bad "Only $freeGb GB free. The bridge needs about 0.5 GB. Free some space first."; $fail = $true }
elseif ($freeGb -lt 3) { Warn "$freeGb GB free. Enough for the kit; scene images and exports need more." }
else { Ok "$freeGb GB free" }

if (-not $SketchUpYear) {
    $found = Get-ChildItem "C:\Program Files\SketchUp" -Directory -Filter "SketchUp 20*" -ErrorAction SilentlyContinue |
        Sort-Object Name | Select-Object -Last 1
    if ($found) { $SketchUpYear = ($found.Name -replace '\D', '') }
}
$Support = Join-Path $env:APPDATA "SketchUp\SketchUp $SketchUpYear"
$Plugins = Join-Path $Support "SketchUp\Plugins"
if (-not $SketchUpYear) {
    Bad "SketchUp isn't installed under C:\Program Files\SketchUp. Install SketchUp Pro 2025 or 2026 (the trial works), open it once, then run this again."
    $fail = $true
} else {
    Ok "SketchUp $SketchUpYear"
    if ([int]$SketchUpYear -lt 2024) { Bad "SketchUp $SketchUpYear is too old: Plomada needs 2024 or newer (tested on 2025 and 2026)."; $fail = $true }
    elseif ([int]$SketchUpYear -eq 2024) { Warn "SketchUp 2024 is supported by feature detection but untested. 2025 or 2026 is safer." }
    if (Test-Path $Support) { Ok "SketchUp $SketchUpYear has been opened before" }
    else { Bad "SketchUp $SketchUpYear has never been opened. Open it once, sign in with the Pro licence, close it, then run this again."; $fail = $true }
    if (Get-Process SketchUp -ErrorAction SilentlyContinue) { Warn "SketchUp is open. Close it and reopen it after the install so it loads the extension." }
    foreach ($other in "sketchup_mcp_server.rb", "su_mcp.rb", "sketchup_mcp.rb") {
        if (Test-Path (Join-Path $Plugins $other)) { Warn "Another SketchUp MCP plugin is installed ($other). It can stay; Claude will use Plomada as 'sketchup'." }
    }
}

$Uv = Find-Exe "uv" @("$env:USERPROFILE\.local\bin\uv.exe", "$env:USERPROFILE\.cargo\bin\uv.exe")
if ($Uv) { Ok "uv at $Uv" }
else { Bad "uv isn't installed. Run:  powershell -ExecutionPolicy ByPass -c `"irm https://astral.sh/uv/install.ps1 | iex`"  then run this again."; $fail = $true }

$Claude = Find-Exe "claude" @("$env:USERPROFILE\.local\bin\claude.exe")
if ($Claude) { Ok "claude CLI at $Claude" }
else { Bad "The claude CLI isn't installed. Run:  irm https://claude.ai/install.ps1 | iex  then run this again."; $fail = $true }

# Git Bash specifically: C:\Windows\System32\bash.exe is WSL's launcher, which Claude Code can't use.
$Bash = $null
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
$candidates = @("C:\Program Files\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe")
if ($gitCmd) { $candidates += (Join-Path (Split-Path (Split-Path $gitCmd.Source)) "bin\bash.exe") }
foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { $Bash = $c; break } }
if ($Bash) { Ok "Git Bash at $Bash" }
else { Warn "Git for Windows (Git Bash) wasn't found. Claude Code and the kit's health check use it: winget install --id Git.Git -e" }

$Oda = Get-ChildItem "C:\Program Files\ODA" -Directory -Filter "ODAFileConverter*" -ErrorAction SilentlyContinue | Select-Object -Last 1
if ($Oda) { Ok "ODA File Converter found: DWG files open directly" }
else { Warn "No ODA File Converter: give Claude DXF files (AutoCAD: Save As > DXF), or install the free ODA File Converter to read DWG directly." }

if ($Check -or $fail) {
    if ($fail) { Write-Host "`nFix the X items above, then run this again."; exit 1 }
    Write-Host "`nPreflight passed. Run: powershell -ExecutionPolicy Bypass -File scripts\install.ps1"; exit 0
}

# ------------------------------------------------------------------ 1. extension
Step 1 "SketchUp extension (Plomada $Version)"
New-Item -ItemType Directory -Force $Plugins | Out-Null
$Target = Join-Path $Plugins "plomada"
if (Test-Path $Target) { Remove-Item -Recurse -Force $Target }
Copy-Item (Join-Path $Plomada "extension\plomada.rb") $Plugins -Force
Copy-Item (Join-Path $Plomada "extension\plomada") $Plugins -Recurse -Force
Ok "copied plomada.rb and plomada\ to $Plugins"

# ------------------------------------------------------------------ 2. bridge
Step 2 "Python bridge (uv sync; downloads Python packages the first time)"
$Exe = Join-Path $Plomada ".venv\Scripts\plomada-mcp.exe"
Push-Location $Plomada
try {
    Invoke-Native { & $Uv tool run --from "uv==$UvPin" uv sync --quiet }
    if ($LASTEXITCODE -ne 0) {
        Warn "the pinned uv $UvPin failed; trying the installed uv"
        Invoke-Native { & $Uv sync --quiet }
        if ($LASTEXITCODE -ne 0) { throw "uv sync failed (exit $LASTEXITCODE)" }
    }
} finally { Pop-Location }
if (-not (Test-Path $Exe)) { throw "uv sync did not produce $Exe" }
Ok "bridge: $Exe"

# ------------------------------------------------------------------ 3. Claude Code
Step 3 "Register with Claude Code (MCP server 'sketchup', user scope)"
# Plomada finds the ODA converter under C:\Program Files\ODA by itself, so no env var is needed here.
Invoke-Native { & $Claude mcp remove sketchup -s user *> $null }
Invoke-Native { & $Claude mcp add -s user sketchup -- $Exe }
if ($LASTEXITCODE -ne 0) { throw "claude mcp add failed (exit $LASTEXITCODE)" }
Ok "registered: $Exe"

# ------------------------------------------------------------------ 4. skill
Step 4 "Plomada's agent skill"
$Skills = Join-Path $env:USERPROFILE ".claude\skills"
New-Item -ItemType Directory -Force $Skills | Out-Null
$SkillTarget = Join-Path $Skills "plomada"
if (Test-Path $SkillTarget) { Remove-Item -Recurse -Force $SkillTarget }
Copy-Item (Join-Path $Plomada "skill") $SkillTarget -Recurse
Ok "installed to $SkillTarget"

# ------------------------------------------------------------------ 5. record
Step 5 "Record the install"
$record = [ordered]@{
    kit = $Kit; plomada = $Plomada; plomada_version = $Version; sketchup_year = $SketchUpYear
    plugins = $Plugins; mcp_command = $Exe; oda = $(if ($Oda) { $Oda.FullName } else { "" })
    installed_at = (Get-Date -Format s)
}
$json = $record | ConvertTo-Json
[System.IO.File]::WriteAllText((Join-Path $Kit "studio\install.json"), $json + "`n")
Ok "studio\install.json"

if ($env:SAK_FROM_BOOTSTRAP -eq '1') { exit 0 }
Write-Host @"

Installed. Next:
  1. Open SketchUp (close and reopen it if it was open). Extensions > Plomada should be there.
  2. Start Claude in this folder: $Kit
     (Claude desktop app: Code tab > choose this folder. Or a terminal: cd "$Kit" ; claude)
     If Claude was already running, restart it so it loads the 'sketchup' tools.
  3. Type: onboard
"@ -ForegroundColor Green
