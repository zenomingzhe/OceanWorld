# Shared by the launcher and all automated runs. Compatible with Windows PowerShell 5.1.
function Resolve-OceanGodot {
    param([string]$Godot)
    if (-not $Godot) { $Godot = $env:GODOT_BIN }
    if ($Godot) {
        $command = Get-Command -Name $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1
        return $command.Source
    }
    foreach ($name in 'godot4', 'godot', 'godot.windows.opt.tools.64.exe') {
        $command = Get-Command -Name $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { return $command.Source }
    }
    foreach ($steam in 'D:\SteamLibrary', (Join-Path ${env:ProgramFiles(x86)} 'Steam')) {
        $path = Join-Path $steam 'steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
    throw 'Godot 4.8 not found. Set GODOT_BIN to the executable path or pass -Godot.'
}

# Vulkan adapter indices are local to a machine. Never pin other installations
# to this laptop's GPU, or add a graphics device to a headless self-check.
function Get-OceanGpuArguments {
    param([string[]]$Arguments)
    if ('--headless' -in $Arguments -or '--gpu-index' -in $Arguments) { return }
    $index = $env:OW_GPU_INDEX
    $local = Join-Path $PSScriptRoot 'gpu-index.local'
    if (-not $index -and (Test-Path -LiteralPath $local -PathType Leaf)) {
        $index = (Get-Content -LiteralPath $local -Raw).Trim()
    }
    if ($index -match '^[0-9]+$') { '--gpu-index', $index }
}

function Invoke-OceanGodot {
    param(
        [string]$Godot, [string]$Project, [string[]]$Arguments,
        [hashtable]$Environment = @{}, [ValidateRange(1,86400)][int]$TimeoutSeconds = 240
    )
    $start = [System.Diagnostics.ProcessStartInfo]::new()
    $start.FileName = Resolve-OceanGodot $Godot
    $start.WorkingDirectory = (Resolve-Path -LiteralPath $Project -ErrorAction Stop).Path
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $start.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    # The working directory supplies the project path, even when it contains spaces.
    $Arguments = @(Get-OceanGpuArguments -Arguments $Arguments) + $Arguments
    $quoted = foreach ($arg in $Arguments) {
        if ($arg -match '[\s"]') {
            '"' + ($arg -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
        } else { $arg }
    }
    $start.Arguments = $quoted -join ' '
    foreach ($key in $Environment.Keys) {
        $start.EnvironmentVariables[$key] = [string]$Environment[$key]
    }
    $process = [System.Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $process.Kill()
            $process.WaitForExit()
            throw "Godot timed out after $TimeoutSeconds seconds."
        }
        $log = $stdout.Result + [Environment]::NewLine + $stderr.Result
        $log = $log -replace '\x1B\[[0-9;]*m', ''
        if ($process.ExitCode -ne 0 -or $log -match '(?m)^(?:SCRIPT |USER |SHADER )?ERROR:') {
            throw "Godot failure (exit $($process.ExitCode))`n$log"
        }
        return $log
    } finally {
        $process.Dispose()
    }
}
