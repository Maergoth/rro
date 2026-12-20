"""Collect Windows playtest notices and a CycloneDX inventory from the packaged files."""
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

from restore_rtx import COMMIT, FILES as RTX_FILES, ROOT, digest, download

CACHE = ROOT / 'run/windows-notices'
GODOT = ROOT / 'run/godot/Godot_v4.4.1-stable_win64.exe'
AGILITY = 'https://api.nuget.org/v3-flatcontainer/microsoft.direct3d.d3d12/1.618.5/microsoft.direct3d.d3d12.1.618.5.nupkg'
ODBL = 'https://raw.githubusercontent.com/spdx/license-list-data/v3.26.0/text/ODbL-1.0.txt'
NODE_LICENSES = {
    '24.14.0': '4573185d56580da2b890ba34a85a409257640f1c5632eade4300137266194d18',
    '25.7.0': 'd94dd7496d4de9cd130f1eb6e661e43422483663fd48cf3a450d244b9cda6fdc',
}


def engine_notices():
    # The same headless query used by Linux reads the actual compiled engine's
    # component credits, including the embedded third-party license texts.
    with tempfile.TemporaryDirectory() as directory:
        project = Path(directory)
        (project / 'project.godot').write_text('config_version=5\n')
        output = project / 'Godot.txt'
        result = subprocess.run([str(GODOT), '--headless', '--path', directory, '--script',
                                 str(ROOT / 'tools/three/linux-notices.gd'), '--', str(output)],
                                cwd=directory, env=dict(os.environ, APPDATA=directory, LOCALAPPDATA=directory),
                                check=True, capture_output=True, timeout=60)
        if b'Godot Engine v4.4.1.stable' not in result.stdout or output.stat().st_size < 50000:
            raise ValueError('Unexpected Godot build or missing embedded engine credits')
        return output.read_bytes()


def server_notices(z, component):
    node = Path(shutil.which('node.exe'))
    version = subprocess.check_output([node, '-p', 'process.versions.node'], text=True).strip()
    license_path = node.with_name('LICENSE')
    # MSI installations sometimes omit LICENSE. Use the exact runtime tag and
    # a reviewed digest, never a notice from a nearby version.
    if version not in NODE_LICENSES:
        raise ValueError(f'No verified Node.js {version} license. Use the CI runtime or pin its license digest.')
    expected = NODE_LICENSES[version]
    if not license_path.is_file() or digest(license_path) != expected:
        license_path = download(f'https://raw.githubusercontent.com/nodejs/node/v{version}/LICENSE',
                                f'node-{version}.txt', expected, CACHE)
    z.writestr('licenses/Node.txt', license_path.read_bytes())
    component('node', 'Node.js', version, 'MIT', f'https://github.com/nodejs/node/tree/v{version}',
              ['node.exe'], ['licenses/Node.txt'], 'application')
    ws = json.loads(z.read('node_modules/ws/package.json'))
    lock = json.loads((ROOT / 'package-lock.json').read_text())['packages']['node_modules/ws']
    if ws['name'] != 'ws' or ws['version'] != lock['version'] or ws['license'] != lock['license']:
        raise ValueError('Installed ws does not match the lockfile')
    component('ws', 'ws', ws['version'], ws['license'], 'https://github.com/websockets/ws/tree/' + ws['version'],
              [p for p in z.namelist() if p.startswith('node_modules/ws/') and not p.endswith('/LICENSE')],
              ['node_modules/ws/LICENSE'])


