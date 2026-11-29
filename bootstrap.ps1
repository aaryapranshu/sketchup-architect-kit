# SketchUp Architect Kit - one-command setup for Windows.
#
# Paste this into PowerShell (Start menu > "PowerShell"; no need to run as administrator):
#
#   irm https://raw.githubusercontent.com/aaryapranshu/sketchup-architect-kit/main/bootstrap.ps1 | iex
#
# It installs whatever is missing (Git for Windows, uv, Claude Code), puts the kit in
# %USERPROFILE%\sketchup-architect-kit, and runs its installer. Safe to run again: it updates
# the kit and repairs the install. SketchUp Pro must already be installed and opened once.

& {
    $ErrorActionPreference = 'Stop'
    $Repo = 'https://github.com/aaryapranshu/sketchup-architect-kit.git'
    $Kit = Join-Path $env:USERPROFILE 'sketchup-architect-kit'
    $LocalBin = Join-Path $env:USERPROFILE '.local\bin'

    function Say($t)  { Write-Host "`n== $t" -ForegroundColor Cyan }
    function Stop-Here($t) { Write-Host "`n$t" -ForegroundColor Red; Write-Host 'Then paste the same command again.' -ForegroundColor Red }
    function Has($n)  { [bool](Get-Command $n -ErrorAction SilentlyContinue) }
    function Refresh-Path {
        $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        $user = [Environment]::GetEnvironmentVariable('Path', 'User')
        $env:Path = "$machine;$user;$LocalBin"
    }
    # Run installers that write to stderr without aborting this script.
    function Native([scriptblock]$Block) {
        $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        try { & $Block } finally { $ErrorActionPreference = $old }
    }

    Write-Host 'SketchUp Architect Kit setup' -ForegroundColor Green

    Say 'SketchUp'
    $su = Get-ChildItem 'C:\Program Files\SketchUp' -Directory -Filter 'SketchUp 20*' -ErrorAction SilentlyContinue |
        Sort-Object Name | Select-Object -Last 1
    if (-not $su) { Stop-Here 'SketchUp Pro is not installed. Install SketchUp Pro 2025 or 2026 (the free trial works), open it once and sign in.'; return }
    Write-Host "Found $($su.Name)"

    Say 'Git for Windows'
    Refresh-Path
    if (-not (Has git)) {
        if (Has winget) {
            Write-Host 'Installing Git (Windows may ask for permission)...'
            Native { winget install --id Git.Git -e --source winget --accept-source-agreements --accept-package-agreements --silent }
            Refresh-Path
        }
        if (-not (Has git)) { Stop-Here 'Could not install Git automatically. Install it from https://git-scm.com/download/win with all the default options.'; return }
    }
    Write-Host (git --version)

    Say 'uv (runs the Python part of Plomada)'
    if (-not (Has uv)) {
        Native { Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression }
        Refresh-Path
        if (-not (Has uv)) { Stop-Here 'uv did not install. Check the internet connection.'; return }
    }
    Write-Host (uv --version)

    Say 'Claude Code'
    if (-not (Has claude)) {
        Native { Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression }
        Refresh-Path
        if (-not (Has claude)) { Stop-Here 'Claude Code did not install. Check the internet connection.'; return }
    }
    # The Claude Code installer doesn't add itself to PATH; do it so 'claude' works in every new window.
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    if (($userPath -split ';') -notcontains $LocalBin) {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $LocalBin).TrimStart(';'), 'User')
        Write-Host "Added $LocalBin to your PATH"
    }
    Write-Host "claude $(claude --version)"

    Say 'The kit'
    if (Test-Path (Join-Path $Kit '.git')) {
        Native { git -C $Kit pull --ff-only }
    } else {
        Native { git clone --depth 1 $Repo $Kit }
    }
    if (-not (Test-Path (Join-Path $Kit 'scripts\install.ps1'))) { Stop-Here "Could not download the kit to $Kit."; return }
    Write-Host "Kit at $Kit"

    Say 'Installing Plomada into SketchUp and connecting it to Claude'
    $env:SAK_FROM_BOOTSTRAP = '1'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Kit 'scripts\install.ps1')
    Remove-Item Env:SAK_FROM_BOOTSTRAP -ErrorAction SilentlyContinue
    if ($LASTEXITCODE -ne 0) { Stop-Here 'The installer stopped. Fix what it says above.'; return }

    try { Set-Clipboard -Value $Kit } catch { }
    Write-Host @"

All set. The kit folder ($Kit) is copied to your clipboard.

  1. Open SketchUp. If it was open, close it and open it again.
     The menu Extensions > Plomada should be there.
  2. Open the Claude desktop app > Code > Local, and choose the folder above
     (paste it from the clipboard). No desktop app? Download it from claude.ai/download,
     or open a new PowerShell window and run:  cd "$Kit"; claude
  3. Type:  onboard

You need a paid Claude plan (Pro, Max, Team or Enterprise). The free plan doesn't include Claude Code.
"@ -ForegroundColor Green
}
