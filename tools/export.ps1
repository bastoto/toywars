# Release export: build/ToyboxTakeover.exe (+ .console.exe wrapper) from export_presets.cfg ("Windows Desktop"),
# zipped to build/ToyboxTakeover-win64.zip. Headless, under the same RAM watchdog as tools/shot.ps1.
#   powershell -File tools/export.ps1 [-Preset "Windows Desktop"] [-Debug] [-MaxMemMB 3000] [-Timeout 900]
# Needs the official export templates in %APPDATA%\Godot\export_templates\4.7.2.stable\ (docs/RELEASE.md).
# Run the result only through tools/shot.ps1 -Exe build/ToyboxTakeover.console.exe (watchdog + game slot).
param([string]$Preset = "Windows Desktop", [switch]$Debug, [int]$MaxMemMB = 3000, [int]$Timeout = 900, [switch]$NoZip, [switch]$NoBake)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root "build"
New-Item -ItemType Directory -Force $build | Out-Null
$tpl = Join-Path $env:APPDATA "Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe"
if (-not (Test-Path $tpl)) { "EXIT: export templates missing ($tpl)"; exit 7 }
$exe = Join-Path $build "ToyboxTakeover.exe"
$log = Join-Path $build "export_log.txt"
$err = Join-Path $build "export_err.txt"
# fresh imports first (the export packs the imported resources)
& $godot --path $root --headless --import 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'ERROR' } | Select-Object -First 20
# baked room merges (MeshBake, docs/HOUSE.md): every room on High and Low into assets/baked/ (windowed:
# the meshes need the real renderer), so the export streams rooms without runtime merges
if (-not $NoBake) {
    # (stale files from an older builder hash would still ship in the zip)
    $bakedDir = Join-Path $root "assets/baked"
    Remove-Item $bakedDir -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $bakedDir) { "WARNING: could not clear $bakedDir" }
    foreach ($q in @("", "-Low")) {
        foreach ($sc in @("house_bake", "rig_bake")) {
            $bargs = @{ Scenario = $sc; Timeout = 400; OutName = "$sc$q" }
            if ($q) { $bargs.Low = $true }
            & (Join-Path $PSScriptRoot "shot.ps1") @bargs | Where-Object { $_ -match 'HOUSE BAKE|RIG BAKE|EXIT|SCRIPT ERROR' }
        }
    }
}
$mode = if ($Debug) { "--export-debug" } else { "--export-release" }
$argList = @("--path", "`"$root`"", "--headless", $mode, "`"$Preset`"", "`"$exe`"")
$proc = Start-Process -FilePath $godot -ArgumentList $argList -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError $err
$null = $proc.Handle
$start = Get-Date
$peak = 0
$killed = ""
while (-not $proc.HasExited) {
    Start-Sleep -Milliseconds 500
    $ids = @($proc.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($proc.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
    $mb = [int]((Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum / 1MB)
    if ($mb -gt $peak) { $peak = $mb }
    if ($mb -gt $MaxMemMB) { $killed = "KILLED: memory $mb MB > $MaxMemMB MB"; Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue; break }
    if (((Get-Date) - $start).TotalSeconds -gt $Timeout) { $killed = "KILLED: timeout"; Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue; break }
}
$proc.WaitForExit(5000) | Out-Null
Get-Content $log, $err -ErrorAction SilentlyContinue | Where-Object { $_ -match 'ERROR|WARNING|error' } | Select-Object -First 30
if ($killed) { $killed; exit 3 }
if (-not (Test-Path $exe)) { "EXIT: export failed (see build/export_log.txt)"; exit 4 }
$mbExe = [math]::Round((Get-Item $exe).Length / 1MB, 1)
if (-not $NoZip) {
    $zip = Join-Path $build "ToyboxTakeover-win64.zip"
    Remove-Item $zip -ErrorAction SilentlyContinue
    $files = @($exe) + @(Get-ChildItem $build -Filter "ToyboxTakeover.console.exe" | ForEach-Object { $_.FullName }) + @(Get-ChildItem $build -Filter "ToyboxTakeover.pck" | ForEach-Object { $_.FullName })
    Compress-Archive -Path $files -DestinationPath $zip
    "zip: $zip ($([math]::Round((Get-Item $zip).Length / 1MB, 1)) MB)"
}
"EXIT: 0   exe: $exe ($mbExe MB)   peak RAM: $peak MB   time: $([int]((Get-Date) - $start).TotalSeconds)s"
