@echo off
setlocal
cd /d "%~dp0"
set "ENGINE=%~dp0..\..\run\godot\Godot_v4.4.1-stable_win64.exe"
if exist "%ENGINE%" goto play
set "ENGINE="
for %%G in (godot.exe godot4.exe Godot_v4.4.1-stable_win64.exe) do if not defined ENGINE set "ENGINE=%%~$PATH:G"
if defined ENGINE goto play
echo Open this folder's project.godot with Godot 4.4.1 and press F5.
pause
exit /b 1
:play
start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Model-Studio.log"
