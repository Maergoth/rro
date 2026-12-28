// Build the 1:1 atlas from fresh district seeds and surveyed elevations.
import assert from "node:assert/strict";
import {parseArgs} from "node:util";
import {mkdirSync, readFileSync, writeFileSync} from "node:fs";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {businessLots,clinicSites,fuelSites,dealerSites,width,depth} from "../../dist/server/district-lots.js";
import {streetRoom} from "./city-circuit.mjs";
import {residence} from "./city-houses.mjs";
import {execFileSync} from "node:child_process";

const dir="run/city-elevation",span=160,nx=width/40,nz=depth/40;
const {northFirstCm,cellM}=JSON.parse(readFileSync(dir+"/terrain.json","utf8"));
const geography=JSON.parse(readFileSync(dir+"/geography.json","utf8"));
assert.equal(cellM,500);
const clamp=(n,high)=>Math.min(high,Math.max(0,n));
const mix=(a,b,t)=>a+(b-a)*t;
const sequence=(n,fn)=>Array.from({length:n},(_,i)=>fn(i));
const sampleIndex=(x,z)=>z*(nx+1)+x;

// The atlas has 56 rows of 160 m. Center the remaining 40 m of survey
// north and south. Retain relative elevations in integer centimetres.
function heights(grid){
  assert.equal(grid.length,18);
  for(const row of grid)assert.equal(row.length,24);
  const sample=(x,z)=>{
    const u=clamp(x/cellM-.5,23),v=clamp((z+20)/cellM-.5,17);
    const at=row=>mix(grid[row][Math.floor(u)],grid[row][Math.ceil(u)],u%1);
    return mix(at(Math.floor(v)),at(Math.ceil(v)),v%1);
  };
  const datum=sample(nx*span/2,nz*span/2);
  const raw=sequence((nx+1)*(nz+1),i=>Math.round(sample(i%(nx+1)*span,Math.floor(i/(nx+1))*span)-datum));
  // Limit the background height gradient to 3% per sampling axis.
  // Flatten each deed independently in the terrain mesh.
  const links=raw.map(()=>[]);
  for(let z=0;z<=nz;z++)for(let x=0;x<=nx;x++){
    const i=sampleIndex(x,z);
    const edge=j=>{
      links[i].push(j);
      links[j].push(i);
    };
    if(x<nx)edge(i+1);
    if(z<nz)edge(i+nx+1);
  }
  const rise=3*span;
  function envelope(sign){
    const h=raw.map(y=>y*sign);
    const queue=h.map((_,i)=>i),pending=new Uint8Array(h.length).fill(1);
    for(let n=0;n<queue.length;n++){
      const i=queue[n];
      pending[i]=0;
      for(const j of links[i]){
        if(h[j]<=h[i]+rise)continue;
        h[j]=h[i]+rise;
        if(!pending[j]){queue.push(j);pending[j]=1;}
      }
    }
    return h;
  }
  const lo=envelope(1),hi=envelope(-1);
  const floor=lo.map((y,i)=>Math.round((y-hi[i])/2));
  let steepest=0;
  for(let z=0;z<=nz;z++)for(let x=0;x<=nx;x++){
    const i=sampleIndex(x,z);
    if(x<nx)steepest=Math.max(steepest,Math.abs(floor[i]-floor[i+1]));
    if(z<nz)steepest=Math.max(steepest,Math.abs(floor[i]-floor[i+nx+1]));
  }
  assert.ok(steepest<=3*span);
  return {datumCm:Math.round(datum),junctionCm:floor,peakGradePercent:1.5*steepest/span};
}

