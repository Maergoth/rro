// No Blender install required. Cross-check the directory and game data against the GLB bytes.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFileSync, readdirSync} from "node:fs";
import {join} from "node:path";
import {recipeBrief} from "../art/brief.mjs";

// Check the prompt and original visual inputs without writing authoring
// files, calling image generation, or loading any of this in the game.
for (const name of readdirSync("planning/art-references")) {
  if (name.endsWith(".json")) recipeBrief(name.slice(0,-5),false);
}

globalThis.window = {};
await import("../../artwork/directory-data.js");
const entries = window.DIRECTORY.rows.filter(r => /^[FIBC]/.test(r.code) ||
  (r.code.startsWith("P") && Number(r.code.slice(1)) <= 36));
const root = "artwork/3d/models";
const read = f => JSON.parse(readFileSync(f, "utf8"));
const sha = b => createHash("sha256").update(b).digest("hex");
// The studio catalog owns the original items. Limited editions are skinned
// wardrobe parts, identified by the purchased item ID across both clients.
const rows = entries.filter(r => !r.model);
const limited = entries.filter(r => r.model);
const bindings = read("artwork/3d/wardrobe/index.json").editions;
const icons = new Set();
assert.deepEqual(limited.map(r=>r.id).sort(),Object.keys(bindings).sort());
for (const entry of limited) {
  const binding=bindings[entry.id];
  assert.ok(rows.some(r=>r.id===entry.artId && r.kind==="Inventory"),entry.id);
  assert.equal(entry.model,binding.model,entry.id);
  assert.equal(entry.name,binding.title,entry.id);
  assert.equal(entry.family??"",binding.set,entry.id);
  assert.equal(entry.fields.Inventory.Slot,{shirt:"Shirt",tool:"House tool",shoes:"Shoes",charm:"Emblem"}[binding.slot],entry.id);
  assert.equal(entry.img,"artwork/3d/wardrobe/"+entry.id+".webp");
  const image=readFileSync(entry.img);
  assert.equal(image.toString("ascii",8,12),"WEBP",entry.id);
  const hash=sha(image);
  assert.ok(!icons.has(hash),entry.id+" reuses another edition's artwork");
  icons.add(hash);
}
const {models, fps, cellsToMetres, palettes} = read(join(root, "catalog.json"));
const {furniture, roleItems} = read("planning/art-production.json");
const expected = new Map(rows.flatMap(r => r.code.startsWith("F")
  ? [[r.code, r], [r.code + "-alt", r]] : [[r.code, r]]));
