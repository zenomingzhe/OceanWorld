# OceanWorld — GPU frame time and FPS benchmark
#
# Runs the real game on the GPU for N seconds and reports average/minimum FPS plus
# how many MultiMesh creature instances were visible. Used for the ≥50 fps
# acceptance check at 1080p.
#
# Usage:
#   pwsh -NoProfile -File tools\benchmark.ps1
#   pwsh -NoProfile -File tools\benchmark.ps1 -Stress -Seconds 12
#   pwsh -NoProfile -File tools\benchmark.ps1 -Route -Seconds 60 -Isolated
#   pwsh -NoProfile -File tools\benchmark.ps1 -Seconds 10 -Spawn "0,2.6,0"
#   pwsh -NoProfile -File tools\benchmark.ps1 -Hold          # frozen player (docs shots)
#
# NOTE (QA): this script used to force OW_HOLD=1 on *every* run, so every recorded
# number came from a frozen player that never moved and never entered the water.
# A normal run now lets player physics run (the player falls in and settles into its
# buoyant surface idle); -Stress and -Hold still freeze the player so the storm /
# surface view stays deterministic.

param(
    [int]$Seconds = 12,
    [switch]$Stress,
    [switch]$Hold,
    [switch]$Route,
    [switch]$Isolated,
    [string]$Spawn = "0,-9,0",
    [string]$Resolution = "1920x1080",
    [int]$TimeoutSeconds = 180,
    [string]$Project = (Split-Path -Parent $PSScriptRoot),
    [string]$Godot
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$common = @{
    Project = $Project
    Godot = $Godot
    Arguments = @('--resolution', $Resolution, '--borderless')
    TimeoutSeconds = $TimeoutSeconds
}
if ($Route -and $Stress) { throw "Use -Route and -Stress in separate runs." }
if ($Route -and $Seconds -lt 36) { $Seconds = 36 }
$holdPlayer = $Stress -or $Hold -or $Route
$run = @{
    OW_BENCHMARK = $Seconds; OW_RESOLUTION = $Resolution; OW_CAPTURE_DELAY = '4'; OW_SPAWN = $Spawn
    OW_HOLD = [int]$holdPlayer; OW_STRESS = [int]$Stress.IsPresent; OW_ROUTE = [int]$Route.IsPresent
    OW_SELFTEST = ''; OW_CAPTURE = ''; OW_OPEN = ''
}
if ($Isolated) { $run.OW_ISOLATED = '1' }
Write-Output "BENCHMARK_CONFIG spawn=$Spawn hold=$holdPlayer stress=$Stress route=$Route resolution=$Resolution isolated=$Isolated"
$log = Invoke-OceanGodot @common -Environment $run
if ($log -notmatch '(?m)^BENCHMARK seconds=' -or $log -notmatch '(?m)^BENCHMARK_DONE') {
    throw "Benchmark did not finish. `n$log"
}
$log -split '\r?\n' | Where-Object { $_ -match '^BENCHMARK|Using Device #|^PROFILE ' }
