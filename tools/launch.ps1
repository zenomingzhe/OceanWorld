param([switch]$Editor, [string]$Godot)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$exe = Resolve-OceanGodot $Godot
$project = Split-Path -Parent $PSScriptRoot
$options = @(Get-OceanGpuArguments)
if ($Editor) { $options += '--editor' }
& $exe --path $project @options
