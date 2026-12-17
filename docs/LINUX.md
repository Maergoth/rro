# Rush & Revenue Online on Linux

The x86-64 archive includes Godot 4.4.1, the game pack, Node 24.14.0, ws and the local world. Use a desktop with a working Vulkan or OpenGL driver. Extract the entire folder onto an executable filesystem. Run the launcher so the world starts with the game.

```sh
sha256sum -c RRO-Career-Linux-x64.tar.gz.sha256
tar -xzf RRO-Career-Linux-x64.tar.gz
cd RushRevenue
./Play.sh
```

The first launch uses Vulkan Forward+. Use `./Play.sh --gl` for OpenGL compatibility or `./Play.sh --vulkan` to force Vulkan. The launcher reads the saved graphics choice on later launches. If Vulkan exits with a startup error before the client starts, the launcher tries OpenGL once. You can always force OpenGL manually. This build omits RTX, DLSS and frame generation.

The local server listens on loopback. Opening the launcher again joins another seat on the same machine. For a remote world, place a `world.cfg` containing the server origin beside the launcher.

## Saves and logs

| File | Default location |
| --- | --- |
| World and local characters | `~/.local/share/rush-revenue-online/career.sqlite` |
| Display and sound preferences | `~/.local/share/godot/app_userdata/Rush & Revenue Online/` |
| Launcher and server logs | `~/.local/state/rush-revenue-online/logs/` |

The game honors `XDG_DATA_HOME` and `XDG_STATE_HOME`. Close all game windows before backing up your world. Updates can be extracted to a different directory. The archive contains no player data.

## Building from source

Windows and Linux share the same Godot project, gameplay scripts, assets, server and database migrations. A version tag triggers the normal Windows release, followed by an Ubuntu job that builds, verifies and adds the Linux archive and checksum to that release. If the Linux job fails, the Windows download remains available. Retry just the failed job. When upgrading Godot or the bundled Node runtime, refresh the pinned archive hashes in `tools/three/pack-linux.py`.

Run `npm ci` with Node 24 or newer in the repository. Set `GODOT` to the Godot 4.4.1 stable editor executable. To run the checkout use `sh Play.sh`. To build the archive with Python 3.11 or newer, use the following command.

```sh
python3 tools/three/pack-linux.py --download
```

The first build caches official Godot templates and Node in `run/linux-build`. The builder verifies checksums before reading them. Later builds work offline without `--download`. The finished archive and checksum appear in `release/`.

## Check an extracted build

From the source directory on Linux, run the following command with the path to your extracted folder.

```sh
sh tools/three/check-linux.sh /path/to/RushRevenue --graphics
```

This uses a disposable profile, checks character creation against the bundled server and SQLite database, forces a Vulkan startup failure to exercise the OpenGL retry, and uses the title screen’s Options menu to restart from Vulkan into OpenGL. Omit `--graphics` on a headless machine. The script prints the location of the temporary save and logs.
