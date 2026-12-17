@echo off
setlocal
cd /d "%~dp0"
if exist "run\godot\Godot_v4.4.1-stable_win64.exe" set "GODOT=%CD%\run\godot\Godot_v4.4.1-stable_win64.exe"
if not defined GODOT set "GODOT=godot"
set "RENDERER="
if /i "%~1"=="--gl" set "RENDERER=--gl"
if /i "%~1"=="--vulkan" set "RENDERER=--vulkan"
if /i "%~1"=="--rtx" set "RENDERER=--rtx"
node --no-warnings tools\three\desktop.mjs --source %RENDERER% >nul 2>&1
set "STATUS=%ERRORLEVEL%"
if "%STATUS%"=="0" exit /b 0
echo The game could not run. Check the installation and run\logs\desktop.log.
pause
exit /b %STATUS%
