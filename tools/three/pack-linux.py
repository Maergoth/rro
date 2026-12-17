"""Build a standalone x86-64 Linux career game from the repository root."""
from pathlib import Path
from io import BytesIO
import argparse
import hashlib
import os
import shutil
import subprocess
import tarfile
import urllib.request
import zipfile

root = Path(__file__).resolve().parents[2]
os.chdir(root)
work = root / "run/linux-build"
work.mkdir(exist_ok=True, parents=True)
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--download", action="store_true", help="Fetch missing official runtimes into run/linux-build")
args = parser.parse_args()
godot = os.environ.get("GODOT", "godot")
node = "node-v24.14.0-linux-x64"
templates = "Godot_v4.4.1-stable_export_templates.tpz"
pack = work / "RushRevenue.pck"
release = root / "release/RRO-Career-Linux-x64.tar.gz"
release.parent.mkdir(exist_ok=True)


def checksum(path, algorithm):
    with path.open("rb") as src:
        return hashlib.file_digest(src, algorithm).hexdigest()


def verified(url, algorithm, expected):
    file = work / url.rsplit("/", 1)[-1]
    if not file.exists():
        if not args.download:
            raise SystemExit(f"Missing {file}. Use --download to populate the cache.")
        partial = file.with_suffix(file.suffix + ".partial")
        with urllib.request.urlopen(url, timeout=90) as src, partial.open("wb") as out:
            shutil.copyfileobj(src, out)
        if checksum(partial, algorithm) != expected:
            raise SystemExit(f"Bad download checksum for {partial}")
        partial.replace(file)
    elif checksum(file, algorithm) != expected:
        raise SystemExit(f"Bad cache checksum for {file}")
    return file


runtime = verified("https://nodejs.org/dist/v24.14.0/" + node + ".tar.xz", "sha256",
                   "41cd79bb7877c81605a9e68ec4c91547774f46a40c67a17e34d7179ef11729df")
engine = verified("https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable/" + templates,
                  "sha512", "8f461c7d6e91a0fbabfc95b1e4ca70ff1732c6f2920956a16b086ec2a85b5f7e"
                  "238baf4dbce60dcc5630fae3bcb9a1fa2ae2027b92cb495c02d082705715e441")
if not subprocess.check_output([godot, "--version"], text=True).startswith("4.4.1.stable"):
    raise SystemExit("Set GODOT to the 4.4.1 stable editor to match the Linux runtime.")
subprocess.run(["node", "node_modules/typescript/bin/tsc", "-p", "apps/server/tsconfig.json"], check=True)
subprocess.run(["node", "tools/three/stage.mjs"], check=True)
editor = [godot, "--headless", "--path", "apps/client-godot"]
with (work / "export.log").open("w", encoding="utf-8") as log:
    for request in [["--import"], ["--script", str(root / "tools/three/linux-notices.gd"), "--", str(work / "Godot.txt")],
                    ["--export-pack", "Linux", str(pack)]]:
        subprocess.run(editor + request, check=True, stdout=log, stderr=subprocess.STDOUT)
errors = [line for line in (work / "export.log").read_text(errors="replace").splitlines() if "ERROR:" in line]
if errors:
    raise SystemExit("\n".join(errors[:10]))


def put(name, source, executable=False):
    entry = tarfile.TarInfo("RushRevenue/" + str(name).replace("\\", "/"))
    entry.mode = 0o755 if executable else 0o644
    if isinstance(source, bytes):
        entry.size = len(source)
        out.addfile(entry, BytesIO(source))
    else:
        entry.size = source.stat().st_size
        with source.open("rb") as src:
            out.addfile(entry, src)


# Explicit inputs keep profiles, world.cfg, editor caches and signing files out.
temp = release.with_suffix(".partial")
with tarfile.open(temp, "w:gz", compresslevel=3) as out:
    with zipfile.ZipFile(engine) as archive:
        put("bin/RushRevenue", archive.read("templates/linux_release.x86_64"), True)
    put("bin/RushRevenue.pck", pack)
    put("licenses/Godot.txt", work / "Godot.txt")
    with tarfile.open(runtime) as archive:
        put("licenses/Node.txt", archive.extractfile(node + "/LICENSE").read())
        put("bin/node", archive.extractfile(node + "/bin/node").read(), True)
    put("Play.sh", Path("Play.sh").read_bytes().replace(b"\r\n", b"\n"), True)
    for file in ["package.json", "tools/three/desktop.mjs", "tools/three/career.mjs", "THIRD_PARTY_NOTICES.md",
                 "docs/LINUX.md"]:
        put(file, Path(file))
    for folder, pattern in [("packages/game-data", "*.json"), ("apps/client-godot/assets/atlas", "*OFL.txt"),
                            ("node_modules/ws", "*"), ("dist/server", "*.js")]:
        for file in sorted(Path(folder).rglob(pattern)):
            if file.is_symlink() or not file.is_file():
                continue
            if folder == "dist/server" and not (Path("apps/server/src") / file.relative_to(folder).with_suffix(".ts")).exists():
                continue
            put(file, file)
digest = checksum(temp, "sha256")
temp.replace(release)
release.with_suffix(".gz.sha256").write_text(f"{digest}  {release.name}\n", encoding="ascii", newline="\n")
print(release, digest)
