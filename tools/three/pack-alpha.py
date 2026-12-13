"""Build a private local Windows playtest kit with the installed runtimes. No saves."""
import os, shutil, zipfile, hashlib, subprocess
from pathlib import Path

root=Path(__file__).resolve().parents[2]
os.chdir(root)
node=Path(shutil.which("node.exe") or "node.exe").resolve()
godot=Path(os.getenv("GODOT","run/godot/Godot_v4.4.1-stable_win64.exe")).resolve()
if str(godot).endswith("_console.exe"):
    godot=godot.with_name(godot.name.replace("_console.exe",".exe"))
assert node.is_file() and godot.is_file()
version=subprocess.check_output([str(node),"--version"],text=True).strip()
dest=root/"release/RRO-Dinner-Rush-Windows-x64.zip"
dest.parent.mkdir(exist_ok=True)
base="Dinner Rush/"
prefix="""@echo off
setlocal
cd /d "%~dp0"
if not exist "run\\profile" mkdir "run\\profile"
set "APPDATA=%CD%\\run\\profile"
set "GODOT=%CD%\\bin\\godot.exe"
"""
suffix="""
if not errorlevel 1 exit /b
:fail
echo Could not start the rehearsal. Extract the whole folder before launching. Start Play alpha before Join alpha.
pause
exit /b 1
"""
startup="""if not exist "apps\\client-godot\\.godot\\global_script_class_cache.cfg" (
  echo Preparing the local game for first use...
  "bin\\godot.exe" --headless --path apps/client-godot --import
  if errorlevel 1 goto fail
)
"""
def script(z,name,cmd,init=True):
    value=prefix+(startup if init else "")+r'"bin\node.exe" --no-warnings tools/three/'+cmd+suffix
    z.writestr(base+name+".cmd",value.replace("\n","\r\n").encode("ascii"))

with zipfile.ZipFile(dest,"w",zipfile.ZIP_DEFLATED,compresslevel=2) as z:
    for name,pattern in [("apps/client-godot/assets","*.png"),("apps/client-godot/assets","*.svg"),
                         ("apps/client-godot/assets/atlas","*.ttf"),("apps/client-godot/assets/atlas","*.txt"),
                         ("apps/client-godot/assets/atlas","*.gdshader"),("apps/client-godot/assets/ui/atlas","*.png.import"),
                         ("apps/client-godot/scripts","*.gd"),("apps/client-godot/runtime3d","*.gd"),
                         ("apps/client-godot/runtime3d","*.json"),("apps/client-godot/runtime3d","*.bin"),
                         ("dist/server","*.js"),("packages/game-data","*.json"),("node_modules/ws","*")]:
        for path in sorted(Path(name).rglob(pattern)):
            if path.is_file():z.write(path,base+path.as_posix())
    for item in ("apps/client-godot/main.tscn","apps/client-godot/project.godot","package.json",
                 "tools/three/alpha.gd","tools/three/alpha.mjs","tools/three/try-restaurant.gd","tools/three/try-restaurant.mjs"):
        z.write(item,base+item)
    z.write("output/pdf/RRO-Game-Design.pdf",base+"Game design.pdf")
    z.write("THIRD_PARTY_NOTICES.md",base+"THIRD_PARTY_NOTICES.md")
    z.write(node,base+"bin/node.exe")
    z.write(godot,base+"bin/godot.exe")
    script(z,"Play alpha","alpha.mjs")
    script(z,"Join alpha","alpha.mjs --join",False)
    script(z,"Try ownership","try-restaurant.mjs --market")
    script(z,"Try restaurant","try-restaurant.mjs")
    z.writestr(base+"Read me.txt",f"""RUSH & REVENUE ONLINE    /    PRIVATE LOCAL PLAYTEST

Extract the entire Dinner Rush folder to a writable location.
Open Play alpha.cmd. Keep its console open until service ends.
Gray land is unavailable. Select District map, then click an empty address.
The captain sets the starting site. The first shift locks it for that region.
Gold numbers show nearby NPC rivals. Aim for 70, 75, 80, then 85 quality.
The first launch imports artwork. Drag the globe, scroll to zoom, right-click to recenter.
Select a country by land or flag. Click a label or region row to set the crew market.
Choose Server, Ready up, then Start service. The info button explains the goals.
Press Tab for a different ticket. Press Space to claim one.
Press Space when the moving marker enters the target. Complete all three steps.
Serve numbered tables to earn reviews. Aim for 3 tickets per worker at 70+ quality.
Before starting, open Join alpha.cmd on this PC for each friend or visiting rival.
Everyone must ready up. The captain can end the round and restart.
Closing the host ends this disposable world. Nothing touches a career save.

Try ownership.cmd opens the property market. Try restaurant.cmd starts furnished.
Game design.pdf separates the rehearsal from long-term plans.

This local kit uses copies of your installed Godot 4.4.1, Node.js {version} and ws.
The ws license is in node_modules/ws/LICENSE. Runtime notices and credits
are available in Godot's About dialog and the Node.js release license at
https://github.com/nodejs/node/blob/{version}/LICENSE
""")
with zipfile.ZipFile(dest) as archive:
    assert archive.testzip() is None
    assert sum(s.endswith(".bin") for s in archive.namelist())>930
digest=hashlib.sha256(dest.read_bytes()).hexdigest()
dest.with_suffix(".zip.sha256").write_text(digest+"  "+dest.name+"\n",encoding="ascii")
print(dest.name,dest.stat().st_size,digest)
