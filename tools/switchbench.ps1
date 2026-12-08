# Switch 1 benchmark matrix: runs sc_switchbench for each profile / player count / resolution and
# collects the "SWITCHBENCH SUMMARY" lines (see docs/PERFORMANCE.md, section "Switch 1").
#   powershell -File tools/switchbench.ps1 -Tag after                    all 8 configs, 1 run each
#   powershell -File tools/switchbench.ps1 -Tag after -Repeats 3 -Configs low_1p_720,low_4p_720
# Results: shots/sb_<tag>_results.txt (one SUMMARY line per run, prefixed with the config name).
# Every run goes through tools/shot.ps1 (RAM watchdog, shared game-slot limit), one game at a time.
param(
    [string]$Tag = "run",
    [int]$Repeats = 1,
    [string[]]$Configs = @("low_1p_720", "low_1p_540", "low_4p_720", "low_4p_540", "high_1p_720", "high_1p_540", "high_4p_720", "high_4p_540"),
    [int]$Timeout = 150,
    [string]$Extra = ""
)
$root = Split-Path -Parent $PSScriptRoot
$Configs = @($Configs | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$results = Join-Path $root ("shots\sb_" + $Tag + "_results.txt")
New-Item -ItemType Directory -Force (Split-Path $results) | Out-Null
foreach ($r in 1..$Repeats) {
    foreach ($c in $Configs) {
        $parts = $c -split '_'
        $low = $parts[0] -eq "low"
        $players = [int]($parts[1] -replace 'p', '')
        $res = if ($parts[2] -eq "540") { "960x540" } else { "1280x720" }
        $name = "sb_" + $Tag + "_" + $c + "_r" + $r
        $ex = "--players=$players"
        if ($r -gt 1) { $ex += ",--noshots" }
        if ($Extra) { $ex += "," + $Extra }
        $shotArgs = @{ Scenario = "switchbench"; Timeout = $Timeout; Resolution = $res; OutName = $name; Extra = $ex }
        if ($low) { $shotArgs["Low"] = $true }
        $out = & (Join-Path $PSScriptRoot "shot.ps1") @shotArgs
        $exit = ($out | Where-Object { $_ -match '^EXIT:' }) -join ' '
        $log = Join-Path $root ("shots\" + $name + "\log_switchbench.txt")
        $sum = if (Test-Path $log) { Get-Content $log | Where-Object { $_ -match 'SWITCHBENCH SUMMARY' } } else { "" }
        $err = @(Get-Content (Join-Path $root ("shots\" + $name + "\stdout.txt")), (Join-Path $root ("shots\" + $name + "\stderr.txt")) -ErrorAction SilentlyContinue | Where-Object { $_ -match 'SCRIPT ERROR' }).Count
        $line = "$c r$r | $sum | script_errors=$err | $exit"
        $line
        Add-Content $results $line
    }
}
"results: $results"
