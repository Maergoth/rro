// Create display copies for the single-file catalog. Never touch production art.
import fs from "node:fs";
import {createHash} from "node:crypto";
import {join} from "node:path";
const roots=["artwork/characters","artwork/construction","artwork/isometric","artwork/props","apps/client-godot/assets"];
// Shader inputs, full-screen illustrations and multi-icon sheets are not individual previews.
const atlasLayers=new Set(["relief","boundaries"].map(name=>"apps/client-godot/assets/ui/atlas/"+name+".png"));
atlasLayers.add("apps/client-godot/assets/ui/title.png");
for(const sheet of ["personal-0","personal-1"])atlasLayers.add("apps/client-godot/assets/items/"+sheet+".png");
export const files=roots.flatMap(dir=>fs.readdirSync(dir,{recursive:true}).filter(f=>/\.(png|svg)$/i.test(f)).map(f=>join(dir,f).replaceAll("\\","/"))).filter(path=>!atlasLayers.has(path) && !path.startsWith("apps/client-godot/assets/ui/districts/")).sort();
const cache="run/directory-webp";
const cacheFile=file=>cache+"/"+createHash("sha256").update(fs.readFileSync(file)).update("max300-q76-v1").digest("hex")+".webp";
export async function previews(){
  const {default:sharp}=await import("sharp");
  fs.mkdirSync(cache,{recursive:true});
  const pictures={},queue=[...files];
  async function encode(){
    while(queue.length){
      const file=queue.shift(),path=cacheFile(file);
      if(!fs.existsSync(path)){
        const preview=await sharp(file).resize({width:300,height:300,fit:"inside",withoutEnlargement:true})
          .webp({quality:76,alphaQuality:80,effort:3}).toBuffer();
        fs.writeFileSync(path,preview);
      }
      pictures[file]=fs.readFileSync(path).toString("base64");
    }
  }
  await Promise.all(Array.from({length:6},encode));
  return Object.fromEntries(files.map(k=>[k,pictures[k]]));
}
if(process.argv.includes("--warm")){
  const pictures=await previews();
  console.log(files.length, "art files,",JSON.stringify(pictures).length,"bytes including base64");
}

