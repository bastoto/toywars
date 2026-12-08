# Launch the game for playing (not testing), with a safety net: if the game ever uses more than
# -MaxMemMB of RAM it is closed automatically instead of freezing the PC.
#   powershell -File tools/play.ps1              normal
#   powershell -File tools/play.ps1 -Low         "Switch-like" low graphics profile
#   powershell -File tools/play.ps1 -Server      dedicated server window (bots, port 24680)
param([switch]$Low, [switch]$Server, [int]$MaxMemMB = 4000)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $godot)) { Write-Host "Godot 4.7.2 not found. Install it with: winget install GodotEngine.GodotEngine"; Read-Host "Press Enter"; exit 1 }
& (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe") --path $root --headless --import 2>&1 | Out-Null
$argList = @("--path", "`"$root`"")
$user = @()
if ($Low) { $argList += @("--rendering-method", "mobile"); $user += "--switch-profile" }  # Switch-like: Mobile renderer + low quality
if ($Server) { $argList += "--headless"; $user += "--server" }
if ($user.Count) { $argList += @("--") + $user }
$proc = Start-Process -FilePath $godot -ArgumentList $argList -PassThru
Write-Host "Toybox Takeover is running (safety limit: $MaxMemMB MB of RAM). Close the game window to stop."
while (-not $proc.HasExited) {
    Start-Sleep -Seconds 1
    try { $proc.Refresh(); $mb = [int]($proc.WorkingSet64 / 1MB) } catch { break }
    if ($mb -gt $MaxMemMB) {
        Stop-Process -Id $proc.Id -Force
        Write-Host "The game was closed because it used $mb MB of RAM (limit $MaxMemMB). Please tell Claude!"
        Read-Host "Press Enter"
        break
    }
}