expected.set("T001",{code:"T001",id:"kitchen-tongs",kind:"Inventory",name:"Kitchen Tongs"});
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
  if (m.id==="pass" || m.id==="expo-pass-heated" || m.id.endsWith("-expo-pass")) {
    assert.ok(m.passSlots?.length>=2,key+" needs serving positions");
    for (const [i,[x,y,z]] of m.passSlots.entries()) {
      assert.ok(i===0 || x-m.passSlots[i-1][0]>.33,key+" overlapping serving positions");
      let deck=false;
      for (const p of gl.meshes.flatMap(mesh=>mesh.primitives)) {
        const a=gl.accessors[p.attributes.POSITION],v=gl.bufferViews[a.bufferView];
        const start=end+8+(a.byteOffset||0)+(v.byteOffset||0);
        for (let j=0;j<a.count;j++) {
          const offset=start+j*(v.byteStride||12);
          const height=raw.readFloatLE(offset+4);
          if (Math.abs(height-y)<.001) deck=true;
          if (height<=y || height>=y+.17) continue;
          const distance=Math.hypot(raw.readFloatLE(offset)-x,raw.readFloatLE(offset+8)-z);
          assert.ok(distance>.15,key+" has fixed geometry in serving position "+i);
        }
      }
      assert.ok(deck,key+" missing counter surface");
    }
  }
  if (m.id.endsWith("-service-door")) {
    // Check the baked jambs on both faces. Tile or brick flush with the
    // guard flickers through the metal as the player walks by.
    const faces = Array.from({length:4},()=>({steel:0,wall:0}));
    for (const p of gl.meshes.flatMap(mesh => mesh.primitives)) {
      const a=gl.accessors[p.attributes.POSITION], v=gl.bufferViews[a.bufferView];
      const from=end+8+(a.byteOffset||0)+(v.byteOffset||0);
      const material=gl.materials[p.material].name==="Alloy" ? "steel" : "wall";
      for (let i=0; i<a.count; i++) {
        const offset=from+i*(v.byteStride||12);
        const height=raw.readFloatLE(offset+4);
        if (height<=.165 || height>=.57) continue;
        const x=raw.readFloatLE(offset), depth=raw.readFloatLE(offset+8);
        const face=faces[(x>0?2:0)+(depth>0?1:0)];
        face[material]=Math.max(face[material],Math.abs(depth));
      }
    }
    assert.ok(faces.every(f=>f.steel>f.wall+.0001), key+" masonry must clear both steel guards");
  }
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
const rewards=read("packages/game-data/core/role-equipment.json").shiftRewards;
assert.deepEqual(Object.keys(kit.editions).sort(),rewards.map(r=>r.id).sort());
const signatures=new Set();
for(const item of rewards){
  const model=kit.editions[item.id];
  assert.equal(model.title,item.name);
  assert.equal(model.set,item.setId?rewards.find(r=>r.setId===item.setId && r.setName).setName:"");
  assert.equal(kit.parts[model.model].meshes,model.slot==="shoes"?2:model.slot==="shirt"?4:1);
  if(item.setName)for(const side of ["l","r"])assert.ok(kit.parts["band_"+model.theme+"_"+side]);
  const data=readFileSync(join(partsDir,model.model+".glb"));
  const doc=JSON.parse(data.toString("utf8",20,20+data.readUInt32LE(12)));
  const start=28+data.readUInt32LE(12);
  // Compare positions rather than the material names or JSON headers.
  const points=doc.meshes.flatMap(m=>m.primitives.map(p=>{
    const a=doc.accessors[p.attributes.POSITION],v=doc.bufferViews[a.bufferView];
    const off=start+(v.byteOffset||0)+(a.byteOffset||0);
    return data.subarray(off,off+a.count*12);
  }));
  signatures.add(sha(Buffer.concat(points)));
}
assert.equal(signatures.size,40,"every Epic and Legendary needs its own geometry");
const patterns=JSON.parse(readFileSync("packages/game-data/core/tailoring.json","utf8"));
const tailored=Object.values(kit.tailoring).flat();
assert.equal(parts.length,69+40+16+tailored.length);
assert.equal(new Set(tailored).size,tailored.length);
for(const [field,items] of Object.entries(patterns)){
  const modules=["tee","slacks","derby"][["top","legs","shoes"].indexOf(field)];
  const line=[modules,...items.map(item=>"cut_"+item.model)];
  assert.ok(readFileSync("artwork/3d/wardrobe.gd","utf8").includes(JSON.stringify(line)),field);
  for(const [i,item] of items.entries()){
    const sku=field+"-"+(i+1);
    const name="cut_"+item.model;
    const suffix={top:["_front"],legs:["_upper","_belt"],shoes:[]}[field];
    assert.deepEqual(kit.tailoring[sku],[name,...suffix.map(s=>name+s)]);
    assert(kit.tailoring[sku].every(id=>parts.includes(id)),sku);
    assert.equal(readFileSync(join(partsDir,"style-"+sku+".webp")).toString("ascii",8,12),"WEBP");
  }
}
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
  if(["oxford","oxford_front","denim","denim_front","chef","chef_front","bib"].includes(id) || id.startsWith("ed_shirt_") || patterns.top.some(item=>id==="cut_"+item.model || id==="cut_"+item.model+"_front")){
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