def client_notices(z, component):
    z.writestr('licenses/Godot.txt', engine_notices())
    component('godot', 'Godot Engine', '4.4.1', 'MIT', 'https://github.com/godotengine/godot/tree/4.4.1-stable',
              ['godot.exe'], ['licenses/Godot.txt'], 'application')

    def rtx(ref, name, version, license_name, url, files, licenses):
        component(ref, name, version, license_name, url, ['rtx-engine/' + p for p in files],
                  ['rtx-engine/' + p for p in licenses])

    rtx('nvidia-godot', 'NVIDIA Godot', COMMIT, 'MIT', 'https://github.com/NVIDIA-RTX/godot/tree/' + COMMIT,
        ['godot.windows.editor.x86_64.exe'], ['godot-license.txt', 'godot-copyright.txt'])
    sdk = 'https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0'
    rtx('streamline', 'NVIDIA Streamline', '2.10.0', 'NVIDIA Streamline license', sdk,
        [p for p in RTX_FILES if p.startswith('sl.')], ['license.txt', '3rd-party-licenses.md'])
    rtx('dlss', 'NVIDIA DLSS', '310.5.0.0', 'NVIDIA RTX SDKs license', sdk,
        ['nvngx_dlss.dll', 'nvngx_dlssg.dll'], ['nvngx_dlss.license.txt'])
    rtx('reflex', 'NVIDIA Reflex', 'Streamline 2.10.0', 'NVIDIA SDK license', sdk,
        ['NvLowLatencyVk.dll'], ['reflex.license.txt'])
    package = download(AGILITY, 'agility-1.618.5.nupkg',
                       '0027fc24f947c48dbded13ada7d280be221eb651644e23a8a476f0f1f0a079dd', CACHE)
    with zipfile.ZipFile(package) as sdk_zip:
        libraries = ['D3D12Core.dll', 'd3d12SDKLayers.dll']
        for dll in libraries:
            if hashlib.sha256(sdk_zip.read('build/native/bin/x64/' + dll)).hexdigest() != RTX_FILES[dll]:
                raise ValueError('Unmatched Direct3D runtime ' + dll)
        z.writestr('licenses/Direct3D.txt', sdk_zip.read('LICENSE.txt'))
    component('agility', 'Microsoft Direct3D 12 Agility SDK', '1.618.5', 'Microsoft Direct3D 12 SDK license',
              AGILITY, ['rtx-engine/' + dll for dll in libraries], ['licenses/Direct3D.txt'])
    for file, name in [('DMSans', 'DM Sans'), ('Fraunces', 'Fraunces')]:
        path = 'game/assets/atlas/' + file
        component(file.lower(), name, None, 'OFL-1.1', 'https://github.com/google/fonts/tree/main/ofl/' + file.lower(),
                  [path + '.ttf'], [path + '-OFL.txt'])
    component('natural-earth', 'Natural Earth', '1:50m', 'Public domain', 'https://www.naturalearthdata.com/',
              [p for p in z.namelist() if p.startswith('game/assets/ui/atlas/') and p.endswith('.png')], [], 'data')


