# Run with -Full for gameplay coverage, or -Tests save,quiz from PowerShell.
param(
    [string]$Project = (Split-Path -Parent $PSScriptRoot),
    [string]$Godot,
    [switch]$SkipImport,
    [string[]]$ExtraArgs = @(),
    [int]$TimeoutSeconds = 240,
    [switch]$RenderWeather,
    [switch]$Full,
    [string[]]$Tests = @()
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/godot.ps1"
$common = @{ Godot = (Resolve-OceanGodot $Godot); Project = $Project; TimeoutSeconds = $TimeoutSeconds }
$available = 'hover','cloud','weather','roam','ui','boids','terrain','uv','logic','save','quiz','period','creature','quality','dive','surface','sites','island','ecology','survey','navigation','habits','flora','completion'
if ($Full) { $Tests = $available }
$Tests = @($Tests -split ',' | Where-Object { $_ } | ForEach-Object { $_.Trim().ToLowerInvariant() })
if ($RenderWeather -and 'weather' -notin $Tests) { $Tests += 'weather' }
foreach ($test in $Tests) {
    if ($test -notin $available) { throw "Unknown test '$test'. Available tests: $available" }
}

try {
    if (-not $SkipImport) {
        $null = Invoke-OceanGodot @common -Arguments @('--headless','--import')
        Write-Output '[import] PASS'
    }
    $failed = @()
    foreach ($test in @('boot') + $Tests) {
        $run = @{
            OW_SELFTEST = ''; OW_CAPTURE = ''; OW_BENCHMARK = ''; OW_HOTRELOAD = ''
            OW_SAVE_PATH = (Join-Path ([IO.Path]::GetTempPath()) ("ow-" + [guid]::NewGuid() + ".json"))
            OW_ISOLATED = '1'
        }
        $options = @('--headless')
        if ($test -eq 'weather' -and $RenderWeather) {
            # Include actual rain emission and renderer frame delivery.
            $run.OW_SELFTEST = $test
            $options = @('--resolution','1280x720')
        } elseif ($test -eq 'boot') {
            $options += $ExtraArgs
            if ('--quit-after' -notin $options) { $options += @('--quit-after','5') }
        } else {
            $run.OW_SELFTEST = $test
            $options += @('--fixed-fps','60')
        }
        try {
            $log = Invoke-OceanGodot @common -Arguments $options -Environment $run
            if ($log -notmatch 'OCEANWORLD BOOT OK' -or $log -match 'WARNING: data validation|Using fallback plane') {
                throw "Boot or data validation failed. `n$log"
            }
            if ($test -eq 'boot') {
                Write-Output $log.Trim()
                if ($log -notmatch 'OCEANWORLD WORLD READY') { throw 'World did not finish initializing.' }
            } else {
                $log -split '\r?\n' | Where-Object { $_ -match '^SELFTEST_.*result=' }
                if ($test -eq 'boids' -and $log -notmatch '(?m)^SELFTEST_SEABED .*overlaps=0 result=PASS') {
                    throw "Missing seabed spacing check or overlapping footprints. `n$log"
                }
                $marker = if ($test -eq 'uv') { 'UV_DONE' } else { $test.ToUpperInvariant() }
                if ($log -notmatch "(?m)^SELFTEST_$marker .*result=PASS" -or $log -match 'result=FAIL') {
                    throw "Missing PASS or failed assertion for $test. `n$log"
                }
            }
        } catch {
            if ($test -eq 'boot') { throw }
            $failed += $test
            Write-Output "[$test] $_"
        } finally {
            foreach ($suffix in '', '.bak', '.tmp', '.corrupt', '.bak.tmp') {
                Remove-Item -LiteralPath ($run.OW_SAVE_PATH + $suffix) -Force -ErrorAction SilentlyContinue
            }
        }
    }
    if ($failed.Count) { throw "Failed checks: $failed" }
    Write-Output 'SELFCHECK PASS'
} catch {
    Write-Output "SELFCHECK FAIL - $_"
    exit 1
}
