// The brief and captures are authoring inputs only. They never ship in the client.
import {mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {basename} from "node:path";
import {createHash} from "node:crypto";
import {fileURLToPath, pathToFileURL} from "node:url";
import assert from "node:assert/strict";

const root=new URL("../../",import.meta.url);
const directions=readFileSync(new URL("docs/ART_DIRECTION.md",root),"utf8").replaceAll("\r\n","\n");
const prompt=directions.split("## Shared prompt\n")[1]?.split("\n## ")[0].trim();
const finish=directions.split("## In-world finish\n")[1]?.split("\n## ")[0].trim();
assert(prompt && finish,"Missing art direction for the player view.");
const references=[
  ["outcrop","72fe3fc486ced8530dc390b3c20812a4ab9032cbd0d5399898900bb09101ae0c"],
  ["rally","8547d5a5cb3b7ed658f0dcc0109f8045318a9da4c1a7316cdfb797200c5102a9"]
].map(([id,expected])=>{
  const path=fileURLToPath(new URL("planning/art-references/"+id+".png",root));
  const sha256=createHash("sha256").update(readFileSync(path)).digest("hex");
  assert.equal(sha256,expected,"Review changed reference "+id+" and update the art brief version.");
  return {path,sha256};
});
const instructions={
  texture:"Produce an orthographic, seamless base color surface at a consistent physical scale. Keep the edges continuous. Exclude cast shadows, baked highlights, frames and text.",
  maps:"Register every channel to the source pigment and its exact UV framing. Keep height and tangent normals linear. Use shallow broad bevels, a quiet roughness field and local contact wear.",
  model:"Show a buildable object from the requested angle. Preserve scale and clearance for movement, interaction and mounting. Define the thickness of rims, undersides and connections.",
  district:"Use the supplied geography for the shoreline, bridges, streets and parcels. Simplify the visual hierarchy from landmarks to streets to individual plots. Keep labels legible and separate from decorative art."
};
export function artBrief(kind,subject,version=2){
  assert(Object.hasOwn(instructions,kind),"Choose model, texture, maps or district.");
  assert(subject?.trim(),"Describe the subject, scale, material and use.");
  // Saved generation recipes reproduce the wording used for the source art.
  assert(version===1||version===2,"Unknown art brief version.");
  const shared=version===1?prompt:[prompt,finish].join("\n\n");
  const words=shared.match(/\p{L}+(?:[’'-]\p{L}+)*/gu)?.length;
  assert(words>=100,"The shared art prompt must be at least 100 words.");
  return {version,kind,words,prompt:[shared,subject.trim(),instructions[kind]].join("\n\n"),
    referenced_image_paths:references.map(ref=>ref.path),fingerprints:references.map(ref=>ref.sha256)};
}

// Feed a previous material back in as the first input and keep both style
// anchors in the same order as the original generation.
export function recipeBrief(id,saveInput=true){
  assert(/^[a-z0-9-]+$/.test(id),"Specify an art recipe by name.");
  const recipe=JSON.parse(readFileSync(new URL("planning/art-references/"+id+".json",root),"utf8"));
  const brief=artBrief(recipe.kind,recipe.subject,recipe.version);
  assert.equal(recipe.version,brief.version);
  assert.equal(createHash("sha256").update(brief.prompt).digest("hex"),recipe.promptSha256,
    "The generation prompt changed. Review the shared brief and "+id+" recipe together.");
  assert.deepEqual(recipe.styleReferences,brief.referenced_image_paths.map(p=>basename(p)));
  const [file,index]=recipe.source.split("#images/");
  const source=readFileSync(new URL(file,root));
  let bytes=source;
  if(index!=null){
    assert.equal(source.toString("ascii",0,4),"glTF");
    const end=20+source.readUInt32LE(12);
    const gltf=JSON.parse(source.subarray(20,end));
    const image=gltf.images[Number(index)];
    assert.equal(image.mimeType,"image/png");
    const view=gltf.bufferViews[image.bufferView];
    const start=end+8+(view.byteOffset??0);
    bytes=source.subarray(start,start+view.byteLength);
    assert.equal(bytes.length,view.byteLength);
  }
  assert.equal(bytes.readUInt32BE(),0x89504e47,"Expected a PNG source.");
  const hash=createHash("sha256").update(bytes).digest("hex");
  assert.equal(hash,recipe.sourceSha256,"Review changed input material for "+id);
  const result=readFileSync(new URL(recipe.result,root));
  assert.equal(createHash("sha256").update(result).digest("hex"),recipe.resultSha256,"Review changed result for "+id);
  const folder=new URL("run/art-briefs/",root);
  const input=new URL(id+"-source.png",folder);
  if(saveInput){
    mkdirSync(folder,{recursive:true});
    writeFileSync(input,bytes);
  }
  brief.referenced_image_paths.unshift(fileURLToPath(input));
  brief.fingerprints.unshift(hash);
  return brief;
}

if(process.argv[1] && pathToFileURL(process.argv[1]).href===import.meta.url){
  const [, ,kind,...args]=process.argv;
  const brief=kind==="--recipe"?recipeBrief(args[0]):artBrief(kind,args.join(" "));
  console.log(JSON.stringify(brief,null,2));
}
