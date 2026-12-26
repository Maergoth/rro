"""Package the current Windows client and dedicated server for a GitHub playtest release."""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import zipfile
from pathlib import Path
from restore_rtx import ENGINE as RTX_ENGINE, FILES as RTX_FILES, present as rtx_verified
from windows_notices import add_notices
from windows_patch import index_bytes

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('tag')
parser.add_argument('--build', help='Shared Windows workflow number and attempt, e.g. 42.1')
parser.add_argument('--out', type=Path, default=ROOT / 'release/share-windows')
parser.add_argument('--launchers-only', action='store_true')
args = parser.parse_args()
OUT = args.out.resolve()
PROJECT = ROOT / 'apps/client-godot'
RTX_PROJECT = ROOT / 'run/rtx-test/client'
TAG = args.tag
if not re.fullmatch(r'[A-Za-z0-9_.-]+', TAG):
    parser.error('Invalid Windows release tag')
BASE = json.loads((ROOT / 'package.json').read_text(encoding='utf8'))['version']
if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?', BASE):
    parser.error('Expected a game version without build metadata')
BUILD = args.build or '0.0'
if not re.fullmatch(r'(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)', BUILD) or max(map(int, BUILD.split('.'))) >= 65535:
    parser.error('Expected a Windows build number and attempt below 65535')
VERSION = f'{BASE}+build.{BUILD}'
FILE_VERSION = '.'.join(BASE.split('.')[:2]) + '.' + BUILD
RELEASE = {'tag': TAG, 'version': VERSION}
OUT.mkdir(parents=True, exist_ok=True)


def add_tree(z, source, target, predicate=lambda p: True):
    # Keep volatile sidecars together so one HTTP range can update hundreds
    # of them without transferring the large textures and audio between them.
    sidecars = {'.uid', '.import', '.md5'}
    for p in sorted(source.rglob('*'), key=lambda p: (p.suffix not in sidecars, p)):
        if p.is_file() and p.suffix != '.tmp' and predicate(p):
            z.write(p, target + '/' + p.relative_to(source).as_posix())


def launcher(kind, archive):
    with zipfile.ZipFile(archive) as z:
        if json.loads(z.read('rro-release.json')) != RELEASE:
            raise ValueError(f'{kind} package does not belong to {TAG} / {VERSION}')
    with archive.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    archive.with_suffix('.index.gz').write_bytes(index_bytes(archive, digest))
    updater = (ROOT / 'tools/three/share-update.ps1').read_text(encoding='utf8')
    bootstrap = (ROOT / 'tools/three/share-bootstrap.ps1').read_text(encoding='utf8')
    (OUT / 'RRO-Launcher.ps1').write_text(updater, encoding='utf8', newline='\r\n')
    header = f'''@echo off
setlocal
title Rush and Revenue Online - {kind} v{VERSION}
echo RRO {kind} launcher v{VERSION}
set "RRO_KIND={kind}"
set "RRO_INITIAL_TAG={TAG}"
set "RRO_INITIAL_DIGEST={digest}"
set "RRO_LAUNCHER=%~f0"
set "RRO_UPDATE_LIBRARY="
set "RRO_RUN_LOCAL="
if /i "%~1"=="--local" set "RRO_RUN_LOCAL=1"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $source=Get-Content -LiteralPath $env:RRO_LAUNCHER -Raw; $body=($source -split '(?m)^# RRO-POWERSHELL\\r?$',2)[1]; $parts=$body -split '(?m)^# RRO-FALLBACK\\r?$',2; & ([scriptblock]::Create($parts[0])) $parts[1]"
set "RRO_EXIT=%ERRORLEVEL%"
if not "%RRO_EXIT%"=="0" pause
exit /b %RRO_EXIT%
# RRO-POWERSHELL
'''
    (OUT / f'RRO-{kind}.cmd').write_text(header + bootstrap + '\n# RRO-FALLBACK\n' + updater, encoding='ascii', newline='\r\n')
    native_app(kind, digest)


