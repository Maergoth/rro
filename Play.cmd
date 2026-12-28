@echo off
setlocal
cd /d "%~dp0"
if exist "run\godot\Godot_v4.4.1-stable_win64.exe" set "GODOT=%CD%\run\godot\Godot_v4.4.1-stable_win64.exe"
if not defined GODOT set "GODOT=godot"
node --no-warnings tools\three\desktop.mjs --source >nul 2>&1
set "STATUS=%ERRORLEVEL%"
if "%STATUS%"=="0" exit /b 0
echo The game could not run. Check the installation and run\logs\desktop.log.
pause
exit /b %STATUS%
