@echo off
rem Double-click to play. Add "low" for the Switch-like low graphics profile:  "Play Toybox Takeover.bat" low
if /I "%1"=="low" (
  powershell -ExecutionPolicy Bypass -File "%~dp0tools\play.ps1" -Low
) else (
  powershell -ExecutionPolicy Bypass -File "%~dp0tools\play.ps1"
)