def native_app(kind, digest):
    metadata = OUT / f'{kind.lower()}-metadata.json'
    metadata.write_text(json.dumps(dict(RELEASE, digest=digest)), encoding='utf8')
    csc = Path(os.environ['WINDIR']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    app = OUT / f'RRO-{kind}.exe'
    server = ['/define:SERVER', str(ROOT / 'tools/three/ServerLauncher.cs'), str(ROOT / 'tools/three/ServerPerformance.cs')] if kind == 'Server' else []
    if kind == 'Server':
        server.append(str(ROOT / 'tools/three/ServerRemote.cs'))
        for name in ('index.html', 'app.js', 'app.css', 'bridge.mjs'):
            server.append(f'/resource:{ROOT / "tools/three/remote-admin" / name},remote.{name}')
    subprocess.run([str(csc), '/nologo', '/target:winexe', '/platform:x64', '/optimize+',
                    '/reference:System.Windows.Forms.dll', '/reference:System.Drawing.dll', '/reference:System.Web.Extensions.dll', '/reference:Microsoft.CSharp.dll',
                    f'/win32icon:{ROOT / "tools/three/rro-mark.ico"}', f'/out:{app}',
                    f'/resource:{ROOT / "tools/three/share-bootstrap.ps1"},bootstrap.ps1',
                    f'/resource:{ROOT / "tools/three/share-update.ps1"},startup.ps1',
                    f'/resource:{metadata},metadata.json', str(OUT / 'ReleaseVersion.cs'), str(ROOT / 'tools/three/ClientLauncher.cs'),
                    str(ROOT / 'tools/three/PackageCredits.cs'), *server], check=True)
    subprocess.run([str(app), '--self-test'], check=True, timeout=15)


# Both binaries use the same Explorer properties, even if only one side changed.
(OUT / 'ReleaseVersion.cs').write_text(
    'using System.Reflection;\n'
    f'[assembly: AssemblyInformationalVersion("{VERSION}")]\n'
    f'[assembly: AssemblyFileVersion("{FILE_VERSION}")]\n',
    encoding='ascii')

if args.launchers_only:
    for kind in ('Client', 'Server'):
        launcher(kind, OUT / f'RRO-{kind}-Windows.zip')
    raise SystemExit(0)


with zipfile.ZipFile(OUT / 'RRO-Client-Windows.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=2) as z:
    z.write(ROOT / 'run/godot/Godot_v4.4.1-stable_win64.exe', 'godot.exe')
    for folder in ('assets', 'scripts', 'runtime3d'):
        add_tree(z, PROJECT / folder, 'game/' + folder)
    add_tree(z, PROJECT / '.godot/imported', 'game/.godot/imported')
    z.write(PROJECT / '.godot/global_script_class_cache.cfg', 'game/.godot/global_script_class_cache.cfg')
    for name in ('main.tscn', 'project.godot'):
        z.write(PROJECT / name, 'game/' + name)
    if not rtx_verified():
        raise RuntimeError('The verified NVIDIA runtime is required for Windows client releases.')
    for name in RTX_FILES:
        z.write(RTX_ENGINE / name, 'rtx-engine/' + name)
    # The two Godot versions have separate import caches and sidecars, while
    # the common unimported sources are shipped once. The launcher populates
    # the second project with the missing local files after extraction.
    add_tree(z, RTX_PROJECT / '.godot/imported', 'rtx-game/.godot/imported')
    for folder in ('assets', 'scripts', 'runtime3d'):
        add_tree(z, RTX_PROJECT / folder, 'rtx-game/' + folder,
                 lambda p: p.suffix in ('.import', '.uid') or not (PROJECT / p.relative_to(RTX_PROJECT)).is_file())
    for name in ('.godot/global_script_class_cache.cfg', '.godot/uid_cache.bin', 'main.tscn', 'project.godot'):
        z.write(RTX_PROJECT / name, 'rtx-game/' + name)

with zipfile.ZipFile(OUT / 'RRO-Server-Windows.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=3) as z:
    z.write(shutil.which('node.exe'), 'node.exe')
    add_tree(z, ROOT / 'dist/server', 'app', lambda p: p.suffix == '.js' and (ROOT / 'apps/server/src' / p.relative_to(ROOT / 'dist/server').with_suffix('.ts')).is_file())
    add_tree(z, ROOT / 'node_modules/ws', 'node_modules/ws')
    add_tree(z, ROOT / 'packages/game-data', 'packages/game-data', lambda p: p.suffix == '.json')
    z.writestr('package.json', '{"type":"module"}')
    config = json.loads((ROOT / 'config/server.v1.json').read_text())
    config.update(host='0.0.0.0', database='../world/rro-v1.sqlite')
    z.writestr('config.json', json.dumps(config, indent=2))

for kind in ('Client', 'Server'):
    archive = OUT / f'RRO-{kind}-Windows.zip'
    with zipfile.ZipFile(archive, 'a') as z:
        z.writestr('rro-release.json', json.dumps(RELEASE))
    add_notices(archive, kind, TAG)
    launcher(kind, archive)
