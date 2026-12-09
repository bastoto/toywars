# Online test of the household objects: a listen-server host window (kitchen, objects on) and a client
# window. The client opens the fridge through a server-validated request, the host turns the tap on;
# both screenshot what they see. Port 24708 (interact lane). Both runs go through shot.ps1 (RAM watchdog,
# game-slot limiter).
#   powershell -File tools/nettest_interact.ps1 [-Port 24708]
param([int]$Port = 24708)
$shot = Join-Path $PSScriptRoot "shot.ps1"
$hostRun = Start-Process powershell -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$shot`"", "-Scenario", "ixhost", "-Timeout", "100", "-Extra", "--port=$Port") -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $env:TEMP "ixhost_run.txt")
Start-Sleep -Seconds 8
try {
    & $shot -Scenario ixclient -Timeout 80 -Extra "--port=$Port,--delay=2"
} finally {
    $hostRun.WaitForExit(120000) | Out-Null
    "--- host"
    Get-Content (Join-Path (Split-Path -Parent $PSScriptRoot) "shots\ixhost\stdout.txt") -ErrorAction SilentlyContinue | Where-Object { $_ -match 'PASS|FAIL|interacted|ERROR|SCRIPT|host done' } | Select-Object -First 30
}
