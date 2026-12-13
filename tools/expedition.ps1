# Capture an isolated playthrough. The shot list is JSON, frames are written next to it.
param([Parameter(Mandatory)][string]$Plan, [string]$Resolution = '1280x720',
      [int]$Fps = 30, [string]$Godot, [int]$TimeoutSeconds = 1800)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$project = Split-Path -Parent $PSScriptRoot
$envs = @{
    OW_ISOLATED = '1'
    OW_RESOLUTION = $Resolution
    OW_SAVE_PATH = Join-Path ([IO.Path]::GetTempPath()) ("ow-play-" + [guid]::NewGuid() + ".json")
    OW_EXPEDITION = (Resolve-Path -LiteralPath $Plan).Path
    OW_SELFTEST = ''
    OW_CAPTURE = ''
    OW_BENCHMARK = ''
}
try {
    Invoke-OceanGodot -Godot $Godot -Project $project -Environment $envs -TimeoutSeconds $TimeoutSeconds `
        -Arguments @('--resolution', $Resolution, '--borderless', '--fixed-fps', "$Fps")
} finally {
    foreach ($suffix in @('', '.tmp', '.bak')) {
        Remove-Item -LiteralPath ($envs.OW_SAVE_PATH + $suffix) -ErrorAction SilentlyContinue
    }
}
