"""Headless Windows client regression checks, using only extracted client assets.

Run after build:server and restoring the two Windows engines. By default this
stages, imports and packages a disposable client without building launchers or
writing to release/. Use --archive with a trusted local RRO-Client-Windows.zip
to check the actual package instead. Neither path starts a server or launcher.
"""
import argparse
import os
import re
import shutil
import subprocess
import tempfile
import time
import zipfile
from pathlib import Path

from restore_rtx import ROOT
from windows_client import GODOT, RTX_GODOT, RTX_FILES, write_client

TOOLS = ROOT / 'tools/three'
# Each drill checks its own assertions. The last marker is also required
# because Godot may return success after a script error or early quit.
DRILLS = {
    'commercial-paths': 'Commercial paths passed.',
    'commercial-studio': 'Whole commercial lot, sparse buildings, stairs, patio, parking and draft []',
    'commercial-structure': 'Commercial street, kitchen, stair cutouts, loft and studio passed',
    'bar-work': 'PASS Bar ticket routing',
    'bar-tools': 'PASS Bar and soda gun tool projection',
    'bar-printer': 'PASS bar hardware',
    'bar-bottles': 'bottle routes',
    'bar-well': 'PASS Bar station pivots',
    'shift-bar': 'Verified shift bar, full viewport',
    'interiors': 'Verified interiors on a live opening layout',
    'restaurant-shadows': 'PASS Ultra raster shadows',
    'relief': 'Passed 42 floor and wall variants',
    'meal-finish': 'PASS shared serving detail',
    'dining-tables': 'seating positions across',
    'restaurant-sound': 'ducking, mute and cleanup.',
}


def headless(engine, project, profile, args, marker=''):
    profile.mkdir(parents=True)
    env = {key: value for key, value in os.environ.items() if not key.startswith('RRO_')}
    for key in ('APPDATA', 'LOCALAPPDATA', 'HOME', 'USERPROFILE', 'TEMP', 'TMP',
                'XDG_DATA_HOME', 'XDG_CACHE_HOME', 'XDG_CONFIG_HOME'):
        env[key] = str(profile)
    result = subprocess.run([engine, '--headless', '--audio-driver', 'Dummy', '--path', project,
                             '--log-file', profile / 'godot.log', *args],
                            cwd=engine.parent, env=env, capture_output=True, text=True,
                            encoding='utf-8', errors='replace', timeout=120,
                            creationflags=subprocess.CREATE_NO_WINDOW)
    output = result.stdout + '\n' + result.stderr
    if (result.returncode or marker not in output or
            re.search(r'ERROR:(?! Failed to read the root certificate store\.)|Leaked instance|resources still in use', output)):
        raise RuntimeError(f'{project.name}/{profile.name} failed ({result.returncode})\n{output[-5000:]}')
    if marker:
        print(project.name, next(line for line in output.splitlines() if marker in line), flush=True)


def build(work):
    # Stage from the original models. Previously imported resources or obsolete
    # files in a local runtime3d directory must not mask missing package inputs.
    for name in ('apps/client-godot/assets', 'apps/client-godot/scripts', 'artwork/3d',
                 'artwork/props', 'artwork/review/supplies'):
        shutil.copytree(ROOT / name, work / name, ignore=shutil.ignore_patterns('.godot'))
    for name in ('apps/client-godot/main.tscn', 'apps/client-godot/project.godot',
                 'packages/game-data/core/construction.json', 'tools/three/streamline_watch.gd'):
        (work / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / name, work / name)
    project = work / 'apps/client-godot'
    rtx = work / 'run/rtx-test/client'
    subprocess.run(['node', TOOLS / 'stage.mjs'], cwd=work, check=True)
    # Copy engines before importing. A self-contained editor in run/godot
    # would otherwise keep editor state beside its executable.
    shutil.copy2(GODOT, work / 'godot.exe')
    headless(work / 'godot.exe', project, work / 'profile', ['--import'])
    subprocess.run(['node', TOOLS / 'rtx-stage.mjs'], cwd=work, check=True)
    engine = work / 'rtx-engine'
    engine.mkdir()
    for name in RTX_FILES:
        shutil.copy2(RTX_GODOT.parent / name, engine / name)
    headless(engine / RTX_GODOT.name, rtx, work / 'rtx-profile', ['--import'])
    archive = work / 'RRO-Client-Windows.zip'
    write_client(archive, project, rtx)
    return archive


def check_imports(package, project):
    # A headless drill can skip an imported texture that is first drawn on
    # another screen. Verify each project's own cache before the RTX overlay.
    imports = 0
    for name in package.namelist():
        if not name.startswith(project + '/') or not name.endswith('.import'):
            continue
        targets = re.findall(r'^path(?:\.[^=\r\n]+)?="res://([^"]+)"', package.read(name).decode(), re.M)
        for target in targets:
            package.getinfo(project + '/' + target)
            imports += 1
    if not imports:
        raise RuntimeError(f'{project}: no imported client resources')
    print(f'{project}: verified {imports} imported resource paths', flush=True)


def check(archive, scratch):
    client = scratch / 'client'
    with zipfile.ZipFile(archive) as package:
        for project in ('game', 'rtx-game'):
            check_imports(package, project)
        package.extractall(client)
        print(f'Extracted {len(package.infolist())} files from {archive.name}', flush=True)
    stock = client / 'game'
    rtx = client / 'rtx-game'
    # Match Initialize-RTXProject: fill missing files, preserving the fork's
    # imports, UID files, script extensions and project configuration.
    for folder in ('assets', 'scripts', 'runtime3d'):
        for source in (stock / folder).rglob('*'):
            target = rtx / source.relative_to(stock)
            if source.is_file() and not target.exists():
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
    # Keep the harness outside both games. res:// resolves exclusively to
    # extracted files, including UID and import caches. Never import again.
    tests = scratch / 'tools/three'
    tests.mkdir(parents=True)
    for name in DRILLS:
        shutil.copy2(TOOLS / f'check-{name}.gd', tests)
    data = scratch / 'shift.json'
    subprocess.run(['node', '--no-warnings', TOOLS / 'coworker-fixture.mjs', '--snapshot', data],
                   cwd=ROOT, check=True)
    for project, engine in ((stock, client / 'godot.exe'), (rtx, client / 'rtx-engine' / RTX_GODOT.name)):
        for name, marker in DRILLS.items():
            args = ['--script', f'../../tools/three/check-{name}.gd']
            if name in ('shift-bar', 'interiors'):
                args.extend(['--', data])
            headless(engine, project, scratch / 'profiles' / project.name / name, args, marker)


class CheckDirectory(tempfile.TemporaryDirectory):
    """Allow Windows a moment to release the last engine's project directory."""

    def cleanup(self):
        for delay in (0.05, 0.1, 0.2, 0.4, 0.8):
            try:
                return super().cleanup()
            except PermissionError as error:
                if getattr(error, 'winerror', None) != 32:
                    raise
                time.sleep(delay)
        super().cleanup()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, help='Existing trusted Windows client ZIP')
    options = parser.parse_args()
    (ROOT / 'run').mkdir(exist_ok=True)
    with CheckDirectory(dir=ROOT / 'run', prefix='packaged-check-') as directory:
        root = Path(directory)
        check(options.archive or build(root / 'stage'), root)
