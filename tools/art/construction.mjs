import {scene,render} from "./studio.mjs";
import {building,utility} from "./building.mjs";
import sharp from "sharp";
import fs from "node:fs";
import {createHash} from "node:crypto";
const spec=JSON.parse(fs.readFileSync("packages/game-data/core/construction.json"));
const root="artwork/construction/",models=[],floors=[];
async function turn(id,s){
  const views=[];
  for(const a of [0,90,180,270])views.push(await render(s.parts,a,root+id+"/"+a+".png"));
  models.push({id,views});
}
for(const {id:wall} of spec.wallStyles)for(const kind of ["solid","door","service-door","window","arch"]){
  const s=scene({wall,kind});building(s);await turn("wall-"+wall+"-"+kind,s);
}
for(const id of spec.utilityTypes){
  const s=scene({utility:id});utility(s);await turn("utility-"+id,s);
}
// Sample the generated material atlas into a half-open diamond. Each pixel
// belongs to exactly one tile, including shared edges at integer zoom.
const sheet=await sharp("artwork/materials/floors.png").removeAlpha().resize(768,1024,{fit:"fill"}).raw().toBuffer();
fs.mkdirSync(root+"floors",{recursive:true});
for(const [i,{assetId:id}] of spec.surfaces.entries()){
  const width=128,height=64,out=Buffer.alloc(width*height*4);
  for(let y=0;y<height;y++)for(let x=0;x<width;x++){
    const u=(x+.5)/128+(y+.5)/64-.5,v=(y+.5)/64-(x+.5)/128+.5;
    if(u<0||u>=1||v<0||v>=1)continue;
    const j=4*(y*128+x),X=i%3*256+6+Math.floor(u*242),Y=Math.floor(i/3)*256+6+Math.floor(v*242);
    for(let k=0;k<3;k++){
      let sum=0;
      for(let a=-1;a<=1;a++)for(let b=-1;b<=1;b++)sum+=sheet[((Y+a)*768+X+b)*3+k];
      out[j+k]=Math.round(sum/9);
    }
    out[j+3]=255;
  }
  const path=root+"floors/"+id+".png";
  const image=await sharp(out,{raw:{width,height,channels:4}}).png().toBuffer();
  fs.writeFileSync(path,image);
  floors.push({id,path,width,height,anchorPx:{x:64,y:32},sha256:createHash("sha256").update(image).digest("hex")});
}
fs.writeFileSync("planning/construction-manifest.json",JSON.stringify({schemaVersion:1,models,floors},null,2)+"\n");
