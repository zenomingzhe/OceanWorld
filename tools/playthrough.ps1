# Play the complete catalogue through the visible Tasks page on an isolated save.
# Unlike the fast completion self-test, the HUD advances the scan at its usual rate.
param(
    [string]$Executable,
    [ValidateRange(1,1012)][int]$Limit = 1012,
    [ValidatePattern('^\d+x\d+$')][string]$Resolution = '1280x720',
    [int]$TimeoutSeconds = 3600
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$repo = Split-Path -Parent $PSScriptRoot
$project = $repo
if ($Executable) {
    $Executable = (Resolve-Path -LiteralPath $Executable).Path
    $project = Split-Path -Parent $Executable
}
$run = Join-Path $repo ("exports/qa/playthrough-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $run -Force
Write-Output "PLAYTHROUGH $run"
$save = Join-Path $run 'progress.json'
$plan = Join-Path $run 'journey.json'
$steps = @(
    @{freeze=$false;settle=10}
    for ($i = 1; $i -le $Limit; $i++) {
        @{tap='T';settle=4}
        @{button='Go_task_complete';settle=8}
        $observe = @{tap='E';settle=40;known=$i}
        if ($i -eq 1 -or ($i % 50) -eq 0 -or $i -eq $Limit) { $observe.save = "entry-$i" }
        $observe
    }
    @{tap='T';settle=8;save='tasks'}
)
$steps | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 -LiteralPath $plan
$play = @{
    OW_ISOLATED='1'; OW_RESOLUTION=$Resolution; OW_EXPEDITION=$plan; OW_SAVE_PATH=$save
    OW_SELFTEST=''; OW_CAPTURE=''; OW_BENCHMARK=''
}
$log = Join-Path $run 'play.log'
try {
    $output = Invoke-OceanGodot -Godot $Executable -Project $project -TimeoutSeconds $TimeoutSeconds -Environment $play `
        -Arguments @('--resolution',$Resolution,'--borderless','--fixed-fps','30')
    $output | Set-Content -LiteralPath $log -Encoding utf8
} catch {
    $_.Exception.Message | Set-Content -LiteralPath $log -Encoding utf8
    $reason = Select-String -LiteralPath $log -Pattern 'TRIP_MISS|TRIP_STOP|ERROR:' | Select-Object -First 2 -ExpandProperty Line
    throw "Game failed. $reason Inspect $log and $save."
}
$state = Get-Content -Raw -LiteralPath $save -Encoding utf8 | ConvertFrom-Json
$found = @($state.discovered.PSObject.Properties)
$done = @($state.completed_tasks.PSObject.Properties).Count
if ($found.Count -ne $Limit -or @($found | Where-Object { $_.Value.scans -ne 1 }).Count -gt 0 -or
    ($Limit -eq 1012 -and $done -ne 18) -or $output -notmatch 'EXPEDITION .* failures=0') {
    throw "Unexpected observations or tasks. Inspect $log and $save."
}
Write-Output "PLAYTHROUGH_PASS entries=$($found.Count) tasks=$done"
