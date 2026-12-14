@echo off
setlocal
cd /d "%~dp0"
set "GODOT=%CD%\run\rtx-test\engine\godot.windows.editor.x86_64.exe"
if not exist "%GODOT%" goto missing
for %%i in (sl.interposer sl.common sl.dlss nvngx_dlss) do if not exist "run\rtx-test\engine\%%i.dll" goto missing
if not exist "node_modules\typescript" call npm ci
if errorlevel 1 goto error
call npm run build:server
if errorlevel 1 goto error
node tools\three\stage.mjs
if errorlevel 1 goto error
node tools\three\rtx-stage.mjs
if errorlevel 1 goto error
"%GODOT%" --headless --path run/rtx-test/client --import
if errorlevel 1 goto error
node tools\three\career.mjs --rtx
if not errorlevel 1 exit /b
goto error
:missing
echo The NVIDIA Godot runtime and Streamline are required. See README.md or use Play.cmd.
:error
pause
exit /b 1
