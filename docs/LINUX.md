# Rush & Revenue Online on Linux

The [December 20 playtest](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) published Windows client and server packages only. Linux passed the code checks and headless editor import. To try that revision on Linux, use a source checkout of `b825853` and the steps under [Building from source](#building-from-source). The archive instructions apply to a release with the Linux archive attached.

The x86-64 archive includes Godot 4.4.1, the game pack, Node 24.14.0, ws and the local world. **Play requires a Vulkan-capable GPU and a working Vulkan driver.** Extract the entire folder onto an executable filesystem. Run the launcher so the world starts with the game.

```sh
sha256sum -c RRO-Career-Linux-x64.tar.gz.sha256
tar -xzf RRO-Career-Linux-x64.tar.gz
cd RushRevenue
./Play.sh
```

The game always uses Vulkan Forward+. Earlier renderer preferences are ignored. You can adjust quality and resolution in Options. If Vulkan fails to start, the launcher stops and records the error in `desktop.log`. Check your GPU's Vulkan support and update its driver before trying again. This build omits RTX, DLSS and frame generation.

The local server listens on loopback. Opening the launcher again joins another seat on the same machine. For a remote world, place a `world.cfg` beside the launcher with just the HTTPS origin from [the world directory](https://github.com/Maergoth/rro/blob/master/config/public-world.json). A remote login uses the host's accounts and saves. Remove `world.cfg` to resume local play.

## Saves and logs

| File | Default location |
| --- | --- |
| World and local characters | `~/.local/share/rush-revenue-online/career.sqlite` |
| Display and sound preferences | `~/.local/share/godot/app_userdata/Rush & Revenue Online/` |
| Launcher and server logs | `~/.local/state/rush-revenue-online/logs/` |

The game honors `XDG_DATA_HOME` and `XDG_STATE_HOME`. Close all game windows before backing up your world. Updates can be extracted to a different directory. The archive contains no player data.

## Building from source

Windows and Linux share the same Godot project, gameplay scripts, assets, server and database migrations. The [version-tag workflow](../.github/workflows/release.yml) requires a `v<package version>` tag on a commit reachable from `master`. It runs a Windows export followed by an Ubuntu job that builds, verifies and adds the Linux archive and checksum to that release. If the Linux job fails, the Windows download remains available. Retry just the failed job. The [Windows playtest channel](WINDOWS_RELEASES.md) has its own workflow. When upgrading Godot or the bundled Node runtime, refresh the pinned archive hashes in `tools/three/pack-linux.py`.

Run `npm ci` with Node 24 or newer in the repository. Set `GODOT` to the Godot 4.4.1 stable editor executable. To run the checkout use `sh Play.sh`. To build the archive with Python 3.11 or newer, use the following command.

```sh
python3 tools/three/pack-linux.py --download
```

The first build caches official Godot templates and Node in `run/linux-build`. The builder verifies checksums before reading them. Later builds work offline without `--download`. The finished archive and checksum appear in `release/`.

## Check an extracted build

From the source directory on Linux, run the following command with the path to your extracted folder.

```sh
sh tools/three/check-linux.sh /path/to/RushRevenue
```

The default check runs headlessly with a disposable profile. It verifies character creation against the bundled server and SQLite database, then simulates a Vulkan startup failure and verifies a single launch attempt and clean server shutdown. The script prints the location of the temporary save and logs. Only append `--graphics` for a requested rendered test. That check verifies the active Vulkan driver, Forward+ rendering and the absence of a renderer picker in Options.

### December 29 Linux smoke check

Ubuntu 24.04.4 on WSL2 ran the existing `run/world-pass/linux-vulkan-smoke/package` headlessly with `DISPLAY` and `WAYLAND_DISPLAY` unset. The check saved three characters in a disposable SQLite world. The deliberate incompatible-driver failure produced one Vulkan launch, the driver message and a clean host shutdown. Logs were written to `/tmp/rro-linux.XdT2znN0`. This package identifies itself as 0.2.0-alpha.2.

A separate Vulkan 1.2 instance queried the available physical devices with `vkEnumeratePhysicalDevices` and `vkGetPhysicalDeviceProperties`. The only device was the CPU renderer `llvmpipe (LLVM 20.1.2, 256 bits)`, reporting Vulkan 1.4.318. WSL exposed `/dev/dxg`, but there was no `/dev/dri` and no NVIDIA Vulkan driver manifest. No drivers were changed. The rendered Linux check remains open on a machine that exposes a Vulkan GPU.
