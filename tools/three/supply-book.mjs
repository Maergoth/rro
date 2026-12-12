import fs from "node:fs";
import assert from "node:assert/strict";
const db=JSON.parse(fs.readFileSync("packages/game-data/operations.json","utf8"));
const html=fs.readFileSync("tools/three/supplies.html","utf8").replaceAll("\r","");
function generate(portable) {
  for(const i of db.items) {
    const path="review/supplies/"+i.code+".webp";
    const img=fs.readFileSync("artwork/"+path);
    assert(img.length>1000&&img.toString("ascii",8,12)==="WEBP",path);
    i.src=portable?"data:image/webp;base64,"+img.toString("base64"):path;
  }
  const path=portable?"release/RRO-Supply-Book.html":"artwork/supplies.html";
  const output=html.replace("/*CATALOG*/",()=>JSON.stringify(db).replaceAll("<","\\u003c"));
  if(process.argv.includes("--check"))assert.equal(fs.readFileSync(path,"utf8").replaceAll("\r","").trim(),output.trim());
  else fs.writeFileSync(path,output);
  console.log(path,db.items.length,"illustrated families");
}
generate(false);
if(!process.argv.includes("--check")) {
  fs.mkdirSync("release",{recursive:true});
  generate(true);
}
