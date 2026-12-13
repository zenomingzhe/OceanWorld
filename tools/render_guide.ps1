# Recreate the codex artwork with the real scene shaders and an isolated save.
# Run after importing the .glb assets. Reimport the PNGs afterwards.
param([string[]]$Sites, [switch]$SkipSpecies, [string]$Godot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$root = Split-Path -Parent $PSScriptRoot
$views = [ordered]@{
    coral_reef        = @("0,-11,0",       -12, 0)
    seagrass_meadow    = @("358,-4,0",       -9, 0)
    rocky_reef         = @("-358,-9,0",     -17, 0)
    sponge_garden      = @("-358,-19,260",  -11, 0)
    kelp_forest        = @("0,-11,358",      -1, 0)
    sandy_flat         = @("0,-28,-430",    -17, 0)
    deep_sea           = @("0,-64,215",     -14, 0)
    crescent_reef      = @("-680,-3,430",   -22, 0)
    caldera_isle       = @("-682,52,-264", -27, 0)
    tidal_isle         = @("717,3,93",      -5, 0)
    sunring_atoll      = @("443,49,658",   -34, 0)
    lighthouse_island  = @("466,4,-437",     -4, 0)
}
if (-not $SkipSpecies) {
    Invoke-OceanGodot -Project $root -Godot $Godot -TimeoutSeconds 240 -Arguments @("res://scripts/dev/model_sheet.tscn") -Environment @{OW_ISOLATED='1'; OW_THUMBNAILS='1'}
}
# Capture all dive sites with a single world load and consistent light.
$base = Join-Path $root 'exports/qa'
$null = New-Item -ItemType Directory -Force -Path $base
$plan = Join-Path $base 'guide.json'
$rows = foreach ($id in $views.Keys) {
    if ($Sites -and $id -notin @($Sites -split ',')) { continue }
    $pos, $pitch, $yaw = $views[$id]
    $time = switch ($id) {
        lighthouse_island { 6.42 }
        tidal_isle        { 15.8 }
        caldera_isle      { 9.2 }
        default           { 10.9 }
    }
    @{
        from = [double[]]($pos -split ',')
        pitch = $pitch; yaw = $yaw; hour = $time
        weather = 'clear'; settle = 48; save = $id; hud = $false
    }
}
if (-not $rows) { throw "No matching dive site for $Sites" }
$shots = ConvertTo-Json -Depth 5 -InputObject @($rows)
[System.IO.File]::WriteAllText($plan, $shots, [System.Text.UTF8Encoding]::new($false))
& "$PSScriptRoot/expedition.ps1" -Plan $plan -Resolution 768x432 -Godot $Godot
foreach ($row in $rows) {
    $name = $row.save + '.png'
    Copy-Item -LiteralPath (Join-Path $base "guide/$name") -Destination (Join-Path $root "assets/dive_sites/$name")
}
