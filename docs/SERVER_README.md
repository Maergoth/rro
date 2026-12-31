# Rush & Revenue Online server guide

## Windows playtest host

Use [RRO-Server.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Server.exe) on the machine hosting the shared world. Players use [RRO-Client.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Client.exe). Both launchers check GitHub for updates and apply indexed patches in place. The host bundles Node and the client bundles Godot. See [Windows release operations](WINDOWS_RELEASES.md) for installation and version checks.

For version checks, compare the running world with the selected release using [Comparing versions](WINDOWS_RELEASES.md#comparing-versions). An updated launcher can still be hosting an earlier world.

### Start, update and stop a shared world

1. Open **RRO-Server.exe**. The panel checks for updates and starts the world automatically if it is stopped. Allow the Tailscale installer, sign in and approve Funnel if prompted on first use. The launcher reapplies the background HTTPS route to the configured local port on each public start.
2. Check **World online** and the public address. Compare the address with [the directory on master](https://github.com/Maergoth/rro/blob/master/config/public-world.json) on first setup or after changing hosts. A mismatch requires a directory update before automatic connections go to the new address. The panel also saves the address in `world\public-address.txt`.
3. Keep the panel open. Closing it requests a server stop. **Announce** sends a message. **Restart** schedules a 30–600 second countdown, saves, stops and starts with the newest available package. **Cancel restart** clears a pending countdown. A GitHub publication alone leaves a running world untouched. Players reopen their launchers to update.
4. For maintenance or a backup, select **Stop** and wait for **World stopped**. Use **Start** to bring it back. The background Funnel route can outlive the game process. Reserve its port for this world.

The Windows client resolves the public origin from GitHub, with a wiki mirror and cached address as fallbacks. Login, service, character data and real-time connections go through the HTTPS tunnel to the host. Players do not need Tailscale. The normal host setup creates a public endpoint even though the game process listens on loopback. For a private developer world use the [source instructions](#developer-operation). The optional server CMD's `--local` skips tunnel setup but uses the stored bind address, which may be `0.0.0.0`.

### Remote server dashboard

Remote access starts disabled. On the laptop, open the current **RRO-Server.exe**, sign in to Tailscale with your own account, and let the first server installation finish. Select **Remote**. If you already use the private dashboard, it stays private after the update. Choose **Change access** to switch modes.

- **Browser sign-in** works from a modern browser without installing Tailscale on the visiting device. Choose a separate admin username and a unique password of 16–128 characters, or click **Generate**. Save the login in your password manager and select **Enable browser sign-in**. This publishes an internet-accessible HTTPS sign-in page using [Tailscale Funnel](https://tailscale.com/docs/features/tailscale-funnel) on port 10000. Anyone with these credentials can administer the world and its player accounts. Keep them separate from your game login.
- **Private Tailscale access** uses [Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve) on HTTPS port 8443. You must be signed in to Tailscale on both devices as the same user. Keep port 8443 private.

Once the launcher says the dashboard is ready, open **Remote** again and select **Copy link**. Open the link on your phone or computer. Keep the laptop awake, connected and signed in with the Windows server panel open. The game keeps its existing public address on port 443. Never forward the local dashboard port.

Browser sign-in keeps a salted password verifier on the laptop. Failed attempts are rate limited. The session lives in the current tab’s memory and lasts up to 8 hours from sign-in, even when idle. Reloading the page requires a fresh login. Use **Sign out** when done. To reset the password, use **Remote → Change access** on the laptop. Saving new settings, choosing **Disable** or closing the launcher ends all active sessions. An enabled dashboard reconnects the next time the launcher starts.

You can see world status, version, performance history, logs and player accounts. Search offline accounts, issue grants, return a player home, kick, ban, unban or send an announcement. Review the target and amount before confirming. If a command times out, check its result before repeating it, especially for grants.

**Restart & update** gives players 30–600 seconds of notice. You can cancel during the countdown. After the world saves and exits, the Windows panel checks for a new server launcher, then starts the world with the latest available game package. **Stop** leaves the dashboard running. **Start server** also checks both updates. An update to the launcher briefly disconnects the dashboard and ends browser sessions. Reopen the same link and sign in again. Your saved login and access mode stay on the laptop.

The panel shows **World** and **Launcher** builds separately. If a launcher download fails verification or a replacement fails its startup check, the installed launcher continues. Check the header and startup log, then retry once GitHub is reachable. A launcher already running build 35.1 or 36.1 with Remote enabled can pick up the new panel on its next online restart through the verified startup script. If the laptop is asleep, the panel is closed, or initial Tailscale authorization is required, restore host access on the laptop first.

If the Tailscale owner or DNS name changes, disable Remote and set it up again. For connection problems, check [Tailscale Serve status](https://tailscale.com/docs/reference/tailscale-cli/serve) on the host. The launcher refuses to replace a conflicting route. Keep the host and its local software trusted. World files, backup operations and the game control token stay on the laptop.

### Players, logs and saves

* **Bring car** in the Windows player list and the browser dashboard parks the connected character’s selected car in a free public lot or curb bay within 110 metres. The player stays on foot and pays nothing. Ask them to leave any shared ride or test drive and return the fuel nozzle or charging cable first. Confirm the character before using this command. The server reports the distance and records the delivery in its log. If there is no safe space, the car stays put.
* Players can also request a paid tow from their phone to Relay or their current home in the same region. Home delivery tries the player’s garage first, then nearby public parking. Automatic curb assignments leave occupied homes and businesses clear on their side of the street.

* **Players & accounts** shows connected players and their locations. **All accounts** also searches offline records. Select a row to grant money to its account, grant skill points to a character or ban or unban the account. **Kick account** and **Return home** require a connected player. Confirm the account and character before applying a grant. Characters share a wallet.
* **Performance** charts samples from the running server, including CPU use, memory, tick time, peak delay and outbound traffic. **Live logs** switches between the server log, hitch reports and startup output. A 40 ms pause is worth investigating even when a one-second tick finishes on time. See [the measured limits](performance/DEC20-SOAK.md).
* **World files** opens `%LOCALAPPDATA%\RushRevenue\Server\world`. With the server stopped, back up the complete folder, including `rro-v1.sqlite`, any sidecars and `config.json`. Restore a consistent copy while stopped. A custom database path needs its own backup. Accounts, characters, closed notepad saves and gameplay state live on this host. Keep the data private.
* The active build is named by `%LOCALAPPDATA%\RushRevenue\Server\current.txt`. Its `logs` folder holds `server.log`, `server-hitches.jsonl` and `server-capacity.jsonl`. Its `run` folder contains the PID and local control token. Never share this token. Use **Open logs** to locate diagnostics.
* With the [updated launcher](WINDOWS_RELEASES.md#update-and-recovery), look under `%LOCALAPPDATA%\RushRevenue\Server\log-history` for logs from retired builds. The archive includes rotated reports. Unrecognized content or a blocked archive move leaves the old installation in place. The launcher keeps these logs until you remove them.
* **Credits** in the updated server panel shows sources, licenses and the [software inventory](WINDOWS_RELEASES.md#package-credits-and-software-inventories) for the installed package.

The playtest launcher copies a default configuration to `world\config.json` only when missing. The default database path `../world/rro-v1.sqlite` resolves from the active build folder. A public start writes `world\public-runtime.json` with a loopback bind and forwards the configured port, normally 8788. Edit the persistent config while stopped. The generated runtime copy is replaced at startup.

## Version-tagged standalone ZIP

These instructions apply to `RRO-Standalone-Server-<version>-windows-x64.zip` from the separate V1 release workflow. This local distribution includes protocol `rro.v1`, a pinned Node.js 24.14.0 runtime, the compiled server, WebSocket dependency, game data and HTA/VBS controls. It excludes the client and has no V0 importer. Its folder layout differs from the shared playtest host.

## Start and stop on Windows

1. Extract the complete ZIP to a normal writable folder. Do not run it inside the ZIP viewer.
2. Double-click **RRO Server Control.hta**.
3. Select **Start server**. The runtime starts hidden and the status changes to online.
4. Leave the server running while playing. The HTA window itself may be closed.
5. Select **Stop gracefully** before backing up, moving, updating, or deleting the folder.

`Start RRO Server.vbs` and `Stop RRO Server.vbs` provide the same console-free actions. The normal stop path uses a loopback-only, per-process control token. It closes the live simulation, WebSockets, HTTP listener, and SQLite before exiting. Only if that endpoint cannot be reached does the stop script target the exact PID recorded by this installation.

Do not end every `node.exe` process on the machine. The supplied fallback targets only `run\rro-server.pid`.

## Files created at runtime

Before updating, stop the server and back up the entire data directory with its matching content and executable. Follow [world recovery](WORLD_RECOVERY.md) for the revision checks, read-only report and rollback rehearsal. Starting with Alpha 2, the server reports database checks in `logs/server.log` under `server.world-audit`.

| Path | Meaning | Backup? |
|---|---|---|
| `data\rro-v1.sqlite` | Persistent accounts, characters, world, restaurants, shifts, layouts, progression, and economy | Yes |
| `data\rro-v1.sqlite-wal` / `-shm` | SQLite write-ahead state while the server is running | Never copy alone |
| `logs\server.log` | Timestamped startup, shutdown, and runtime diagnostics | Optional |
| `run\rro-server.pid` | Exact process ID for this run | No |
| `run\rro-control.token` | Random local graceful-control secret for this run | No; never share |

To back up, stop gracefully and copy the whole `data` folder. To restore this alpha line, stop the server, keep a safety copy, and restore a complete mutually consistent `data` folder from the same V1 schema/content line.

Deleting `data\rro-v1.sqlite` while stopped intentionally creates a brand-new world on the next start. There is no V0 importer.

## Configuration

The standalone ZIP and source checkout use `config\server.v1.json` by default.

```json
{
  "host": "127.0.0.1",
  "port": 8788,
  "database": "data/rro-v1.sqlite",
  "tickRate": 1,
  "snapshotRate": 1,
  "estimateNpcRivals": true,
  "logLevel": "info"
}
```

- Keep `host` on `127.0.0.1` for a private local world.
- `tickRate` accepts 1–30 Hz. The normal world ticks once per second. Modern clients can send actions into 50 ms windows with 150 ms of grace. Local walking is sampled at 60 Hz. See the [realtime contract](ARCHITECTURE.md#realtime-contract).
- `snapshotRate` must be at least 1 and no greater than `tickRate`.
- Match the client origin and any control scripts to the chosen port.
- `estimateNpcRivals` enables estimates for idle rivals. Full service runs on demand. A legacy `autoOpenNpcShifts: false` disables estimates if the newer option is absent.

The standalone ZIP defaults to one trusted machine. Use the playtest host above for the configured shared world. Distributed hosting, account recovery and production security review remain separate work.

## Health and diagnosis

Check local health on the configured port. The default address is

```text
http://127.0.0.1:8788/health
```

A healthy response contains `ok: true`, protocol `rro.v1`, schema version, content hash and uptime. Windows packages built after 46.1 also return the running world's `build` number. The server reads it once from its own release stamp at startup. Source runs and unreadable stamps report `null`. Earlier releases omit this field. A content hash can stay the same across different builds.

For the standalone ZIP, use this startup checklist.

1. Confirm the ZIP was fully extracted.
2. Check for `runtime\node.exe`, `app\server\index.js`, `packages\game-data` and `config\server.v1.json`.
3. Confirm the configured port is free.
4. Read the final entries in `logs\server.log`.
5. Use **Stop gracefully**, then start once more.
6. Keep `data` and re-extract the remaining package if runtime files are damaged.

After a successful stop, the health endpoint must be unreachable and the two files under `run\` must disappear. At that point the old extracted folder can be renamed or deleted.

## Developer operation

Use Node.js 24 or newer from the source tree. These commands start a local developer host.

```bash
npm ci
npm run verify
npm run dev:server
```

Set `RRO_V1_CONFIG` to an alternate JSON file with a separate database and port for an isolated world. Relative database paths resolve from the server's working directory. For a disposable test use `:memory:` through the server APIs. Point a source client at an explicit origin via `world.cfg` as described in [operations](OPERATIONS.md#play-the-first-loop).

## Security boundary

- Passwords use salted scrypt derivation.
- SQLite stores SHA-256 digests of session tokens. Keep raw tokens private.
- Sessions expire and logout revokes the token.
- Gameplay APIs require a bearer session except health, signup, login, and the content manifest.
- The default JSON request limit is 256 KiB. Incoming WebSocket messages are limited to 64 KiB.
- Realtime clients must authenticate within five seconds. The server limits messages and commands separately to 64 each per second.
- Money, movement resolution, layout legality, tasks, scores, incidents, reviews, and progression remain server-owned.

The shared playtest host retains the same server authority. Treat its public endpoint and every host backup as sensitive. The V1 release gate and Alpha 2 (0.2) backlog track production readiness separately.

## Distribution integrity

For a version-tagged ZIP, the release manifest and `SHA256SUMS.txt` identify the server build. `runtime\RUNTIME_SOURCE.txt` records the pinned Node runtime source package and verified tarball SHA-512. The playtest launchers use the digests on the individual GitHub assets.
