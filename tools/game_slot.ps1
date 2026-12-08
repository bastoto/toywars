# Machine-wide cap on windowed test games (several agents/worktrees may run scenarios at once).
# Dot-source it, then call Wait-GameSlot right before starting a windowed game, and
# Exit-GameSlot right after the game process has been started.
# Headless runs (import, dedicated servers) are light and never count or wait.
#   $env:TOYBOX_MAX_GAMES overrides the cap (default 3).

function Get-WindowedGames {
    @(Get-CimInstance Win32_Process -Filter "Name='Godot_v4.7.2-stable_win64.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -notmatch '--headless' })
}

$script:SlotMutex = $null

# Returns $true when a slot is free (the caller then starts its game and calls Exit-GameSlot),
# $false after waiting -MaxWaitSec without one.
function Wait-GameSlot([int]$MaxWaitSec = 900) {
    $max = 3
    if ($env:TOYBOX_MAX_GAMES) { $max = [int]$env:TOYBOX_MAX_GAMES }
    $script:SlotMutex = New-Object System.Threading.Mutex($false, "Local\ToyboxGameSlot")
    $t0 = Get-Date
    $said = $false
    $n = "?"
    while ($true) {
        $got = $false
        try { $got = $script:SlotMutex.WaitOne(30000) } catch [System.Threading.AbandonedMutexException] { $got = $true }
        if ($got) {
            $n = (Get-WindowedGames).Count
            if ($n -lt $max) { return $true }   # keep the mutex until the game has started
            $script:SlotMutex.ReleaseMutex()
        }
        if (-not $said) { Write-Host "[slot] $n test games already running (max $max): waiting for a free slot..."; $said = $true }
        if (((Get-Date) - $t0).TotalSeconds -gt $MaxWaitSec) { Write-Host "[slot] no free slot after $MaxWaitSec s: not starting the game (try again later)"; return $false }
        Start-Sleep -Seconds (3 + (Get-Random -Maximum 4))
    }
}

# Call after Start-Process: waits until the new game process is visible, then lets the next run check.
function Exit-GameSlot([int]$LauncherId = 0) {
    if ($null -eq $script:SlotMutex) { return }
    for ($i = 0; $i -lt 20; $i++) {
        if ($LauncherId -eq 0) { break }
        if (@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$LauncherId" -ErrorAction SilentlyContinue).Count -gt 0) { break }
        Start-Sleep -Milliseconds 250
    }
    try { $script:SlotMutex.ReleaseMutex() } catch {}
    $script:SlotMutex.Dispose()
    $script:SlotMutex = $null
}
