// No Blender install required. Cross-check the directory and game data against the GLB bytes.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFileSync, readdirSync} from "node:fs";
import {join} from "node:path";

globalThis.window = {};
await import("../../artwork/directory-data.js");
const entries = window.DIRECTORY.rows.filter(r => /^[FIBC]/.test(r.code) ||
  (r.code.startsWith("P") && Number(r.code.slice(1)) <= 36));
// Limited editions reuse an existing wearable mesh and are checked as aliases.
const rows = entries.filter(r => !r.artId || r.artId===r.id);
for(const entry of entries.filter(r=>r.artId && r.artId!==r.id)){
  const source=rows.find(r=>r.id===entry.artId && r.img===entry.img);
  assert.ok(source,entry.id);
  if(entry.mount==="Pelvis"){
    assert.equal(source.code,"I008");
    assert.equal(source.id,"manager-morale-candy-tin");
    assert.equal(entry.fields.Inventory.Slot,"Keepsake");
  }else assert.ok(source.wear,entry.id);
}
const root = "artwork/3d/models";
const read = f => JSON.parse(readFileSync(f, "utf8"));
const {models, fps, cellsToMetres, palettes} = read(join(root, "catalog.json"));
const {furniture, roleItems} = read("planning/art-production.json");
const expected = new Map(rows.flatMap(r => r.code.startsWith("F")
  ? [[r.code, r], [r.code + "-alt", r]] : [[r.code, r]]));
expected.set("T001",{code:"T001",id:"kitchen-tongs",kind:"Inventory",name:"Kitchen Tongs"});
const sha = b => createHash("sha256").update(b).digest("hex");
const glbs = readdirSync(root, {recursive: true}).filter(p => p.endsWith(".glb"));
const files = new Set(glbs.map(f => f.replaceAll("\\", "/")));
const bodies = [], mounts = new Set(), buffers = new Map();
let seats = 0, gear = 0;
assert.deepEqual([rows.length, models.length, fps, cellsToMetres, palettes.length], [377,607,24,0.5,6]);

for (const m of models) {
  const {key, code, file} = m;
  const row = expected.get(key);
  assert.ok(row && expected.delete(key), "Unknown or repeated key " + key);
  assert.deepEqual([code, m.id, m.kind, m.name], [row.code, row.id, row.kind, row.name], key);
  assert.ok(files.delete(file), "Unknown or repeated file " + file);
  const raw = readFileSync(join(root, file));
  assert.equal(sha(raw), m.sha256, file);
  assert.equal(raw.toString("ascii",0,4), "glTF", key);
  assert.equal(raw.readUInt32LE(4), 2, key);
  assert.equal(raw.readUInt32LE(8), raw.length, key);
  const end = 20 + raw.readUInt32LE(12);
  const gl = JSON.parse(raw.toString("utf8",20,end));
  assert.equal(gl.buffers.length, 1, key);
  assert.ok(!gl.buffers[0].uri && (gl.images ?? []).every(im => im.bufferView != null), file);
  const bin = sha(raw.subarray(end + 8));
  assert.ok(!buffers.has(bin), key + " duplicates mesh data in " + buffers.get(bin));
  buffers.set(bin,key);
  const names = new Set(gl.nodes.map(n => n.name));
  const triangles = gl.meshes.flatMap(s => s.primitives).reduce((n,p) => n + gl.accessors[p.indices].count / 3,0);
  assert.ok(triangles > 0 && triangles === m.triangles, key);
  assert.ok(m.min.every((v,i) => Number.isFinite(v) && v < m.max[i]), key);
  if (code[0] === "F") {
    const f = furniture.find(f => f.id === m.id);
    assert.equal(m.variant, key === code ? "standard" : "alternate", key);
    assert.deepEqual(m.footprint, [f.footprint.width,f.footprint.height], key);
    const desk = [45,46,215,216,217,218,219,220].includes(f.sequence);
    assert.equal(m.seats.length, desk ? 1 : f.stats.seats || 0, key);
    m.seats.forEach((seat,i) => {
      assert.ok(names.has(key + "_Seat" + String(i+1).padStart(2,"0")), key);
      if (seat.type !== "bench") assert.ok(names.has(key + "_" + seat.tag), key);
      assert.equal(seat.type === "desk",desk,key);
      assert.ok([seat.x,seat.y,seat.yaw,seat.park,seat.pull,seat.access].every(Number.isFinite),key);
      assert.equal(seat.surface,0.82,key);
      seats++;
    });
  }
  if (key === "T001") {
    assert.ok(m.stationTool && m.wearable && names.has("T001_Tine") && names.has("T001_Hand_R"));
    assert.deepEqual(m.mounts,["Hand_R"]);
  }
  if (code[0] === "I") {
    assert.equal(m.wearable, roleItems.find(r => r.id === m.id).kind === "equipment", key);
    if (m.wearable) {
      gear++;
      assert.ok(m.mounts.length > 0, key);
      for (const bone of m.mounts) {
        assert.ok(names.has(key + "_" + bone), key);
        mounts.add(bone);
      }
    }
  }
  if (code[0] === "C") {
    const joints = gl.skins[0].joints.map(i => gl.nodes[i].name);
    assert.equal(new Set(joints).size,16,key);
    bodies.push({key,joints});
    assert.deepEqual(gl.animations.map(a => a.name).sort(),["Idle","Seated","Sit","Stand","Walk"],key);
    for (const dye of ["Dye_Primary","Dye_Trim"]) assert.ok(gl.materials.some(a => a.name === dye),key);
  }
}
for (const {key,joints} of bodies) {
  for (const bone of mounts) assert.ok(joints.includes(bone), key + " missing " + bone);
}
assert.deepEqual([...expected.keys()],[]);
assert.deepEqual([...files],[]);
assert.deepEqual([bodies.length, seats, gear],[20,310,31]);
console.log("3D library verified", {models: models.length, rigs: bodies.length, seats, gear});

