// Offline Natural Earth import. Run with Node 24+. Gameplay never fetches map tiles.
import {readFileSync, writeFileSync, existsSync, mkdirSync} from "node:fs";
import {crc32, inflateRawSync, deflateSync} from "node:zlib";
import {createHash} from "node:crypto";
import assert from "node:assert/strict";

const cache="run/atlas", dest="apps/client-godot/assets/ui/atlas";
mkdirSync(cache,{recursive:true}); mkdirSync(dest,{recursive:true});
const width=4096, height=width/2;
const data = [
  ["countries","50m_cultural/ne_50m_admin_0_countries","5fed433373581fa648920435f937d95f2d3c0200e067409c6478dcdf1b853139"],
  ["lakes","50m_physical/ne_50m_lakes","f28d42c286d96b57a17aac2cbeb432f8c65532c20063495711fbc64e24666df3"],
  ["terrain","50m_raster/NE2_50M_SR_W","7e0e07089b699a3cccad98dd1b2446390d8e3f8c5006359d477a329cebcafaa9"]
];
const layers={};
for (const [key,name,digest] of data) {
  const path=cache+"/"+key+".zip";
  if (!existsSync(path)) {
    const response=await fetch("https://naturalearth.s3.amazonaws.com/"+name+".zip");
    assert(response.ok, String(response.status));
    writeFileSync(path,Buffer.from(await response.arrayBuffer()));
  }
  const zip=readFileSync(path);
  assert.equal(createHash("sha256").update(zip).digest("hex"),digest,"Unexpected Natural Earth version in "+path);
  // Read only the pinned shp/dbf and GeoTIFF records. Never extract archive paths.
  const end=zip.lastIndexOf(Buffer.from([80,75,5,6]));
  for (let p=zip.readUInt32LE(end+16);p<end;){
    assert.equal(zip.readUInt32LE(p),0x02014b50);
    const n=zip.readUInt16LE(p+28), ext=zip.toString("utf8",p+46,p+46+n).split(".").pop();
    if (["shp","dbf","tif"].includes(ext)){
      const h=zip.readUInt32LE(p+42), start=h+30+zip.readUInt16LE(h+26)+zip.readUInt16LE(h+28);
      const packed=zip.subarray(start,start+zip.readUInt32LE(p+20));
      layers[key+"."+ext]=zip.readUInt16LE(p+10)===8?inflateRawSync(packed):packed;
    }
    p+=46+n+zip.readUInt16LE(p+30)+zip.readUInt16LE(p+32);
  }
}

// RGB8, no profile conversion. The shader reads numeric channels, including the blue pick index.
function save(name, rgb) {
  const int=value=>{const b=Buffer.alloc(4); b.writeUInt32BE(value); return b;};
  function chunk(kind,value) {
    const body=Buffer.concat([Buffer.from(kind),value]);
    return Buffer.concat([int(value.length),body,int(crc32(body))]);
  }
  const rows=Buffer.alloc(height*(3*width+1));
  for(let y=0;y<height;y++){
    const out=y*(3*width+1);
    rows[out]=1;
    for(let i=0;i<3*width;i++){
      const p=y*3*width+i;
      rows[out+i+1]=rgb[p]-(i<3?0:rgb[p-3]);
    }
  }
  writeFileSync(dest+"/"+name+".png",Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),
    chunk("IHDR",Buffer.concat([int(width),int(height),Buffer.from([8,2,0,0,0])])),
    chunk("IDAT",deflateSync(rows,{level:9})),chunk("IEND",Buffer.alloc(0))]));
}