def add_notices(archive, kind, tag):
    CACHE.mkdir(parents=True, exist_ok=True)
    source = f'https://github.com/Maergoth/rro/blob/{tag}/'
    components = []
    lines = [f'# Rush & Revenue Online | Windows {kind}', '', tag, '',
             'Select a document in Credits to read the full license or the software inventory.',
             'Source links below identify public source and original distribution packages.', '']
    with zipfile.ZipFile(archive, 'a', zipfile.ZIP_DEFLATED, compresslevel=3) as z:
        def component(ref, name, version, terms, url, files, licenses, category='library'):
            if not files:
                raise ValueError(f'No files found for {name}')
            license_key = 'id' if terms in ('MIT', 'OFL-1.1', 'ODbL-1.0') else 'name'
            item = {'type': category, 'bom-ref': ref, 'name': name,
                    'licenses': [{'license': {license_key: terms}}],
                    'externalReferences': [{'type': 'distribution' if url.endswith('.nupkg') else 'website', 'url': url}],
                    'properties': [{'name': 'rro:license', 'value': path} for path in licenses], 'components': []}
            if version:
                item['version'] = version
            for filename in sorted(files + licenses):
                with z.open(filename) as stream:
                    checksum = hashlib.file_digest(stream, 'sha256').hexdigest()
                item['components'].append({'type': 'file', 'name': filename,
                                           'hashes': [{'alg': 'SHA-256', 'content': checksum}]})
            components.append(item)
            lines.extend([f'## {name}' + (' ' + version if version else ''), terms, *licenses, url, ''])

        if kind == 'Client':
            client_notices(z, component)
            lines.extend(['This software contains source code provided by NVIDIA Corporation.',
                          'NVIDIA, RTX and DLSS are marks of NVIDIA Corporation.', ''])
        else:
            server_notices(z, component)
        odbl = download(ODBL, 'ODbL-1.0.txt', '77d2692c3d64efdd4db18dce2407699baf62930e2b50d6e5ed90b48acf16b7c1', CACHE)
        z.writestr('licenses/ODbL-1.0.txt', odbl.read_bytes())
        maps = [p for p in z.namelist() if p.startswith('game/assets/ui/districts/') and p.endswith('.png')]
        component('districts', 'OpenFreeMap | © OpenMapTiles | © OpenStreetMap contributors', '20261122_124456_pt',
                  'ODbL-1.0', source + 'apps/server/src/market-streets.ts',
                  maps if kind == 'Client' else ['app/market-streets.js'], ['licenses/ODbL-1.0.txt'], 'data')
        lines.extend(['https://www.openstreetmap.org/copyright', 'https://openfreemap.org/', 'https://openmaptiles.org/',
                      source + 'tools/three/districts.py', ''])
        if kind == 'Client':
            lines.extend(['Made with Natural Earth.', source + 'tools/three/atlas.mjs', ''])
            guest = (ROOT / 'THIRD_PARTY_NOTICES.md').read_text(encoding='utf8').split('## Guest speech\n', 1)[1]
            lines.extend(['## Guest speech', guest.split('\n## ', 1)[0].strip().replace(
                '(packages/game-data/', '(' + source + 'packages/game-data/'), ''])
        app = {'type': 'application', 'name': f'Rush & Revenue Online Windows {kind}', 'version': tag, 'bom-ref': 'rro'}
        bom = {'bomFormat': 'CycloneDX', 'specVersion': '1.5', 'version': 1, 'metadata': {'component': app},
               'components': components, 'dependencies': [{'ref': 'rro', 'dependsOn': [c['bom-ref'] for c in components]}]}
        z.writestr('sbom.cdx.json', json.dumps(bom, indent=2, ensure_ascii=False) + '\n')
        z.writestr('THIRD_PARTY_NOTICES.md', '\n'.join(lines))


def verify_notices(z, kind):
    """Check the finished archive so future runtime additions cannot silently miss attribution."""
    notice = z.read('THIRD_PARTY_NOTICES.md').decode('utf8')
    bom = json.loads(z.read('sbom.cdx.json'))
    app = bom['metadata']['component']
    if (bom['bomFormat'] != 'CycloneDX' or not app['name'].endswith('Windows ' + kind)
            or app['version'] not in notice or not bom['components']):
        raise ValueError('Unexpected Windows software inventory')
    covered = set()
    for item in bom['components']:
        url = item['externalReferences'][0]['url']
        if item['name'] not in notice or url not in notice or not url.startswith('https://') or not item['licenses']:
            raise ValueError('Missing credits for ' + item['name'])
        if not item['properties'] and item['bom-ref'] != 'natural-earth':
            raise ValueError('No license files for ' + item['name'])
        for prop in item['properties']:
            if prop['value'] not in notice or z.getinfo(prop['value']).file_size < 100:
                raise ValueError('Missing license text for ' + item['name'])
        for file in item['components']:
            path = file['name']
            with z.open(path) as stream:
                sha = hashlib.file_digest(stream, 'sha256').hexdigest()
            if file['hashes'] != [{'alg': 'SHA-256', 'content': sha}]:
                raise ValueError('Inventory hash mismatch for ' + path)
            covered.add(path)
    runtime = {path for path in z.namelist() if path.lower().endswith(('.exe', '.dll', '.ttf'))
               or path.startswith(('licenses/', 'node_modules/', 'rtx-engine/'))}
    missing = runtime - covered
    if missing:
        raise ValueError('Missing software inventory entries for ' + ', '.join(sorted(missing)))
    print(f'{kind} credits verified for {len(bom["components"])} components and {len(covered)} files.')
