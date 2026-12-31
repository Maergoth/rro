# Windows release operations

## Windows playtest channel

The following links use the reusable [Build 46.1 launchers](https://github.com/Maergoth/rro/releases/tag/playtest-52886699490-1). They update themselves from the newest complete Windows release on GitHub. Check the host separately to see which build is running.

| Who | First download | Getting an update |
| --- | --- | --- |
| Player | [RRO-Client.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Client.exe) | Close the game and reopen the launcher. Saved installations start five seconds after updates finish by default. |
| Host | [RRO-Server.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Server.exe) | Use **Restart** in the [server panel](SERVER_README.md) for a countdown and package update. Reopen the launcher to refresh the panel itself. |

Each EXE is a reusable downloader. On a new client choose an installation folder, optionally select **Create desktop shortcut**, then **Install & play**. The client adds a Start menu shortcut and saves the folder in `%LOCALAPPDATA%\RushRevenue\ClientLauncher\install-path.txt`. The default install is `%LOCALAPPDATA%\RushRevenue\Client`.

For a complete saved installation with automatic launch enabled, the launcher checks for and installs launcher and game updates, looks up the world and prepares graphics. It then starts the five-second countdown. **Play** or timer expiry starts the prepared game without another update check. **Cancel** or **Esc** stops the timer and leaves the game ready for **Play** in the same session. Editing the installation folder, opening credits or starting a repair also stops the timer. Closing before the game starts leaves the normal rollback protection in place.

To manage a saved client, open **Rush & Revenue Online Settings** from Start, hold **Shift** while opening the launcher, or run `RRO-Client.exe --settings`. Clear **Launch automatically on open** to wait for **Play** on future launches. Choose **Full file scan** to check the installed files against the latest release, repair damage and stay in the launcher. This requires a connection to GitHub. It also verifies the shared NVIDIA copies if present.

### Comparing versions

Read the top right of either launcher. Both show the game version from `package.json` and the same Windows build number. For example, **v0.3.0-alpha.3 · Build 46.1** means workflow run number 46, attempt 1. A retry becomes 46.2. Client-only and server-only changes both rebuild the pair. The GitHub release title and the Windows Product version use the equivalent `0.3.0-alpha.3+build.46.1`. The longer release tag uses the run ID.

An additional **Installed** or **Running** line means the launcher and local package differ, or the older package predates version stamps. Restart the world through the panel and reopen the client to apply updates. Publishing alone leaves a running world on its current version.

The world code after 46.1 reads the server's own `rro-release.json` when it starts. The `build` field of `GET /health` is the running build number, such as `"46.1"`, or `null` if the stamp is missing or malformed. The published 46.1 response omits this field. An online status alone cannot identify the running build. After an approved update compare the health response with **Running** in the panel and join with the matching client.

### Rehearse a clean installation

In GitHub Actions select **Publish Windows playtest → Run workflow** and explicitly choose **develop** or **test**. The equivalent command for development is `gh workflow run playtest-windows.yml --ref develop`. The read-only rehearsal builds the packages with the [same build steps](../.github/actions/build-windows/action.yml) as production, boots the extracted clients headlessly, then tests a fresh install, a failed update and recovery. Only the **Check Windows installation and recovery** job should run. The ZIPs stay on the temporary Windows runner.

**Selecting master publishes a release.** The rehearsal and release jobs use separate branch conditions and concurrency groups.

### Publishing a gameplay update

1. Verify the current branch and working tree. Push work to `develop`, fast-forward `test`, then promote the validated commit to `master`. Wait for successful [CI](../.github/workflows/ci.yml) on both `develop` and `test` before pushing to `master`. The CI summary explains the selected checks or links to the run that passed them. A new merge commit needs its own checks. Publication on `master` runs independently.
2. [Publish Windows playtest](../.github/workflows/playtest-windows.yml) runs for game, data, packaging and workflow paths on `master`, or by manual dispatch on `master`. Documentation-only changes and a change solely to `config/public-world.json` do not trigger it. It stages the assets, imports the regular Godot 4.4.1 and pinned NVIDIA projects, and runs the [packager](../tools/three/share-windows.py). Missing verified NVIDIA runtime files fail the build.
3. Both apps run a self-test. The [package check](../tools/three/check-share-windows.py) extracts the ZIPs, boots a disposable world, checks both clients headlessly, and exercises administration, private notes, announcements and scheduled shutdown. This runs independently of rendered checks or any live Funnel.
4. Confirm publication of the unique prerelease `playtest-<run ID>-<attempt>`. Match the tag and target commit against the validated revision. Check that both EXEs, the CMD counterparts, `RRO-Launcher.ps1`, both Windows ZIPs and their two `.index.gz` files are uploaded with SHA-256 digests. Use tag-specific download links. The GitHub latest stable release can point to a different distribution.
5. Report the client changes and server changes separately. Coordinate updates to both ends before testing shared features. Reopening the game alone leaves the host running its previous build.

### Checking restaurant gameplay in a Windows client ZIP

On Windows, run `python tools/three/check-packaged-client.py --archive release/share-windows/RRO-Client-Windows.zip` against a trusted build. The check runs the engines from the ZIP. Use a matching checkout with the server compiled so the offline fixture can produce prep and service snapshots.

To test local changes before packaging a release, omit `--archive`. With both engines available in the [Windows build locations](../.github/actions/build-windows/action.yml), the command stages the models, imports both projects and creates a temporary client ZIP under `run/`. It skips the launchers, server package and publication.

Both modes test the extracted games headlessly with temporary profiles. They replay the shift HUD through clock-out and exercise bar tools, tickets, guest service, seats, material maps, lights, shadows and sound events. Check rendered appearance, audible mixing and multiplayer behavior separately.

### How GitHub selects checks

The [planner](../.github/ci/prior-verification.mjs) compares the pushed commit with the previous branch tip, or the pull request's merge result with its base. It narrows checks only when that base passed CI on a long-lived branch and GitHub returns a complete comparison. A promotion can reuse a full pass on the exact commit. Reusing a smaller run also requires the same base and a passing result for every selected job.

| Changed files | Checks |
| --- | --- |
| Ordinary Markdown guides and release notes | Change detection only |
| Documents used by tests or art generation | Corresponding contract or art checks |
| Client scripts and scenes | Linux client tests, GDScript validation, model staging and a headless Godot import |
| Art and model inputs | Client checks, art validation and regeneration, model and supplier tests |
| Windows launchers and updater | Windows launcher, installation, update and rollback tests |
| Covered housing, inventory, travel, leisure and skill modules | Related Linux gameplay and integration tests, plus tests importing those modules directly |
| Individual test files | The edited tests on the relevant platform |
| Shared services, schema, dependencies, CI, unknown paths or incomplete comparisons | Full Linux and Windows verification |

Mixed changes combine the checks. Deletions, renames, forced updates and comparisons of 300 or more files default to full verification. Start **Actions → CI → Run workflow** to request both platforms explicitly. Local `npm run verify` still runs the entire suite. The installation rehearsal and publication checks run separately.

When a feature gains a dependency, update the [component mappings](../.github/ci/scope.mjs) and [routing tests](../tests/ci-scope.test.mjs) together. Run `node --test tests/ci-*.test.mjs` to check the mappings and promotion rules.

### Update and recovery

The [native shell](../tools/three/ClientLauncher.cs) checks GitHub when opened. The [bootstrap](../tools/three/share-bootstrap.ps1) and [updater](../tools/three/share-update.ps1) can reuse that release information once within 60 seconds. Subsequent launches and server restarts check again. Offline launches can use cached code and an installed build. Players still need a reachable world to log in.

`current.txt` identifies the installed build by asset ID and a digest prefix. If the version matches, the launcher checks the installation marker and required startup files. Changes to other files on disk are detected during **Full file scan**.

A first install downloads the ZIP and verifies its SHA-256 digest before extraction. For an indexed update the launcher checks each compressed file index against its GitHub digest and ZIP identity. It compares the installed and target releases in memory, even across skipped builds. Only new or changed files need downloads. Nearby ZIP ranges can share a request. The updater verifies each downloaded file, refreshes affected NVIDIA copies and removes retired package files. Unchanged files stay in place. If the prior index is unavailable in the release list, the launcher can scan and stage a separate copy. A target release without an index requires a full ZIP.

The updater stages the patch before modifying the installation. A recovery journal and backups of replaced or retired files allow rollback on failure or interruption. Startup confirms the patch when the client reaches the title menu or the server publishes the matching process ID. A manual repair confirms after verification. The launcher then removes the temporary backups. An interrupted patch rolls back on the next launch. Keep extra space for a second copy if upgrading a legacy build.

In-place patches preserve the server's log directory. When retiring a separate build, the updater archives logs and rotated performance reports in `log-history/<old build>`. A repeat visit to the same build gets a distinct archive. A failed move keeps the old build in place. Keep private world backups separately.

The installer records packaged paths in `installed.ok`. Cleanup skips running packages, linked directories, settings, saves and unfamiliar files at any depth. For older empty markers it checks nested paths and file types against the active package. A persistent lock or unrecognized file can leave a build in place. The updater never merges an unmarked folder into an installation.

Run `node --test tests/update-delta.test.mjs tests/launcher-release-handoff.test.mjs tests/windows-client-launcher.test.mjs` on Windows to exercise indexed updates, rollback, repair, release lookup reuse and client controls in temporary profiles.

Run `node --test tests/update-retention*.test.mjs` on Windows after building the server. The [folder tests](../tests/update-retention.test.mjs) cover client and server protections. The [loopback test](../tests/update-retention-server.test.mjs) installs a disposable server, creates a character, stops cleanly, forces a startup failure and verifies the next update preserves the account, world and logs.

For a [full player and host rehearsal](ALPHA_REHEARSAL.md), set `RRO_TEST_WINDOWS_PACKAGES` to the directory produced by `share-windows.py` when running the loopback test. It installs the two archives in a temporary profile, runs the packaged client headlessly, checks creator and roster navigation, and verifies account export, fallback after a partial download and login after rollback. Use only local builds you trust. The test runs the updater and executables in that directory.

### Package credits and software inventories

In packages built with the updated [Windows packager](../tools/three/share-windows.py), choose **Credits** in either installed launcher. The overview links to component sources. The selector opens full license texts and the installed software inventory without an Internet connection.

The [notice generator](../tools/three/windows_notices.py) writes `THIRD_PARTY_NOTICES.md` and `sbom.cdx.json` inside each ZIP before computing its release digest. The CycloneDX 1.5 inventory records the release tag, bundled components, versions where known, source or distribution links and SHA-256 file hashes. It covers runtime binaries, shipped dependencies, fonts and map data. The game’s original assets and development toolchain are outside this inventory.

The build reads Godot credits headlessly from the actual engine. It uses the installed `ws` license and verifies its metadata against the lockfile. It checks the exact Node license, Direct3D SDK and database license against pinned digests. A Node version change requires a corresponding license digest. The [archive check](../tools/three/check-share-windows.py) rejects missing or altered files and uncovered binaries, then opens the credit documents in both launcher self-tests. For an isolated check, use the same output directory with both commands.

```powershell
$output = Join-Path $env:TEMP ("rro-check-" + [guid]::NewGuid())
python tools/three/share-windows.py playtest-0-1 --out $output
python tools/three/check-share-windows.py --notices-only --out $output
```

### Graphics and world selection

Windows requires Forward+ with Vulkan. Both the standard and NVIDIA runtimes use that same renderer and driver. The launcher selects the NVIDIA runtime when available on supported hardware. DLSS, frame generation and hardware ray queries still require device support. Ignore legacy renderer preferences and keep the other display settings. Verify both packaged runtimes with a profile that previously selected OpenGL. Neither the title nor shift settings should offer a renderer switch. A Vulkan initialization failure should stop with driver guidance, without relaunching in a different graphics API.

For a controlled startup failure on Windows, run `node --test tests/desktop-launcher.test.mjs tests/windows-client-launcher.test.mjs`. The native test compiles the real launcher controls in a temporary folder. The form stays hidden. The PowerShell client launch function starts a substitute executable that emits the 44.1 engine diagnostics without touching a driver, game installation or network.

On December 29 the missing Vulkan driver diagnostic reached the launcher before a log existed. The unsupported GPU case initially showed only “See client-launch.log for details.” Both launch paths now recognize the engine’s “does not support” wording and ignore notices about an older loader, optional variable rate shading and multiview. All ten tests passed. The native status label fit the driver guidance, allowed repair and retry, and reverted to the ordinary log message on a simulated failure after device startup. Three presses of Play produced exactly three Vulkan starts. A physical Windows PC with a missing or broken Vulkan driver and an older non-RTX card still need separate checks.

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
| `RRO-Alpha2-Plan-<version>.zip` | Design guide, README, V1 gate, Alpha 2 (0.2) roadmap and backlog | Planning material |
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

The [Windows playtest inventories](#package-credits-and-software-inventories) cover the two playtest packages. The version-tagged archives have separate checks. Antivirus scanning, provenance attestation and code signing remain release concerns.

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

The version-tagged V1 tools retain HTA/VBS. The Windows playtest uses native launcher applications. [Current install and recovery checks](ALPHA_BACKLOG.md) cover those launchers. Store certification and a new distribution platform are outside Alpha 2.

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
