@echo off
rem Double-click to play. Add "low" for the Switch-like low graphics profile:  "Play Toybox Takeover.bat" low
rem tools\play.ps1 passes the graphics card / API / renderer chosen in Settings > Graphics (--gpu-index ...)
rem and restarts the game when you press "Restart now" there.
if /I "%1"=="low" (
  powershell -ExecutionPolicy Bypass -File "%~dp0tools\play.ps1" -Low
) else (
  powershell -ExecutionPolicy Bypass -File "%~dp0tools\play.ps1"
)
