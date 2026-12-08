# Launch the game for playing (not testing), with a safety net: if the game ever uses more than
# -MaxMemMB of RAM it is closed automatically instead of freezing the PC.
#   powershell -File tools/play.ps1              normal
#   powershell -File tools/play.ps1 -Low         "Switch-like" low graphics profile
#   powershell -File tools/play.ps1 -Server      dedicated server window (bots, port 24680)
# Graphics card / API / renderer chosen in Settings > Graphics are read from the game's settings.cfg and
# passed on the command line (Godot can only pick them at startup). "Restart now" in the game exits with
# code 42 and this script starts it again with the new choice, keeping the RAM guard.
param([switch]$Low, [switch]$Server, [int]$MaxMemMB = 4000)
$godot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $godot)) { Write-Host "Godot 4.7.2 not found. Install it with: winget install GodotEngine.GodotEngine"; Read-Host "Press Enter"; exit 1 }
& (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe") --path $root --headless --import 2>&1 | Out-Null

# Value of key in [section] of the game's settings.cfg ("" when missing)
function Get-GameSetting([string]$section, [string]$key) {
    $cfg = Join-Path $env:APPDATA "Godot\app_userdata\Toybox Takeover\settings.cfg"
    if (-not (Test-Path $cfg)) { return "" }
    $in = $false
    foreach ($line in Get-Content $cfg) {
        if ($line -match '^\s*\[(.+)\]\s*$') { $in = ($Matches[1] -eq $section); continue }
        if ($in -and $line -match ('^\s*' + [regex]::Escape($key) + '\s*=\s*(.*)$')) { return $Matches[1].Trim().Trim('"') }
    }
    return ""
}

while ($true) {
    $argList = @("--path", "`"$root`"")
    $user = @("--launcher")
    if ($Low) {
        $argList += @("--rendering-method", "mobile"); $user += "--switch-profile"  # Switch-like: Mobile renderer + low quality
    } else {
        $method = Get-GameSetting "graphics" "rendering_method"
        if ($method -in @("mobile", "forward_plus")) { $argList += @("--rendering-method", $method) }
    }
    $gpu = Get-GameSetting "graphics" "gpu_index"
    if ($gpu -match '^\d+$') { $argList += @("--gpu-index", $gpu) }
    $driver = Get-GameSetting "graphics" "rendering_driver"
    if ($driver -in @("vulkan", "d3d12")) { $argList += @("--rendering-driver", $driver) }
    if ($Server) { $argList += "--headless"; $user += "--server" }
    $argList += @("--") + $user
    $proc = Start-Process -FilePath $godot -ArgumentList $argList -PassThru
    $null = $proc.Handle   # keep the handle so ExitCode is available after exit
    Write-Host "Toybox Takeover is running (safety limit: $MaxMemMB MB of RAM). Close the game window to stop."
    $killed = $false
    while (-not $proc.HasExited) {
        Start-Sleep -Seconds 1
        try { $proc.Refresh(); $mb = [int]($proc.WorkingSet64 / 1MB) } catch { break }
        if ($mb -gt $MaxMemMB) {
            Stop-Process -Id $proc.Id -Force
            Write-Host "The game was closed because it used $mb MB of RAM (limit $MaxMemMB). Please tell Claude!"
            Read-Host "Press Enter"
            $killed = $true
            break
        }
    }
    if ($killed) { break }
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 42) { break }
    Write-Host "Restarting with the new graphics settings..."
}
