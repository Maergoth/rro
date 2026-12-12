@echo off
setlocal
cd /d "%~dp0..\.."
set "BLENDER="
if exist "D:\Blender\blender.exe" set "BLENDER=D:\Blender\blender.exe"
if not defined BLENDER for %%G in (blender.exe) do set "BLENDER=%%~$PATH:G"
if not defined BLENDER for /d %%D in ("%ProgramFiles%\Blender Foundation\Blender *") do if exist "%%~fD\blender.exe" set "BLENDER=%%~fD\blender.exe"
if not defined BLENDER (
  echo Open artwork\source\RRO-Operations.blend in Blender to inspect the collections.
  pause
  exit /b 1
)
start "" "%BLENDER%" --factory-startup "artwork\source\RRO-Operations.blend" --python "tools\three\blender_review.py"
