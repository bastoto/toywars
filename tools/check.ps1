# Parse-check GDScript files without running the game: powershell -File tools/check.ps1 src/a.gd src/b.gd
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Files)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path -Parent $PSScriptRoot
foreach ($f in $Files) {
    $res = "res://" + ($f -replace '\\', '/')
    $out = & $godot --headless --path $root --check-only --script $res 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match 'ERROR|error' -and $_ -notmatch 'Identifier not found: (Settings|Game|Net|Dev|Interact)|Failed to compile depended|Compilation failed' }
    if ($out) { "== $f"; $out | Select-Object -First 12 } else { "ok $f" }
}