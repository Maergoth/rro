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
if /i "%~1"=="garage" (
    start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Garage.log" res://supplier.tscn -- --garage
    exit /b
)
if /i "%~1"=="supply" (
    start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Suppliers.log" res://supplier.tscn
    exit /b
)
if /i "%~1"=="fit" (
    start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Wardrobe.log" res://fitting.tscn
    exit /b
)
if /i "%~1"=="styles" (
    start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Styles.log" res://fitting.tscn -- --walk
) else (
    start "" "%ENGINE%" --path . --log-file "%TEMP%\RRO-Model-Studio.log"
)
