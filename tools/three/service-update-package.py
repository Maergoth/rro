"""Offline standard-engine client and release indexes for the host upgrade check."""
import gzip
import hashlib
import json
from pathlib import Path
import sys
from zipfile import ZipFile

from windows_patch import index_bytes


def sha(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def asset(index_path):
    index = json.loads(gzip.decompress(index_path.read_bytes()))
    return dict(size=index['length'], digest='sha256:' + index['digest'],
                RroIndex=dict(digest='sha256:' + sha(index_path), browser_download_url=str(index_path)))


source, target = map(Path, sys.argv[1:])
previous = source.parent / 'RRO-Client-Windows.index.gz'
paths = {p.relative_to(source).as_posix(): p for p in (source / 'game').rglob('*') if p.is_file()}
paths['godot.exe'] = source / 'godot.exe'
for folder in ['scripts', 'runtime3d']:
    for path in (Path('apps/client-godot') / folder).iterdir():
        if path.suffix in ('.gd', '.gdshader', '.gdshaderinc') and path.name != 'streamline_watch.gd':
            paths[f'game/{folder}/{path.name}'] = path
for folder in ['assets/objects', '.godot/imported']:
    for path in (Path('apps/client-godot') / folder).glob('tokyo-*'):
        if path.is_file():
            paths[f'game/{folder}/{path.name}'] = path

candidate = target / 'candidate.zip'
with ZipFile(candidate, 'x') as package:
    package.writestr('rro-release.json', json.dumps(dict(tag='local', version='develop-local')))
    for name, path in sorted(paths.items()):
        package.write(path, name)
index = target / 'candidate.index.gz'
index.write_bytes(index_bytes(candidate, sha(candidate)))
result = dict(previous=asset(previous), candidate=dict(asset(index), browser_download_url=str(candidate)))
(target / 'packages.json').write_text(json.dumps(result))