// Review-only wardrobe. A valid replacement must use the same rest rig as
// the person it dresses, even when its visible mesh uses only one joint.
const partsDir = "artwork/3d/wardrobe";
const kit = read(join(partsDir, "index.json"));
const parts = Object.keys(kit.parts);
assert.equal(parts.length,69);
assert.ok(["clogs","work_sneakers","socks","compression_socks","bracelet","pocket_timer","memo","crosswords"].every(k=>parts.includes(k)));
assert.equal(new Set(kit.heads).size,20);
assert.equal(new Set(kit.hair).size,20);
assert.ok([...kit.heads,...kit.hair].every(id=>parts.includes(id)));
assert.equal(new Set(kit.bones).size,15);
assert.ok(kit.default.every(id => parts.includes(id)));
assert.deepEqual(readdirSync(partsDir).filter(n=>n.endsWith(".glb")).sort(),parts.map(id=>id+".glb").sort());
let skinHash;
for(const id of parts) {
  assert.match(id,/^[a-z_]+$/);
  const raw=readFileSync(join(partsDir,id+".glb"));
  assert.equal(sha(raw),kit.parts[id].sha256,id+" checksum");
  const end=20+raw.readUInt32LE(12);
  const doc=JSON.parse(raw.toString("utf8",20,end));
  assert.equal(doc.meshes.length,kit.parts[id].meshes,id);
  assert.ok(doc.nodes.filter(n=>n.mesh!=null).every(n=>n.skin===0),id);
  if(kit.heads.includes(id)){
    assert.equal(doc.meshes.length,1,id+" should have one sculpt");
    assert.ok(doc.materials.find(m=>m.name==="portrait_"+id)?.pbrMetallicRoughness.baseColorTexture,id);
    assert.ok(doc.images.length===1 && doc.images[0].bufferView!=null,id+" missing packed UV paint");
  }
  if(["oxford","oxford_front","denim","denim_front","chef","chef_front","bib"].includes(id)){
    assert.ok(doc.meshes.every(m=>m.extras.targetNames.includes("Broad")),id);
  }
  const skin=doc.skins[0];
  const joints=skin.joints.map(i=>doc.nodes[i].name);
  assert.deepEqual([...joints].sort(),[...kit.bones].sort(),id);
  const acc=doc.accessors[skin.inverseBindMatrices];
  const view=doc.bufferViews[acc.bufferView];
  const off=end+8+(view.byteOffset||0)+(acc.byteOffset||0);
  assert.equal(acc.count,joints.length,id);
  const signature=JSON.stringify(joints)+sha(raw.subarray(off,off+acc.count*64));
  skinHash??=signature;
  assert.equal(signature,skinHash,id+" rest pose");
}
console.log("Fine contour wardrobe verified", {parts:parts.length, bones:kit.bones.length});
