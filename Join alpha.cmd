@echo off
setlocal
cd /d "%~dp0"
if exist "run\godot\Godot_v4.4.1-stable_win64.exe" set "GODOT=%CD%\run\godot\Godot_v4.4.1-stable_win64.exe"
if not exist "run\alpha-port.txt" goto :missing
node tools\three\alpha.mjs --join
if not errorlevel 1 exit /b
:missing
echo Open Play alpha and wait for the crew lobby on this PC before joining.
pause
exit /b 1
