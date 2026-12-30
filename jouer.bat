@echo off
rem Starts the game in a window with the Windows build of Godot.
setlocal
set "GODOT=%USERPROFILE%\GDEngine\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot introuvable : %GODOT%
  pause
  exit /b 1
)
rem First start without the import cache: build it before playing.
if not exist "%~dp0.godot\imported" "%GODOT%" --headless --path "%~dp0." --import
start "" "%GODOT%" --path "%~dp0." --windowed --resolution 1600x900
