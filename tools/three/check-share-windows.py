"""Smoke-test the actual Windows release archives with a disposable world."""
import argparse
import gzip
import hashlib
import json
import os
import socket
import subprocess
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path
from windows_notices import verify_notices
from windows_patch import index_bytes

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--out', type=Path, default=Path(__file__).resolve().parents[2] / 'release/share-windows')
parser.add_argument('--notices-only', action='store_true', help='Check software inventories and launcher credits only')
args = parser.parse_args()
RELEASE = args.out.resolve()


def unpack(name, target):
    path = RELEASE / f'RRO-{name}-Windows.zip'
    metadata = json.loads((RELEASE / f'{name.lower()}-metadata.json').read_text(encoding='utf8'))
    with path.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if digest != metadata.pop('digest') or gzip.decompress(path.with_suffix('.index.gz').read_bytes()) != gzip.decompress(index_bytes(path, digest)):
        raise ValueError(f'{name} update index does not match the archive')
    with zipfile.ZipFile(path) as archive:
        if json.loads(archive.read('rro-release.json')) != metadata:
            raise ValueError(f'{name} release stamp disagrees with its launcher')
        verify_notices(archive, name)
        docs = [p for p in archive.namelist() if p.endswith(('.md', '.txt', '/LICENSE', 'sbom.cdx.json', 'rro-release.json'))]
        archive.extractall(target, members=docs if args.notices_only else None)
    subprocess.run([str(RELEASE / f'RRO-{name}.exe'), '--self-test', str(target)], check=True, timeout=30)
    return metadata


