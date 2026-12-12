@echo off
setlocal
cd /d "%~dp0"
if exist "run\godot\Godot_v4.4.1-stable_win64.exe" set "GODOT=%CD%\run\godot\Godot_v4.4.1-stable_win64.exe"
if not defined GODOT set "GODOT=godot"
if not exist "node_modules\typescript" call npm ci
if errorlevel 1 goto error
call npm run build:server
if errorlevel 1 goto error
node tools\three\stage.mjs
if errorlevel 1 goto error
"%GODOT%" --headless --path apps/client-godot --import
if errorlevel 1 goto error
node tools\three\try-restaurant.mjs %*
if not errorlevel 1 exit /b
:error
echo Check Node 24 and Godot 4.4.1. Set GODOT to the executable path if needed.
pause
exit /b 1
