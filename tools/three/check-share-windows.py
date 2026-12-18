"""Smoke-test the actual Windows release archives with a disposable world."""
import json
import os
import socket
import subprocess
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

RELEASE = Path(__file__).resolve().parents[2] / 'release/share-windows'


def unpack(name, target):
    with zipfile.ZipFile(RELEASE / f'RRO-{name}-Windows.zip') as archive:
        archive.extractall(target)


with tempfile.TemporaryDirectory(prefix='rro-windows-smoke-') as temporary:
    root = Path(temporary)
    client, server = root / 'client', root / 'server'
    unpack('Client', client)
    unpack('Server', server)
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
            print('Packaged server healthy:', health['contentHash'])

            client_log = root / 'client.log'
            result = subprocess.run([str(client / 'godot.exe'), '--headless', '--path', str(client / 'game'),
                                     '--quit-after', '120', '--log-file', str(client_log)],
                                    cwd=client, env=environment, timeout=90)
            details = client_log.read_text(encoding='utf8', errors='replace')
            assert result.returncode == 0 and 'Title menu ready' in details and 'SCRIPT ERROR' not in details, details
            print('Packaged client reached its title screen.')
            token = (server / 'run/rro-control.token').read_text().strip()
            def call(path, body=None, headers=None):
                request = urllib.request.Request(url + path, method='GET' if body is None else 'POST',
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
            before = call('/v1/character/check-in', {'location': 'District test'}, auth)
            roster = call('/v1/local-admin/players', headers=control)['players']
            assert any(p['id'] == player_id and p['location'] == 'District test' for p in roster), roster
            for action, amount in [('money', 50000), ('skills', 5), ('respawn', 0)]:
                call('/v1/local-admin/player-action', dict(id=player_id, action=action, amount=amount), control)
            after = call('/v1/character/check-in', {'location': 'District test'}, auth)
            assert after['cashCents'] == before['cashCents'] + 50000 and after['skillPoints'] == before['skillPoints'] + 5 and after['respawn'], after
            acknowledged = call('/v1/character/check-in', {'location': 'Home', 'respawnAck': after['respawn']}, auth)
            assert acknowledged['respawn'] is None, acknowledged
            print('Local player administration verified: authentication, listing, money, skills and return-home delivery.')
            request = urllib.request.Request(url + '/v1/local-admin/shutdown', method='POST',
                                             headers={'x-rro-control-token': token})
            with urllib.request.urlopen(request, timeout=5) as response:
                assert response.status == 202
            assert process.wait(timeout=20) == 0
        except Exception:
            print(server_log.read_text(encoding='utf8', errors='replace'))
            raise
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=20)
