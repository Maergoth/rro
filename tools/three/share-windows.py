"""Package the current Windows client and dedicated server for a GitHub playtest release."""
import hashlib
import json
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'release' / 'share-windows'
PROJECT = ROOT / 'apps/client-godot'
TAG = sys.argv[1]
OUT.mkdir(parents=True, exist_ok=True)


def add_tree(z, source, target, predicate=lambda p: True):
    for p in sorted(source.rglob('*')):
        if p.is_file() and predicate(p):
            z.write(p, target + '/' + p.relative_to(source).as_posix())


def launcher(kind, archive):
    digest = hashlib.file_digest(archive.open('rb'), 'sha256').hexdigest()
    url = f'https://github.com/Maergoth/rro/releases/download/{TAG}/{archive.name}'
    # Install a versioned build only after the complete ZIP verifies. The
    # dedicated server keeps its world and configuration outside the build.
    script = f'''@echo off
setlocal
title Rush and Revenue Online - {kind}
set "RRO_ROOT=%LOCALAPPDATA%\\RushRevenue\\{kind}"
set "RRO_BUILD=%RRO_ROOT%\\{TAG}"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $p=$env:RRO_BUILD; if (!(Test-Path (Join-Path $p 'installed.ok'))) {{ New-Item -ItemType Directory -Force $p | Out-Null; $zip=Join-Path $p 'download.zip'; Write-Host 'Downloading Rush and Revenue Online...'; Invoke-WebRequest -UseBasicParsing '{url}' -OutFile $zip; if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne '{digest}') {{ throw 'Download integrity check failed. Please run the launcher again.' }}; Write-Host 'Installing...'; tar.exe -xf $zip -C $p; if ($LASTEXITCODE) {{ throw 'Could not extract the game.' }}; Remove-Item -LiteralPath $zip; New-Item -ItemType File -Force (Join-Path $p 'installed.ok') | Out-Null }}"
if errorlevel 1 goto failed
'''
    if kind == 'Client':
        script += r'''set "RRO_REMOTE_WORLD=http://127.0.0.1:8788"
if exist "%RRO_ROOT%\server.txt" set /p RRO_REMOTE_WORLD=<"%RRO_ROOT%\server.txt"
echo Enter the server URL, e.g. http://192.168.1.23:8788
set /p "RRO_REMOTE_WORLD=Server [%RRO_REMOTE_WORLD%]: "
powershell.exe -NoProfile -Command "$u=$null; if (![Uri]::TryCreate($env:RRO_REMOTE_WORLD,[UriKind]::Absolute,[ref]$u) -or $u.Scheme -notin @('http','https')) { exit 1 }; Set-Content -LiteralPath (Join-Path $env:RRO_ROOT 'server.txt') -Value $env:RRO_REMOTE_WORLD -Encoding ASCII"
if errorlevel 1 goto failed
set "RRO_RENDERERS=OpenGL,Vulkan"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $cfg=Join-Path $env:APPDATA 'Godot\app_userdata\Rush & Revenue Online\display.cfg'; do { $method='forward_plus'; if ((Test-Path $cfg) -and (Select-String -LiteralPath $cfg -Pattern '^renderer\s*=\s*.OpenGL.' -Quiet)) { $method='gl_compatibility' }; $game=Join-Path $env:RRO_BUILD 'game'; $proc=Start-Process -FilePath (Join-Path $env:RRO_BUILD 'godot.exe') -ArgumentList ('--path '+[char]34+$game+[char]34+' --rendering-method '+$method) -Wait -PassThru } while ($proc.ExitCode -eq 75); exit $proc.ExitCode"
if errorlevel 1 goto failed
'''
    else:
        script += r'''if not exist "%RRO_ROOT%\world" mkdir "%RRO_ROOT%\world"
if not exist "%RRO_ROOT%\world\config.json" copy "%RRO_BUILD%\config.json" "%RRO_ROOT%\world\config.json" >nul
set "RRO_V1_CONFIG=%RRO_ROOT%\world\config.json"
cd /d "%RRO_BUILD%"
powershell.exe -NoProfile -Command "Write-Host 'Server address (port 8788):'; Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | Select-Object -ExpandProperty IPAddress"
echo Share your reachable IP address with players. Press Ctrl+C to stop.
"%RRO_BUILD%\node.exe" --no-warnings "%RRO_BUILD%\app\index.js"
pause
'''
    script += '''exit /b 0
:failed
echo Launch failed. Check the message above and try again.
pause
exit /b 1
'''
    (OUT / f'RRO-{kind}.cmd').write_text(script, encoding='ascii', newline='\r\n')


with zipfile.ZipFile(OUT / 'RRO-Client-Windows.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=2) as z:
    z.write(ROOT / 'run/godot/Godot_v4.4.1-stable_win64.exe', 'godot.exe')
    for folder in ('assets', 'scripts', 'runtime3d'):
        add_tree(z, PROJECT / folder, 'game/' + folder)
    add_tree(z, PROJECT / '.godot/imported', 'game/.godot/imported')
    z.write(PROJECT / '.godot/global_script_class_cache.cfg', 'game/.godot/global_script_class_cache.cfg')
    for name in ('main.tscn', 'project.godot'):
        z.write(PROJECT / name, 'game/' + name)
    z.write(ROOT / 'THIRD_PARTY_NOTICES.md', 'THIRD_PARTY_NOTICES.md')

with zipfile.ZipFile(OUT / 'RRO-Server-Windows.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=3) as z:
    z.write(shutil.which('node.exe'), 'node.exe')
    add_tree(z, ROOT / 'dist/server', 'app', lambda p: p.suffix == '.js' and (ROOT / 'apps/server/src' / p.relative_to(ROOT / 'dist/server').with_suffix('.ts')).is_file())
    add_tree(z, ROOT / 'node_modules/ws', 'node_modules/ws')
    add_tree(z, ROOT / 'packages/game-data', 'packages/game-data', lambda p: p.suffix == '.json')
    z.writestr('package.json', '{"type":"module"}')
    config = json.loads((ROOT / 'config/server.v1.json').read_text())
    config.update(host='0.0.0.0', database='../world/rro-v1.sqlite')
    z.writestr('config.json', json.dumps(config, indent=2))
    z.write(ROOT / 'THIRD_PARTY_NOTICES.md', 'THIRD_PARTY_NOTICES.md')

for kind in ('Client', 'Server'):
    launcher(kind, OUT / f'RRO-{kind}-Windows.zip')
