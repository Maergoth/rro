// The client consumes the same GLB bytes as the studio through GLTFDocument.
// The .bin suffix prevents editor import. Keep these files in the export filter.
import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
import {createHash} from "node:crypto";

const from = "artwork/3d", dest = "apps/client-godot/runtime3d";
const catalog = JSON.parse(fs.readFileSync(path.join(from,"models/catalog.json"),"utf8"));
const sha = file => createHash("sha256").update(fs.readFileSync(file)).digest("hex");
fs.mkdirSync(path.join(dest,"data"), {recursive:true});
for(const f of ["library.gd","work.gd","motion.gd"]){
  const target=path.join(dest,f);
  if(!fs.existsSync(target)||sha(target)!==sha(path.join(from,f))) fs.copyFileSync(path.join(from,f),target);
}
for(const m of catalog.models){
  assert.match(m.key,/^[FCIBPT]\d{3}(-alt)?$/);
  const source=path.join(from,"models",m.file);
  m.file=m.key+".bin";
  const target=path.join(dest,"data",m.file);
  assert.equal(sha(source),m.sha256,m.key);
  if(!fs.existsSync(target)||sha(target)!==m.sha256)fs.copyFileSync(source,target);
}
const output=path.join(dest,"data/catalog.json");
const text=JSON.stringify(catalog);
if(!fs.existsSync(output)||fs.readFileSync(output,"utf8")!==text)fs.writeFileSync(output,text);
console.log("Staged",catalog.models.length,"models and the shared motion scripts for Godot.");
