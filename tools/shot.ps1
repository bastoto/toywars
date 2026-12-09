# Run a dev scenario and save screenshots + log to shots/<scenario>/
#   powershell -File tools/shot.ps1 -Scenario room
#   powershell -File tools/shot.ps1 -Scenario bots -Extra "--dur=60"
#   powershell -File tools/shot.ps1 -Scenario budget -Low      Low/"Switch" profile: Mobile renderer + --switch-profile
#   -OutName <name> writes to shots/<name>/ instead of shots/<scenario>/ (keep before/after runs side by side)
#   budget / story_budget / house_story_budget are gated runs: --seed=1234 and --fixed-fps 60 are added
#        automatically (deterministic static/VRAM/nodes/draws, see docs/PERFORMANCE.md); -Random turns that off
#   -Exe build/ToyboxTakeover.console.exe runs an exported build (tools/export.ps1) instead of the editor binary,
#        under the same RAM watchdog and game-slot limiter (never launch the exe any other way)
# SAFETY: the game process is watched and killed if its RAM goes above -MaxMemMB
# (a runaway test once froze the whole PC) or if it outlives -Timeout + 30 s.
param(
    [string]$Scenario = "room",
    [int]$Timeout = 120,
    [switch]$Headless,
    [string]$Resolution = "1280x720",
    [int]$MaxMemMB = 3000,
    [string[]]$Extra = @(),
    [string]$Engine = "",
    [switch]$Low,
    [string]$OutName = "",
    [string]$Exe = "",
    [switch]$Random
)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutName) { $OutName = $Scenario }
$out = Join-Path $root ("shots\" + $OutName)
New-Item -ItemType Directory -Force $out | Out-Null
# keep Godot from importing screenshots as textures (slow imports, bloated .godot/imported)
$ignore = Join-Path $root "shots\.gdignore"
if (-not (Test-Path $ignore)) { New-Item -ItemType File $ignore | Out-Null }
Get-ChildItem $out -Filter *.png -ErrorAction SilentlyContinue | Remove-Item -Force
Remove-Item (Join-Path $out "ram_curve.txt") -ErrorAction SilentlyContinue

# refresh imports + global class cache (new class_name scripts) — quick when nothing changed
if (-not $Exe) {
& $godot --path $root --headless --import 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'ERROR' } | Select-Object -First 20
}

$Extra = @($Extra | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
# gated budget runs: fixed seed + fixed frame step unless -Random (or the caller already chose)
if ($Scenario -in @("budget", "story_budget", "house_story_budget")) {
    if ($Random) {
        if (-not ($Extra -match '^--seed=')) { $Extra += "--seed=0" }
    } else {
        if (-not ($Extra -match '^--seed=')) { $Extra += "--seed=1234" }
        if ($Engine -notmatch '--fixed-fps') { $Engine = ("$Engine --fixed-fps 60").Trim() }
    }
    "gate: $($Extra -match '^--seed=') $(if ($Engine -match '--fixed-fps') { 'fixed-fps 60' } else { 'real time' })"
}
if ($Low) { $Engine = ("$Engine --rendering-method mobile").Trim(); $Extra += "--switch-profile" }
$argList = @("--path", "`"$root`"")
if ($Exe) {
    $godot = if ([System.IO.Path]::IsPathRooted($Exe)) { $Exe } else { Join-Path $root $Exe }
    if (-not (Test-Path $godot)) { "EXIT: no such exe $godot (tools/export.ps1)"; exit 6 }
    $argList = @()   # an exported build carries its own pack
}
if ($Engine) { $argList += ($Engine -split ' ') }
if ($Headless) { $argList += "--headless" } else { $argList += @("--resolution", $Resolution, "--position", "40,40") }
$argList += @("--", "--scenario=$Scenario", "--shots=`"$out`"", "--timeout=$Timeout") + $Extra

$stdout = Join-Path $out "stdout.txt"
$stderr = Join-Path $out "stderr.txt"
# at most 3 windowed test games on the machine at once (parallel agents share this PC)
. (Join-Path $PSScriptRoot "game_slot.ps1")
if (-not $Headless) {
    if (-not (Wait-GameSlot)) { "EXIT: busy (no free game slot)"; exit 5 }
}
$proc = Start-Process -FilePath $godot -ArgumentList $argList -PassThru -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$null = $proc.Handle   # keep the handle so ExitCode is available after exit
if (-not $Headless) { Exit-GameSlot $proc.Id }
# --fixed-fps runs on game time (1/60 s a frame whatever the real frame time): the scenario's own
# --timeout counts game seconds, so on a busy PC the wall clock runs longer. Give those runs 3x before killing.
$wall = $Timeout + 30
if ($Engine -match '--fixed-fps') { $wall = $Timeout * 3 + 30 }
$start = Get-Date
$peak = 0
$peakPriv = 0
$killed = ""
while (-not $proc.HasExited) {
    Start-Sleep -Milliseconds 500
    # the _console.exe is only a launcher: measure it plus its child (the real game process)
    $ids = @($proc.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
    $procs = @(Get-Process -Id $ids -ErrorAction SilentlyContinue)
    $mb = [int](($procs | Measure-Object WorkingSet64 -Sum).Sum / 1MB)
    $priv = [int](($procs | Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB)
    if ($mb -gt $peak) { $peak = $mb }
    if ($priv -gt $peakPriv) { $peakPriv = $priv }
    "$([int]((Get-Date) - $start).TotalSeconds)s $mb MB (private $priv MB)" | Add-Content (Join-Path $out "ram_curve.txt")
    if ($mb -gt $MaxMemMB) { $killed = "KILLED: memory $mb MB > $MaxMemMB MB"; Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue; break }
    if (((Get-Date) - $start).TotalSeconds -gt $wall) { $killed = "KILLED: wall-clock timeout"; Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue; break }
}
$proc.WaitForExit(5000) | Out-Null
Get-Content $stdout, $stderr -ErrorAction SilentlyContinue | Where-Object { $_ -notmatch '^\s*$' } | Select-Object -Last 80
if ($killed) { $killed }
"EXIT: $($proc.ExitCode)   peak RAM: $peak MB (private $peakPriv MB)   time: $([int]((Get-Date) - $start).TotalSeconds)s"
Get-ChildItem $out -Filter *.png | ForEach-Object { $_.FullName }
