@echo off
rem Starts the game in a window with the Windows build of Godot.
setlocal
set "GODOT=%USERPROFILE%\GDEngine\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot introuvable : %GODOT%
  pause
  exit /b 1
)
rem Registers new scripts and assets after an update, a few seconds when nothing changed.
echo Preparation du jeu...
"%GODOT%" --headless --path "%~dp0." --import
start "" "%GODOT%" --path "%~dp0." --windowed --resolution 1600x900
