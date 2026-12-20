# Windows release operations

## Windows playtest channel

The [December 20 playtest](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) was published from `master` at [b825853](https://github.com/Maergoth/rro/commit/b8258538d66def92b3b265ed01026ce68c5f59a6). Both Windows packages passed the extracted-package checks. Publication tells us the files are available. Check the host separately to see which build is running.

| Who | First download | Getting an update |
| --- | --- | --- |
| Player | [RRO-Client.exe](https://github.com/Maergoth/rro/releases/download/playtest-50592022433-1/RRO-Client.exe) | Close the game, reopen the launcher and select **Play**. |
| Host | [RRO-Server.exe](https://github.com/Maergoth/rro/releases/download/playtest-50592022433-1/RRO-Server.exe) | Use **Restart** in the [server panel](SERVER_README.md) for a countdown and package update. Reopen the launcher to refresh the panel itself. |

Each EXE is a reusable downloader. On a new client choose an installation folder, optionally select **Create desktop shortcut**, then **Install & play**. The client adds a Start menu shortcut and saves the folder in `%LOCALAPPDATA%\RushRevenue\ClientLauncher\install-path.txt`. The default install is `%LOCALAPPDATA%\RushRevenue\Client`. Keep enough space for the old build, download and new extraction during an update.

### Publishing a gameplay update

1. Verify the current branch and working tree. Push work to `develop`, integrate on `test`, then promote the validated commit to `master`. Check the same commit passed Windows and Linux [CI](../.github/workflows/ci.yml) on both branches before promotion. The publication and CI jobs on `master` run independently.
2. [Publish Windows playtest](../.github/workflows/playtest-windows.yml) runs for game, data, packaging and workflow paths on `master`, or by manual dispatch on `master`. Documentation-only changes and a change solely to `config/public-world.json` do not trigger it. It stages the assets, imports the regular Godot 4.4.1 and pinned NVIDIA projects, and runs the [packager](../tools/three/share-windows.py). Missing verified NVIDIA runtime files fail the build.
3. Both apps run a self-test. The [package check](../tools/three/check-share-windows.py) extracts the ZIPs, boots a disposable world, checks both clients headlessly, and exercises administration, private notes, announcements and scheduled shutdown. This runs independently of rendered checks or any live Funnel.
4. Confirm publication of the unique prerelease `playtest-<run ID>-<attempt>`. Match the tag and target commit against the validated revision. Check that the two EXEs, optional CMD counterparts, `RRO-Launcher.ps1`, `RRO-Client-Windows.zip` and `RRO-Server-Windows.zip` are uploaded with SHA-256 digests. Use tag-specific download links. The GitHub latest stable release can point to a different distribution.
5. Report the client changes and server changes separately. Coordinate updates to both ends before testing shared features. Reopening the game alone leaves the host running its previous build.

### Update and recovery

The [native shell](../tools/three/ClientLauncher.cs) checks for a newer shell when opened. The [bootstrap](../tools/three/share-bootstrap.ps1) checks startup code, then the [updater](../tools/three/share-update.ps1) selects the newest published pair with both ZIP digests. It verifies the downloaded package against the GitHub digest before extraction. Offline checks can fall back to cached code and an installed build. Players still need a reachable world to log in.

`current.txt` identifies a marked installation under the selected root. The new client must reach the title menu or the server must publish the matching process ID before cleanup. If startup exits before confirmation, the updater restores the previous valid pointer when available. It leaves running builds, links, unrecognized top-level contents, saves and settings alone. A later successful launch retries eligible folders. Small launcher caches are separate from game builds.

**Known issue in b825853.** The server creates a top-level `logs` folder that the [retirement check](../tools/three/share-update.ps1) does not recognize. Previously launched server builds can therefore remain on disk after a successful update. The [retention test](../tests/update-retention.test.mjs) covers simulated installs. Back up the persistent world independently of the build directories.

### Graphics and world selection

The Windows playtest bundles regular Vulkan and OpenGL as well as the NVIDIA Vulkan build. The launcher honors the saved renderer in `%APPDATA%\Godot\app_userdata\Rush & Revenue Online\display.cfg`. Without a saved choice it prefers the NVIDIA build when installed and detected. A startup error before the title can fall back to regular Vulkan and then OpenGL. A runtime's presence alone does not guarantee hardware support for every setting.

The client reads [the world directory](../config/public-world.json) from `master`, with a wiki mirror and local cache as fallbacks. Players connect directly to the configured HTTPS origin. The directory has no gameplay or login traffic. See [host configuration and backups](SERVER_README.md).

## Version-tagged V1 distribution

The following sections apply to the separate `v<package version>` workflow and local `npm run release` builds. Its HTA/VBS controls, export layout and checksum manifest apply to those archives. The Windows playtest above uses different filenames, startup code and save paths. See [Linux builds](LINUX.md) for the archive attached to version tags.

## Artifact contract

| Artifact | Contents | Runtime status |
|---|---|---|
| `RRO-Standalone-Server-<version>-windows-x64.zip` | Compiled authority, game data, `ws`, pinned Node 24.14.0 x64 runtime, server control, config, notices | Runnable on supported Windows after extraction |
| `RRO-Game-Client-<version>-windows-x64.zip` | Real Godot Windows Desktop export and graphical launcher | Runnable; produced only when the export exists |
| `RRO-Godot-Client-Source-<version>.zip` | Godot project, assets, export preset, launcher source | Not runnable; intentionally emitted when no export exists |
| `RRO-GitHub-Source-<version>.zip` | Dev-friendly server/client/data/tests/tools/docs/workflows | Source; excludes dependencies, builds, saves, release output, and V0 legacy |
| `RRO-V2-AAA-Production-Plan-<version>.zip` | GDD, README, V1 gate, MoSCoW roadmap, Markdown/JSON backlog | Planning material |
| `SHA256SUMS.txt` | SHA-256 for each ZIP | Integrity metadata |
| `release-manifest.json` | Protocol, clean-break flag, size, hash, kind, and runnable truth | Machine-readable release inventory |

The server and game remain separate ZIPs. Never merge their installation folders in a published player release.

## Build gate

From a clean source checkout:

```bash
npm ci
npm run verify
```

`verify` validates generated content, the exact 20% world seed, the 4× clock, GDScript with zero errors/warnings, strict server types, HTTP/WebSocket integration, role work, guest challenges, and modular construction.

The release command also runs `npm run smoke:server`, which starts the compiled entry point against a temporary SQLite world, checks health, requests the same tokenized graceful stop used by Windows controls, verifies a clean exit, and proves its PID/control markers were removed.

For a runnable Windows game client, import and export with Godot 4.4.1 plus Windows templates:

```bash
godot --headless --path apps/client-godot --editor --quit
godot --headless --path apps/client-godot --export-release "Windows Desktop" "build/windows/Rush & Revenue Online.exe"
npm run release
```

Without the export at `apps/client-godot/build/windows/Rush & Revenue Online.exe`, `npm run release` emits the clearly labeled source-client archive and an explanatory `NATIVE_EXPORT_REQUIRED.txt`. It does not fabricate, rename, or copy a placeholder EXE.

## Version tag checks

[Release](../.github/workflows/release.yml) requires a unique `v` tag matching `package.json` on a commit reachable from `master`. The Windows job follows these steps.

1. Check out and install Node 24 dependencies with `npm ci`.
2. Run the full verification gate.
3. Install Godot 4.4.1 and its export templates.
4. Export the `Windows Desktop` preset.
5. Package all distinct artifacts.
6. Attach ZIPs and checksums to the tagged release.

The source archive includes these workflows so a team can move it into a normal GitHub repository without reverse-engineering the release process.

## Pinned server runtime

The standalone server bundles `node.exe` from `node-win-x64@24.14.0`. The packaging script downloads the exact npm tarball and refuses it unless its SHA-512 matches the pinned value. It then checks for a plausible Windows PE header and size before copying the executable.

`runtime\RUNTIME_SOURCE.txt` in the artifact records the package, version, and digest. The `ws` production module is copied beside the compiled server. No system Node installation or `npm install` is required for players.

The production readiness plan still calls for a generated SBOM, complete per-artifact license texts/source offers, antivirus scanning, provenance attestation and code signing.

## Graphical launch path

Server package:

- **RRO Server Control.hta** is the primary start/status/stop surface.
- **Start RRO Server.vbs** runs the pinned runtime hidden and waits for V1 health.
- **Stop RRO Server.vbs** requests token-authenticated graceful shutdown, then uses the exact recorded PID only as a fallback.

Game package:

- **Rush and Revenue Launcher.hta** checks server status and launches the game without a command prompt.
- **Play Rush and Revenue Online.vbs** launches the exported Godot executable.
- In a source-client archive, it can open a locally installed Godot editor; otherwise it explains that a native export is required.
- **Server Setup** detects a co-located development controller or directs the player to the separate server folder. It does not pretend a server control exists in the client ZIP.

The version-tagged V1 tools retain HTA/VBS. The V2 backlog tracks signing, accessibility, uninstallation, repair, crash reporting and service ownership.

## Player acceptance on Windows

Run this after packaging and before publishing:

1. extract the server and client into separate folders whose paths include spaces;
2. start the server using only the graphical controller;
3. confirm `/health` reports `rro.v1` and the expected content hash;
4. launch the real exported client from its graphical launcher;
5. sign up, relaunch, and log into the same persistent character;
6. complete a shared shift and a layout mutation;
7. close the client and confirm the server stays online;
8. stop through the controller and confirm health becomes unreachable;
9. confirm PID/control markers disappear and SQLite has no live writer;
10. immediately rename and delete a copy of the old extracted server folder;
11. restart from the retained folder and verify persistence;
12. verify ZIP hashes against `SHA256SUMS.txt`.

Do not call the client “runnable” until this native test has passed on each supported Windows version.

## Configuration and ports

The server reads `config\server.v1.json` and binds to `127.0.0.1:8788` by default. The Godot alpha defaults to the same origin. There is no V1 browser-client host and no port 4173.

For the shared Windows world, follow the [playtest host procedure](SERVER_README.md). The version-tagged local tools do not set up a public tunnel.

## Clean source boundary

The source package filter excludes:

- `node_modules/`, `dist/`, `release/`, local data/run/logs;
- Godot build output and SQLite/WAL/SHM files;
- recovered deliverables and the complete `legacy/` V0 audit tree.

This is intentional. The user requested a clean break, not old-client compatibility. Git history can preserve retired code without shipping it in the V1 developer source archive.