const ids=new Uint16Array(width*height);
const markets=["USA","CAN","MEX","GBR","FRA","JPN"];
function trace(layer){
  const shp=layers[layer+".shp"], dbf=layers[layer+".dbf"];
  const start=dbf.readUInt16LE(8), stride=dbf.readUInt16LE(10);
  let field=1;
  for(let p=32;p<start-1;p+=32){
    if (dbf.toString("ascii",p,p+7)==="ADM0_A3") break;
    field+=dbf[p+16];
  }
  // Scanline fill with the even/odd rule so lakes and polygon holes stay open.
  for(let p=100,record=0;p<shp.length;record++){
    const off=start+stride*record+field;
    const code=dbf.toString("ascii",off,off+3);
    const market=markets.indexOf(code);
    const id=layer==="lakes"?0:market>=0?market+1:record+10;
    const a=p+8;
    p=a+2*shp.readUInt32BE(p+4);
    assert.equal(shp.readUInt32LE(a),5);
    const count=shp.readUInt32LE(a+36), points=shp.readUInt32LE(a+40);
    const base=a+44+4*count;
    const intersections=new Map();
    for(let ring=0;ring<count;ring++){
      const first=shp.readUInt32LE(a+44+ring*4);
      const last=ring+1===count?points:shp.readUInt32LE(a+48+ring*4);
      let x=0,y=0;
      for(let i=first;i<last;i++){
        const u=(shp.readDoubleLE(base+i*16)+180)*width/360-.5;
        const v=(90-shp.readDoubleLE(base+i*16+8))*height/180-.5;
        if(i>first)for(let row=Math.ceil(Math.min(y,v));row<Math.max(y,v);row++){
          if(!intersections.has(row))intersections.set(row,[]);
          intersections.get(row).push(x+(u-x)*(row-y)/(v-y));
        }
        x=u; y=v;
      }
    }
    for(const [row,x] of intersections){
      x.sort((a,b)=>a-b);
      assert.equal(x.length%2,0);
      for(let j=0;j<x.length;j+=2)ids.fill(id,row*width+Math.ceil(x[j]),row*width+Math.ceil(x[j+1]));
    }
  }
}
trace("countries"); trace("lakes");
const mask=Buffer.alloc(width*height*3);
for(let i=0;i<ids.length;i++){
  const id=ids[i];
  if(!id)continue;
  mask[i*3]=255;
  if([ids[i-1],ids[i+1],ids[i-width],ids[i+width]].some(n=>n!==undefined && n!==id))mask[i*3+1]=255;
  if(id<=markets.length)mask[i*3+2]=id*32;
}
for(const [k,[x,y]] of [[-100,38],[-111,55],[-102,21],[-2,52],[3,47],[138,36]].entries()){
  const i=Math.floor((90-y)*height/180)*width+Math.floor((180+x)*width/360);
  assert.equal(ids[i],k+1,markets[k]);
}
save("boundaries",mask);

// NE2 is an uncompressed, north-up, planar RGB GeoTIFF. Average the source
// geographic samples within each destination texel, with ±180 degrees at the seam.
const tif=layers["terrain.tif"], ifd=tif.readUInt32LE(4);
const tags={};
for(let i=0;i<tif.readUInt16LE(ifd);i++) {
  const p=ifd+2+i*12;
  tags[tif.readUInt16LE(p)]=tif.readUInt32LE(p+8);
}
assert.deepEqual([tags[256],tags[257],tags[259],tags[277],tags[278]],[10800,5400,1,3,1]);
const color=Buffer.alloc(width*height*3);
const at=i=>Math.round(i*10800/width);
for(let y=0;y<height;y++) {
  const rows=[];
  for(let source=at(y);source<at(y+1);source++)rows.push(tif.readUInt32LE(tags[273]+source*4));
  for(let x=0;x<width;x++){
    let r=0,g=0,b=0;
    const start=at(x),end=at(x+1),n=rows.length*(end-start),p=(y*width+x)*3;
    for(const row of rows)for(let j=start;j<end;j++){
      r+=tif[row+j*3];g+=tif[row+j*3+1];b+=tif[row+j*3+2];
    }
    color[p]=Math.round(r/n); color[p+1]=Math.round(g/n); color[p+2]=Math.round(b/n);
  }
}
save("relief",color);
console.log("World atlas built",width,height,markets.join(" "));