with tempfile.TemporaryDirectory(prefix='rro-windows-smoke-') as temporary:
    root = Path(temporary)
    client, server = root / 'client', root / 'server'
    release = unpack('Client', client)
    if release != unpack('Server', server):
        raise ValueError('Client and server must ship under the same tag and version')
    print('Matched launcher and package versions:', release)
    if args.notices_only:
        raise SystemExit(0)
    with socket.socket() as reservation:
        reservation.bind(('127.0.0.1', 0))
        port = reservation.getsockname()[1]
    url = f'http://127.0.0.1:{port}'
    config_path = server / 'config.json'
    settings = json.loads(config_path.read_text())
    settings.update(host='127.0.0.1', port=port, database=str(root / 'smoke.sqlite'))
    config_path.write_text(json.dumps(settings))
    profile = root / 'profile'
    profile.mkdir()
    environment = dict(os.environ, RRO_V1_CONFIG=str(config_path), RRO_REMOTE_WORLD=url,
                       APPDATA=str(profile), LOCALAPPDATA=str(profile))
    server_log = root / 'server.log'
    with server_log.open('w', encoding='utf8') as log:
        process = subprocess.Popen([str(server / 'node.exe'), '--no-warnings', 'app/index.js'],
                                   cwd=server, env=environment, stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 45
            while True:
                if process.poll() is not None:
                    raise RuntimeError('Packaged server exited during startup')
                try:
                    with urllib.request.urlopen(url + '/health', timeout=2) as response:
                        health = json.load(response)
                    break
                except OSError:
                    if time.monotonic() >= deadline:
                        raise RuntimeError('Packaged server failed its health check')
                    time.sleep(.25)
            assert health['ok'] and health['protocol'] == 'rro.v1', health
            assert health['build'] == release['version'].split('+build.')[-1], health
            print('Packaged server healthy:', health['build'], health['contentHash'])

            client_log = root / 'client.log'
            result = subprocess.run([str(client / 'godot.exe'), '--headless', '--path', str(client / 'game'),
                                     '--quit-after', '120', '--log-file', str(client_log)],
                                    cwd=client, env=environment, timeout=90)
            details = client_log.read_text(encoding='utf8', errors='replace')
            assert result.returncode == 0 and 'Title menu ready' in details and 'SCRIPT ERROR' not in details, details
            print('Packaged client reached its title screen.')
            # Exercise the same preparation function used by the Windows app.
            rtx_environment = dict(environment, RRO_KIND='Client', RRO_UPDATE_LIBRARY='1',
                                   RRO_CLIENT_ROOT=str(client), RRO_TEST_BUILD=str(client),
                                   RRO_TEST_UPDATER=str(RELEASE / 'RRO-Launcher.ps1'))
            rtx_log = root / 'rtx-client.log'
            rtx_environment['RRO_TEST_LOG'] = str(rtx_log)
            result = subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-Command', r"""
                . $env:RRO_TEST_UPDATER
                if (!(Test-RTXRuntime $env:RRO_TEST_BUILD)) { throw "Missing NVIDIA runtime" }
                $game = Initialize-RTXProject $env:RRO_TEST_BUILD
                $exe = Join-Path $env:RRO_TEST_BUILD 'rtx-engine\godot.windows.editor.x86_64.exe'
                $info = New-ClientStartInfo $exe $game 'forward_plus' 'vulkan' $env:RRO_TEST_LOG
                if ($info.UseShellExecute -or !$info.CreateNoWindow) { throw "Unexpected NVIDIA console" }
                $info.Arguments += ' --headless --quit-after 120'
                $process = [Diagnostics.Process]::Start($info)
                if (!$process.WaitForExit(120000)) { $process.Kill(); throw "NVIDIA launch stalled" }
                exit $process.ExitCode
            """], env=rtx_environment, check=True, timeout=240)
            details = rtx_log.read_text(encoding='utf8', errors='replace')
            assert result.returncode == 0 and 'Title menu ready' in details and 'SCRIPT ERROR' not in details, details
            print('Packaged NVIDIA Vulkan client reached its title screen headlessly.')
            token = (server / 'run/rro-control.token').read_text().strip()
            def call(path, body=None, headers=None, method=None):
                request = urllib.request.Request(url + path, method=method or ('GET' if body is None else 'POST'),
                    headers={'content-type': 'application/json', **(headers or {})},
                    data=None if body is None else json.dumps(body).encode())
                with urllib.request.urlopen(request, timeout=5) as response:
                    return json.load(response)

            control = {'x-rro-control-token': token}
            try:
                call('/v1/local-admin/players')
                raise AssertionError('Unauthenticated player listing accepted')
            except urllib.error.HTTPError as error:
                assert error.code == 403
            signup = call('/v1/auth/signup', dict(username='paneltest', email='panel@example.invalid',
                displayName='Panel Tester', password='TestPassword123!'))
            player_id = signup['account']['characterId']
            auth = {'authorization': 'Bearer ' + signup['sessionToken']}
            note_path = '/v1/character/notepad'
            empty = call(note_path, headers=auth)
            assert empty['revision'] == 0 and empty['pages'] == [[]], empty
            notes = dict(characterId=player_id, revision=0, page=1,
                         pages=[[{'x': 10, 'y': 28, 'text': 'Table 8 · two teas'}], [{'ink': [2, 3, 4, 5]}]])
            saved = call(note_path, notes, auth, 'PUT')
            assert saved['revision'] == 1 and saved['pages'] == notes['pages'], saved
            assert call(note_path, notes, auth, 'PUT') == saved  # safe retry after interrupted response
            separate = call('/v1/auth/signup', dict(username='othernotes', email='notes@example.invalid', password='TestPassword123!'))
            assert separate['account']['displayName'] == ''
            other_auth = {'authorization': 'Bearer ' + separate['sessionToken']}
            assert call(note_path, headers=other_auth)['pages'] == [[]]
            for payload, headers in [(dict(notes, pages=[[]], page=0), auth), (notes, other_auth)]:
                try:
                    call(note_path, payload, headers, 'PUT')
                    raise AssertionError('Conflicting or cross-character notepad write accepted')
                except urllib.error.HTTPError as error:
                    assert error.code == 409
            before = call('/v1/character/check-in', {'location': 'District test'}, auth)
            announcement = call('/v1/local-admin/announce', {'message':'Server announcement test'}, control)
            assert announcement['announcements'][-1]['message'] == 'Server announcement test'
            scheduled = call('/v1/local-admin/restart', {'seconds':60,'reason':'Test countdown'}, control)
            assert scheduled['restart']['deadline'] - scheduled['serverTime'] >= 59000
            checkin = call('/v1/character/check-in', {'location':'District test'}, auth)
            assert checkin['notices']['restart']['id'] == scheduled['restart']['id']
            assert checkin['notices']['announcements'][-1]['message'] == 'Server announcement test'
            assert call('/v1/local-admin/cancel-restart', {}, control)['restart'] is None
            assert call('/v1/world/notices',headers=auth)['restart'] is None
            roster = call('/v1/local-admin/players', headers=control)['players']
            assert any(p['id'] == player_id and p['location'] == 'District test' for p in roster), roster
            for action, amount in [('money', 50000), ('skills', 5), ('respawn', 0)]:
                call('/v1/local-admin/player-action', dict(id=player_id, action=action, amount=amount), control)
            after = call('/v1/character/check-in', {'location': 'District test'}, auth)
            assert after['cashCents'] == before['cashCents'] + 50000 and after['skillPoints'] == before['skillPoints'] + 5 and after['respawn'], after
            acknowledged = call('/v1/character/check-in', {'location': 'Home', 'respawnAck': after['respawn']}, auth)
            assert acknowledged['respawn'] is None, acknowledged
            def rejected(path, body, headers, status):
                try:
                    call(path, body, headers)
                    raise AssertionError(f'{path} unexpectedly succeeded')
                except urllib.error.HTTPError as error:
                    assert error.code == status

            account_id = signup['account']['id']
            call('/v1/local-admin/player-action', dict(id=player_id, accountId=account_id, action='kick'), control)
            rejected('/v1/character/check-in', {'location': 'Home'}, auth, 401)
            offline = call('/v1/local-admin/accounts?search=paneltest&page=0', headers=control)['players']
            assert len(offline) == 1 and offline[0]['id'] == player_id and not offline[0]['online'], offline
            call('/v1/local-admin/player-action', dict(id=player_id, accountId=account_id, action='money', amount=3000), control)
            call('/v1/local-admin/player-action', dict(id=player_id, accountId=account_id, action='skills', amount=3), control)
            call('/v1/local-admin/player-action', dict(id=player_id, accountId=account_id, action='ban', reason='Moderation smoke test'), control)
            credentials = dict(login='paneltest', password='TestPassword123!')
            rejected('/v1/auth/login', credentials, {}, 403)
            banned = call('/v1/local-admin/accounts?search=paneltest', headers=control)['players'][0]
            assert banned['banned'] and banned['banReason'] == 'Moderation smoke test', banned
            call('/v1/local-admin/player-action', dict(accountId=account_id, action='unban'), control)
            new_login = call('/v1/auth/login', credentials)
            new_auth = {'authorization': 'Bearer ' + new_login['sessionToken']}
            assert call(note_path, headers=new_auth) == saved
            grants = call('/v1/character/check-in', {'location': 'Home'}, new_auth)
            assert grants['cashCents'] == after['cashCents'] + 3000 and grants['skillPoints'] == after['skillPoints'] + 3, grants
            rejected('/v1/character/check-in', {'location': 'Home'}, auth, 401)
            call('/v1/local-admin/player-action', dict(accountId=account_id, action='ban', reason='Live moderation test'), control)
            rejected('/v1/character/check-in', {'location': 'Home'}, new_auth, 401)
            rejected('/v1/local-admin/accounts?search=paneltest', None, {}, 403)
            print('Local player administration verified: authentication, listing, money, skills and return-home delivery.')
            print('Moderation verified: kick, offline grants, ban, unban, session revocation and protected account search.')
            print('Notepad verified: authenticated server storage, private character pages, drawing, retry and conflict handling.')
            print('Announcement, player countdown and cancellation verified.')
            rejected('/v1/local-admin/announce', {'message':'Unauthorized'}, {}, 403)
            final = call('/v1/local-admin/restart', {'seconds':30,'reason':'Scheduled graceful shutdown test'}, control)
            assert final['restart'] and process.poll() is None
            assert process.wait(timeout=50) == 0
            print('Scheduled restart completed graceful server shutdown.')
        except Exception:
            print(server_log.read_text(encoding='utf8', errors='replace'))
            raise
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=20)
