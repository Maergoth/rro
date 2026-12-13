"""Open every editable RRO source, with auto-execution disabled, and audit the contents."""
from pathlib import Path
from array import array
import bpy
import hashlib
import sys

base = Path(__file__).resolve().parents[2]
files = sorted((base/"artwork/source").glob("*.blend"))
if "--" in sys.argv:
    files.extend(map(Path, sys.argv[sys.argv.index("--")+1:]))
assert len(files) >= 7
expected = {"RRO-Garage":12, "RRO-Operations":252, "RRO-Atlas":3}
for file in files:
    bpy.ops.wm.open_mainfile(filepath=str(file.resolve()), load_ui=False, use_scripts=False)
    data = bpy.data
    missing = [p for p in bpy.utils.blend_paths(absolute=True, packed=False) if p and not Path(p).exists()]
    assert len(data.meshes) and not missing, (file, missing[:5])
    if file.stem == "RRO-Atlas":
        assert len({obj["region"] for obj in data.objects if "region" in obj}) == 13
        assert {im.name for im in data.images if im.packed_file} >= {"relief.png", "boundaries.png"}
    digest = hashlib.sha256()
    for mesh in sorted(data.meshes, key=lambda x:x.name):
        coords = array("f",[0.0]) * (3*len(mesh.vertices))
        mesh.vertices.foreach_get("co", coords)
        digest.update(coords.tobytes())
    for obj in sorted(data.objects, key=lambda x:x.name):
        digest.update(repr((obj.name, [tuple(row) for row in obj.matrix_world])).encode())
    if file.stem in expected:
        assert len(bpy.context.scene.collection.children) == expected[file.stem]
    print("SOURCE", file.name, len(data.collections), "collections", len(data.objects), "objects",
          len(data.meshes), "meshes", len(data.armatures), "rigs", len(data.actions), "actions", digest.hexdigest()[:16],flush=True)
