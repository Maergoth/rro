"""Restore the pinned, verified NVIDIA Windows runtime from upstream releases."""
import hashlib
import json
import shutil
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / 'run/rtx-release-sources'
ENGINE = ROOT / 'run/rtx-test/engine'
COMMIT = '49a825dc52c0f1892ff5ce5cdbbe7572c638d41a'
FILES = {
    'D3D12Core.dll': '560f9574372a52ab66ad95ee1222f1eb4c9f6161d8f6b7b025d89f684b07246c',
    'godot.windows.editor.x86_64.exe': '9aa8d1dd7c73197fab13947cf204ea07770696b4df46dfa38220fb7de3ccc480',
    'd3d12SDKLayers.dll': 'bcec9e1315fb4dbc767371926fb5eb8281de1b3ab1fb530a636b3c193a9a2bbd',
    'NvLowLatencyVk.dll': '2a77dc3e1c724b7eea5755be0ae7423752e79a2459fae72181a9f00e3507e5d6',
    'nvngx_dlss.dll': '22c4660249da5b352cde0ce4d95178c3761223dd6ac096d0b88e5c03d7a5cdd1',
    'nvngx_dlssg.dll': '5685c065e6c048f673d70f5dda5b23570c8570642e4e284216f59c2e85583016',
    'sl.common.dll': 'be50a4c89177abb3695de92c57cc41662bfb7598ec447707b0d6efb77256d977',
    'sl.dlss_g.dll': 'e07fd38310805e34265929d1999f33ed5566cf30176c082ca84ef63992f6c7d7',
    'sl.dlss.dll': '2dbee8cb45af3de640f98ee68b4955d1fd90e772784e843f00951ac53ab908f6',
    'sl.interposer.dll': 'c2397e96e35c1e78c0b351b0d2b070c6529ccc990f4cc73f04722db24dc2acce',
    'sl.pcl.dll': 'd6cd931f8db74978aa9159a41af288ae1480ffbeae59e64f4ea447074d861bc0',
    'sl.reflex.dll': '42c45991b8f2972d4f341d379bd9be093c408b59d01f22b338f505f476617cc5',
    'nvngx_dlss.license.txt': '3027f23ca5a46dd9cb8183fbd522983a86f64d7daac5982912bf9f214671f294',
    'reflex.license.txt': 'ebf83c07fb3b2939908c3795d887afde3161c89a28ba391724efc784ce1bdabe',
    'license.txt': '7b6f23e7d6f3ad6292f9308d2b42cdc3d82ae4e9b2abb55f230279d83bedd43d',
    '3rd-party-licenses.md': '4d5d9b8436d36cee01d27b7607634987618eef970b550f6b7ef03e82f9a6e473',
    'godot-license.txt': 'b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80',
    'godot-copyright.txt': 'ae6fcb9c74d09e10f5759718fc32eaada03837441749173be9088467dcd5177e',
}


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def present():
    return all((ENGINE / name).is_file() and digest(ENGINE / name) == expected for name, expected in FILES.items())


def download(url, filename, expected, cache=CACHE):
    path = cache / filename
    if path.is_file() and digest(path) == expected:
        return path
    request = urllib.request.Request(url, headers={'User-Agent': 'RRO-Windows-Build'})
    temporary = path.with_suffix(path.suffix + '.part')
    try:
        with urllib.request.urlopen(request, timeout=90) as response, temporary.open('wb') as out:
            shutil.copyfileobj(response, out, length=1024 * 1024)
        if digest(temporary) != expected:
            raise RuntimeError(f'Unexpected SHA-256 for {filename}')
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)
    return path


def extract(archive, name, target):
    with archive.open(name) as source, (ENGINE / target).open('wb') as output:
        shutil.copyfileobj(source, output, length=1024 * 1024)


def upstream():
    # GitHub's artifact API records the same digest. nightly.link exposes the
    # pinned artifact without requiring a cross-repository CI credential.
    engine = download('https://nightly.link/NVIDIA-RTX/godot/actions/runs/41390391716/windows-editor.zip',
                      'windows-editor.zip', 'd9ede72aaa9348692a8064a0686159dc6ff13c0577014df8c8deb0bcfd144367')
    sdk = download('https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.10.0/streamline-sdk-v2.10.0.zip',
                   'streamline-sdk.zip', 'b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0')
    with zipfile.ZipFile(engine) as z:
        for name in ('D3D12Core.dll', 'godot.windows.editor.x86_64.exe', 'd3d12SDKLayers.dll'):
            extract(z, name, name)
    with zipfile.ZipFile(sdk) as z:
        for name in FILES:
            if name in ('license.txt', '3rd-party-licenses.md'):
                extract(z, name, name)
            elif 'bin/x64/' + name in z.namelist():
                extract(z, 'bin/x64/' + name, name)
    for name, source in [('godot-license.txt', 'LICENSE.txt'), ('godot-copyright.txt', 'COPYRIGHT.txt')]:
        path = download(f'https://raw.githubusercontent.com/NVIDIA-RTX/godot/{COMMIT}/{source}', name, FILES[name])
        shutil.copyfile(path, ENGINE / name)


def previous_release():
    # Preserve reproducibility after upstream CI artifacts expire. The engine
    # bytes must still match every pinned file hash, regardless of transport.
    request = urllib.request.Request('https://api.github.com/repos/Maergoth/rro/releases?per_page=10', headers={'User-Agent': 'RRO-Windows-Build'})
    with urllib.request.urlopen(request, timeout=30) as response:
        releases = json.load(response)
    for release in releases:
        if release.get('draft'):
            continue
        for asset in release.get('assets', []):
            expected = asset.get('digest') or ''
            if asset.get('name') != 'RRO-Client-Windows.zip' or not expected.startswith('sha256:'):
                continue
            path = download(asset['browser_download_url'], 'previous-client.zip', expected[7:])
            with zipfile.ZipFile(path) as archive:
                if not all('rtx-engine/' + name in archive.namelist() for name in FILES):
                    continue
                for name in FILES:
                    extract(archive, 'rtx-engine/' + name, name)
                if present():
                    return
    raise RuntimeError('No previous client release contains the pinned NVIDIA runtime')


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    ENGINE.mkdir(parents=True, exist_ok=True)
    if not present():
        try:
            upstream()
        except Exception as error:
            print(f'Upstream runtime unavailable ({type(error).__name__}); trying the last published client.', file=sys.stderr)
            previous_release()
    if not present():
        raise RuntimeError('NVIDIA runtime failed verification')
    print('Verified NVIDIA Godot and Streamline production runtime.')


if __name__ == '__main__':
    main()
