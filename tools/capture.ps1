# OceanWorld — capture a screenshot from the running game.
#
# Renders one frame with the real GPU, saves a PNG and exits. Used to produce the
# milestone screenshots recorded in docs/PROGRESS.md.
#
# Usage:
#   pwsh -NoProfile -File tools\capture.ps1 -Out docs\shots\m1_surface.png
#   pwsh -NoProfile -File tools\capture.ps1 -Out docs\shots\m1_under.png -Spawn "0,-12,0" -Hold

param(
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$Spawn = "",
    [string]$Delay = "4",
    [switch]$Hold,
    [switch]$HideHud,
    [string]$Pitch = "",
    [string]$Yaw = "",
    [string]$Open = "",
    [string]$Discover = "",
    [string]$Resolution = "1600x900",
    [int]$TimeoutSeconds = 120,
    [string]$Project = (Split-Path -Parent $PSScriptRoot),
    [string]$Godot
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$common = @{
    Project = $Project
    Godot = $Godot
    Arguments = @('--resolution', $Resolution)
    TimeoutSeconds = $TimeoutSeconds
}
$resolved = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $Project $Out }
$resolved = [IO.Path]::GetFullPath($resolved)
$dir = Split-Path -Parent $resolved
[IO.Directory]::CreateDirectory($dir) | Out-Null
# Publish only after the engine confirms a successful write, preserving any old shot.
$pending = Join-Path $dir ("ow-" + [guid]::NewGuid() + ".png")
$run = @{
    OW_CAPTURE = $pending; OW_CAPTURE_DELAY = $Delay; OW_SPAWN = $Spawn
    OW_HIDE_HUD = [int]$HideHud.IsPresent
    OW_HOLD = [int]$Hold.IsPresent; OW_PITCH = $Pitch; OW_YAW = $Yaw
    OW_OPEN = $Open; OW_DISCOVER = $Discover; OW_SELFTEST = ''; OW_BENCHMARK = ''
}
# Previewing a populated codex must not unlock entries in the player's save.
$scratchSave = $null
if ($Discover -and -not $env:OW_SAVE_PATH) {
    $scratchSave = Join-Path ([IO.Path]::GetTempPath()) ("ow-discover-" + [guid]::NewGuid() + ".json")
    $run.OW_SAVE_PATH = $scratchSave
}
try {
    $log = Invoke-OceanGodot @common -Environment $run
    if ($log -notmatch '(?m)^CAPTURE_SAVED ' -or (Get-Item -LiteralPath $pending).Length -eq 0) {
        throw "Capture failed. `n$log"
    }
    [IO.File]::Copy($pending, $resolved, $true)
    Write-Output "OK $resolved bytes=$((Get-Item -LiteralPath $resolved).Length)"
} finally {
    Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue
    if ($scratchSave) {
        foreach ($suffix in '', '.bak', '.tmp', '.corrupt', '.bak.tmp') {
            Remove-Item -LiteralPath ($scratchSave + $suffix) -Force -ErrorAction SilentlyContinue
        }
    }
}