function neighbourhood(region){
  const {rows,columns}=geography[region];
  const roofs=Buffer.from(columns,"base64");
  assert.equal(rows.length,nx*nz*2);
  assert.equal(roofs.length,rows.length*64);
  // Some map extracts contain very few building polygons. Streets and
  // surveyed residential use remain meaningful there, even in a dense row
  // with no individual roofs drawn. Do not infer density from a city centre.
  const sparse=rows.reduce((sum,row)=>sum+row[0],0)<rows.length*5;
  const scores=rows.map(([built,roads,homes,green,other])=>
    Math.min(100,built+(sparse ? 2.8 : 1.5)*roads+(sparse ? .24 : .08)*homes)-green*.28-other*.32);
  return rows.map(([built,,homes,green,other],row)=>{
    const x=Math.floor(row/2)%nx;
    const neighbours=[scores[row^1]];
    if(x)neighbours.push(scores[row-2]);
    if(x<nx-1)neighbours.push(scores[row+2]);
    const score=.7*scores[row]+.3*neighbours.reduce((a,b)=>a+b)/neighbours.length;
    const open=green>=55&&built<14||other>=60;
    const count=open?2:score>=79?10:score>=56?7:score>=31?4:2;
    const models=sequence(count,i=>{
      const left=Math.round(i*64/count),right=Math.round((i+1)*64/count);
      let area=0;
      for(let j=left;j<right;j++)area+=roofs[row*64+j];
      const vacant=area<(right-left)*32*.05&&(homes<20||green>=40)&&(!sparse||score<30);
      if(open||vacant)return "plot";
      return count>=7?"studio":"house";
    });
    return {models,score};
  });
}

function generate(db,output){
  // Only the in-memory survey needs stable fixture identities. Use the
  // restaurant and its physical grid as the seed, keeping all cross-
  // references together without changing randomness in the game server.
  function surveyRoom(region,cell){
    const room=streetRoom(db,content,region,cell);
    const ids=new Map();
    for(const piece of [...room.layout.walls,...room.layout.objects]){
      const kind=piece.id.match(/^(wall|object|pos)_/u)?.[1];
      if(kind)ids.set(piece.id,[kind+"_"+room.restaurant.id,piece.x,piece.y,piece.edge??piece.definitionId].join("/"));
    }
    assert.equal(new Set(ids.values()).size,ids.size,"Duplicate fixture location in "+room.restaurant.id);
    return JSON.parse(JSON.stringify(room,(_,value)=>ids.get(value)??value));
  }
  assert.ok(output.trim(),"Specify a non-empty output directory");
  mkdirSync(output,{recursive:true});
  writeFileSync(output+"/houses.catalog",JSON.stringify({
    studio:residence("studio"),cottage:residence("cottage"),terrace:residence("townhouse"),
    manors:[0,1,2].map(v=>residence("manor",v))}));
  const regions=db.prepare("SELECT id,capacity FROM regions ORDER BY id").all();
  assert.equal(regions.length,13);
  for(const {id,capacity} of regions){
    if(values.region&&id!==values.region)continue;
    const cells=db.prepare("SELECT cell FROM district_sites WHERE region_id=? ORDER BY cell").all(id).map(r=>r.cell);
    const input={region:id,terrain:heights(northFirstCm[id]),density:neighbourhood(id),
      lots:businessLots(id,capacity),cells,counts:[clinicSites(db,id).length,fuelSites(db,id).length,dealerSites(db,id,capacity).length]};
    execFileSync("python",["tools/three/city-sites.py",output],{input:JSON.stringify(input),stdio:["pipe","inherit","inherit"]});
    const stem=output+"/"+id;
    const trip=JSON.parse(readFileSync(stem+".route","utf8"));
    const {walks:survey}=JSON.parse(readFileSync(stem+".json","utf8"));
    const walks=survey.map(({access,...venue})=>({venue,access,room:surveyRoom(id,venue.cell)}));
    writeFileSync(stem+".walks",JSON.stringify(walks));
    writeFileSync(stem+".route",JSON.stringify({...trip,...walks.find(w=>w.venue.cell===trip.venue.cell)}));
  }
}
const {values}=parseArgs({options:{region:{type:"string"},"output-dir":{type:"string",default:dir+"/proposals"}}});
const content=loadContent();
const db=createDatabase(":memory:",content);
try{generate(db,values["output-dir"]);}finally{db.close();}
