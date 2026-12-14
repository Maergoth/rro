import {mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
import assert from "node:assert/strict";
import * as raw from "./recipes.mjs";
import {buildSpeech,temperatures} from "./speech.mjs";
import {guide} from "./guide.mjs";
import {compose,selection} from "./order.mjs";
import {illustration} from "./art.mjs";

const root=fileURLToPath(new URL("../../packages/game-data/menu/",import.meta.url));
const check=process.argv.includes("--check");
if(!check)mkdirSync(root,{recursive:true});
function emit(name,contents){
  const value=typeof contents==="string"?contents.trimEnd()+"\n":JSON.stringify(contents,null,2)+"\n";
  if(check)assert(readFileSync(root+name,"utf8").replaceAll("\r\n","\n")===value,name+" differs. Run node tools/menu/generate.mjs");
  else writeFileSync(root+name,value);
}

const originals=new Set("house special tasting fries salad potatoes vegetables tomato garden cake sundae orange berry lime soda sunset".split(" "));
const toppings=raw.toppings.map(([id,label,fee,cost])=>({id,label,priceCents:+fee,ingredientCents:+cost}));
const quantities=[{id:"one",label:"One plate",count:1},{id:"two",label:"Two plates",count:2}];
const defaults={soda:[320,55],lime:[260,20],orange:[230,14],berry:[230,8],sunset:[145,3]};
const pouring={
  orange:[[10,"ff982f"],[25,"df9f57"],[7,"72c8df"]],
  berry:[[18,"c84271"],[14,"ef5c59"],[12,"d79341"]],
  lime:[[20,"95cd35"],[7,"72c8df"]],soda:[[5,"49c1e9"]],
  sunset:[[32,"d98c36"],[14,"ffce42"],[92,"cf274e"]]
};
function mix(id,base,formula){
  return formula.split(",").map((pair,i)=>{
    const [label,amount]=pair.split(":"),ml=+amount;
    const [tempo,color]=pouring[base][i];
    const msPerMl=id===base?tempo:Math.max(4,Math.round(tempo*+raw.drinks.find(r=>r[0]===base)[9].split(",")[i].split(":")[1]/ml));
    return {label,ml,msPerMl,color};
  });
}
const items=[];
function add(kind,row){
  const [id,label,base]=row;
  let family,price,cost,weight,temp,group,protein=null,seconds="",defaultSideId=null,formula;
  if(kind==="main"){
    [,,,protein,family,price,cost,weight,seconds,defaultSideId,group]=row;
    temp=protein==="chicken"?"fixed":["pork","plant","seafood"].includes(protein)?"cooked":"full";
  }else if(kind==="side"){
    [,,,family,price,cost,weight,group]=row;
    temp="fixed";
  }else{
    [,,,family,price,cost,weight,temp,group,formula]=row;
    if(kind==="starter" && base==="tomato")seconds=({tomato:"240",zucchini:"205",peppers:"155","cheese-toast":"125",pineapple:"175","stuffed-mushrooms":"290"})[id];
  }
  const temperatureIds=raw.temperatureGroups[temp].split(" ").filter(Boolean);
  const [maxToppings,choices]=raw.groups[group];
  const toppingIds=choices.split(" ").filter(Boolean);
  const stageSeconds=seconds?seconds.split(",").map(Number):[];
  const pours=kind==="drink"?mix(id,base,formula):[];
  const targetSeconds={main:900,starter:480,dessert:360}[kind]??0;
  const steps=stageSeconds.length||pours.length||1;
  items.push({id,label,kind,family,base,original:originals.has(id),priceCents:+price,ingredientCents:+cost,
    weight:+weight,protein,steps,stageSeconds,targetSeconds,temperatureIds,
    defaultTemperatureId:temperatureIds.includes("medium")?"medium":temperatureIds.includes("hot")?"hot":
      temperatureIds.includes("chilled")?"chilled":temperatureIds[0]??null,
    toppingIds,maxToppings,sideCount:kind==="main"?1:0,defaultSideId,
    quantityIds:kind==="main"?["one","two"]:["one"],fragmentId:"item."+id,
    ...(kind==="drink"?{mix:pours,toleranceMs:defaults[base][0],ml:pours.reduce((s,p)=>s+p.ml,0)}:{})});
}
for(const kind of ["main","side","starter","dessert","drink"])for(const entry of raw[kind+"s"])add(kind,entry);
const catalog={version:1,currency:"USD",items,temperatures,toppings,quantities};
const speech=buildSpeech(items,toppings);
for(const list of [items,temperatures,toppings,quantities,speech.fragments,speech.voices]){
  assert.equal(new Set(list.map(e=>e.id)).size,list.length,"Duplicate id");
  for(const row of list)assert.match(row.id,/^[a-z0-9]+([.-][a-z0-9]+)*$/);
}
assert.equal(new Set(items.map(e=>e.label.toLowerCase())).size,items.length);
assert.equal(items.filter(e=>e.original).length,originals.size);
assert.ok(items.length-originals.size>=100);
assert.equal(speech.voices.filter(v=>v.gender==="male").length,3);
assert.equal(speech.voices.filter(v=>v.gender==="female").length,3);
for(const item of items){
  const {kind,id,base}=item;
  assert(items.some(o=>o.kind===kind && o.id===base && o.original),id+" has no board");
  assert(Number.isInteger(item.priceCents) && item.priceCents>=0 && item.ingredientCents>0 && item.weight>0,id);
  assert(item.maxToppings<=item.toppingIds.length && item.toppingIds.every(key=>toppings.some(t=>t.id===key)),id);
  assert.equal(item.temperatureIds.length===0,kind==="side" || item.protein==="chicken",id);
  assert(item.temperatureIds.every(key=>temperatures.some(t=>t.id===key)),id);
  assert(speech.fragments.some(f=>f.id===item.fragmentId),id);
  if(kind==="main"){
    assert.equal(item.stageSeconds.length,{house:1,special:2,tasting:3}[base],id);
    assert(items.some(s=>s.kind==="side" && s.id===item.defaultSideId),id);
    assert(item.stageSeconds[0]*1.24+item.stageSeconds.slice(1).reduce((a,b)=>a+b,0)<item.targetSeconds,id);
  }
  if(kind==="drink"){
    assert.equal(item.mix.length,pouring[base].length,id);
    assert(item.mix.every(p=>p.ml>0 && p.msPerMl>0 && p.label && p.color.length===6),id);
  }
}
emit("catalog.json",catalog);
emit("speech.json",speech);
guide(catalog,speech,emit);
const local=name=>new URL(name,import.meta.url);
const text=name=>readFileSync(local(name),"utf8").replaceAll("\r\n","\n");
const html=text("directory.html")
  .replace("/* MENU_DATA */",()=> "const catalog="+JSON.stringify(catalog)+"; const speech="+JSON.stringify(speech)+
    "; const packed=/* VOICE_BANKS */null;\n"+[illustration,compose,selection].join("\n").replaceAll("\r\n","\n"))
  .replace("/* DIRECTORY_CODE */",()=>text("directory.js"));
if(!check)mkdirSync(local("../../docs/menu/"),{recursive:true});
emit("../../../docs/menu/index.html",html);
// Include art in the exported client through a script dependency, without
// requiring loose JSON assets or an editor import for each recipe.
const icons=[],artById={};
for(const item of catalog.items){
  const svg=illustration(item).replace("<svg ", '<svg width="116" height="96" ').replace('fill="#213e3e20"', 'fill="#213e3e" fill-opacity=".13"');
  if(!icons.includes(svg))icons.push(svg);
  artById[item.id]=icons.indexOf(svg);
}
emit("../../../apps/client-godot/scripts/menu_art.gd",[
  "# Generated by tools/menu/generate.mjs from tools/menu/art.mjs.",
  "extends RefCounted","const LOOKUP := "+JSON.stringify(artById,null,"\t"),
  "const ICONS := "+JSON.stringify(icons,null,"\t")
].join("\n"));
if(process.argv.includes("--portable")){
  const banks={};
  for(const voice of speech.voices){
    const data=readFileSync(local("../../apps/client-godot/assets/sound/guests/"+voice.id+".bank"));
    const start=4+data.readUInt32LE(0);
    const entries=JSON.parse(data.subarray(4,start));
    for(const phrase of speech.fragments){
      const [word,pos,len,duration,pause]=entries[phrase.id];
      assert.equal(word,phrase.text,voice.id+" "+phrase.id);
      assert.equal(data.toString("ascii",start+pos,start+pos+4),"OggS");
      assert(pos>=0 && start+pos+len<=data.length && duration>0 && pause>=0);
    }
    banks[voice.id]=data.toString("base64");
  }
  if(!check){
    mkdirSync(local("../../run/models/"),{recursive:true});
    writeFileSync(local("../../run/models/Menu-book.html"),html.replace("/* VOICE_BANKS */null",()=>JSON.stringify(banks)));
  }
}
console.log(items.length+" menu items, "+(items.length-originals.size)+" additions, "+speech.fragments.length+" reusable fragments for "+speech.voices.length+" voices.");
