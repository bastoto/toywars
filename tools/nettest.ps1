# Network test: headless dedicated server (bots) + one client window running the netclient scenario.
#   powershell -File tools/nettest.ps1 [-Mode tdm] [-Bots 6] [-Map kitchen]
#   -ServerExtra "--intro_hold=40"   extra server args, comma separated (intro lane: a long team-intro hold)
param([string]$Mode = "tdm", [int]$Bots = 6, [int]$Port = 24690, [int]$MaxMemMB = 2500, [string]$Scenario = "netclient", [string]$Map = "bedroom", [string]$ClientExtra = "", [string]$ServerExtra = "")
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "shots\netserver"
New-Item -ItemType Directory -Force $out | Out-Null
& $godot --path $root --headless --import 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'SCRIPT ERROR' } | Select-Object -First 10
$srvArgs = @("--path", "`"$root`"", "--headless", "--", "--server", "--mode=$Mode", "--bots=$Bots", "--port=$Port", "--map=$Map")
if ($ServerExtra) { $srvArgs += @($ServerExtra -split ',' | Where-Object { $_ }) }
$srv = Start-Process -FilePath $godot -ArgumentList $srvArgs -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $out "stdout.txt") -RedirectStandardError (Join-Path $out "stderr.txt")
Start-Sleep -Seconds 4
try {
    & (Join-Path $PSScriptRoot "shot.ps1") -Scenario $Scenario -Timeout 70 -MaxMemMB $MaxMemMB -Extra ("--port=$Port" + $(if ($ClientExtra) { ",$ClientExtra" } else { "" }))
} finally {
    $ids = @($srv.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($srv.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
    $mb = [int]((Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum / 1MB)
    Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue
    "--- server (RAM at end: $mb MB)"
    Get-Content (Join-Path $out "stdout.txt"), (Join-Path $out "stderr.txt") -ErrorAction SilentlyContinue | Where-Object { $_ -match 'net\]|ERROR|SCRIPT|feed' } | Select-Object -First 25
}
