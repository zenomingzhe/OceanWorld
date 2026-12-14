# Build a standalone Windows x64 game using matching Godot export templates.
param([string]$Godot, [switch]$SkipImport, [int]$TimeoutSeconds = 600)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$root = Split-Path -Parent $PSScriptRoot
$exe = Resolve-OceanGodot $Godot
$engine = Split-Path -Parent $exe
foreach ($notice in @('LICENSE.txt', 'COPYRIGHT.txt')) {
    if (-not (Test-Path -LiteralPath (Join-Path $engine $notice))) {
        throw "Put Godot's $notice next to the Godot executable before packaging."
    }
}
$export = Join-Path $root 'exports'
# Always use an empty staging folder. Extra files in exports/ are never included.
$stage = Join-Path $export ("Windows-" + [guid]::NewGuid().ToString("N"))
$null = New-Item -ItemType Directory -Path $stage
$common = @{Project=$root;Godot=$exe;Environment=@{OW_ISOLATED='1'};TimeoutSeconds=$TimeoutSeconds}
if (-not $SkipImport) {
    $null = Invoke-OceanGodot @common -Arguments @('--headless','--import')
}
$target = Join-Path $stage 'OceanWorld.exe'
$null = Invoke-OceanGodot @common -Arguments @('--headless','--export-release','Windows',$target)
if (-not (Test-Path -LiteralPath $target) -or -not (Test-Path -LiteralPath (Join-Path $stage 'OceanWorld.pck'))) {
    throw 'The export did not create the expected game files.'
}
foreach ($notice in @('LICENSE.txt', 'COPYRIGHT.txt')) {
    Copy-Item -LiteralPath (Join-Path $engine $notice) -Destination (Join-Path $stage "Godot-$notice")
}
Copy-Item -LiteralPath (Join-Path $root 'CREDITS.md') -Destination $stage
Copy-Item -LiteralPath (Join-Path $root 'docs/QUICKSTART.txt') -Destination $stage
Copy-Item -LiteralPath (Join-Path $root 'README.md') -Destination $stage
Copy-Item -LiteralPath (Join-Path $root 'icon.svg') -Destination $stage
$flora = New-Item -ItemType Directory -Path (Join-Path $stage 'data')
Copy-Item -LiteralPath (Join-Path $root 'data/flora.json') -Destination $flora.FullName
$notes = New-Item -ItemType Directory -Path (Join-Path $stage 'docs')
Copy-Item -LiteralPath (Join-Path $root 'docs/media') -Destination $notes.FullName -Recurse
foreach ($file in @('SOURCES.md','SPECIES_MANIFEST.md','DEEP_SEA.md','OUTER_REEFS.md','DATA_AUDIT.md',
                    'ECOLOGY.md','ASSET_CONTRACT.md','PROJECT.md','PLAYTEST.md','DEVELOPMENT.md','QUICKSTART.txt')) {
    Copy-Item -LiteralPath (Join-Path $root "docs/$file") -Destination $notes.FullName
}
$zip = Join-Path $export 'OceanWorld-Windows-x64.zip'
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Write-Output "EXPORTED $target"
Write-Output "ARCHIVE $zip"
Get-FileHash -Algorithm SHA256 -LiteralPath $zip | Select-Object -ExpandProperty Hash
