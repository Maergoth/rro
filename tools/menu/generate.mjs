import {existsSync,mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
import {basename} from "node:path";
import assert from "node:assert/strict";
import * as raw from "./recipes.mjs";
import {buildSpeech,temperatures} from "./speech.mjs";
import {guide} from "./guide.mjs";
import {compose,selection} from "./order.mjs";
import {buildMenuArt,illustration} from "./art.mjs";

const root=fileURLToPath(new URL("../../packages/game-data/menu/",import.meta.url));
const preview=process.argv.includes("--preview")?process.argv[process.argv.indexOf("--preview")+1]:null;
if(process.argv.includes("--preview"))assert(preview?.endsWith(".bank"),"Supply --preview path/to/voice.bank");
const check=process.argv.includes("--check") || !!preview;
if(!check)mkdirSync(root,{recursive:true});
function emit(name,contents){
  const value=typeof contents==="string"?contents.trimEnd()+"\n":JSON.stringify(contents,null,2)+"\n";
  if(check)assert(readFileSync(root+name,"utf8").replaceAll("\r\n","\n")===value,name+" differs. Run node tools/menu/generate.mjs");
  else writeFileSync(root+name,value);
}

const originals=new Set("house special tasting fries salad potatoes vegetables tomato garden cake sundae orange berry lime soda sunset".split(" "));
const toppings=raw.toppings.map(([id,label,fee,cost])=>({id,label,priceCents:+fee,ingredientCents:+cost}));
for(const t of [...toppings]){
  if(t.id==="no-tomato"){
    Object.assign(t,{baseId:"sliced-tomato",portion:"none"});
    continue;
  }
  const name=t.label.replace(/^A /,"").toLowerCase();
  toppings.push({id:"extra-"+t.id,baseId:t.id,portion:"extra",label:"Extra "+name,
    priceCents:t.priceCents*2,ingredientCents:t.ingredientCents*2});
  toppings.push({id:"side-"+t.id,baseId:t.id,portion:"side",label:t.label+" on the side",
    priceCents:t.priceCents,ingredientCents:t.ingredientCents});
}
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
    temp=["chicken","egg","griddle"].includes(protein)?"fixed":["pork","plant","seafood"].includes(protein)?"cooked":"full";
  }else if(kind==="side"){
    [,,,family,price,cost,weight,group]=row;
    temp="fixed";
  }else{
    [,,,family,price,cost,weight,temp,group,formula]=row;
    if(kind==="starter" && base==="tomato")seconds=({tomato:"240",zucchini:"205",peppers:"155","cheese-toast":"125",pineapple:"175","stuffed-mushrooms":"290",
      wings:"405",nachos:"220","mozzarella-sticks":"190",calamari:"175",dumplings:"280","crab-cakes":"345","spinach-dip":"285",
      pretzel:"150","tomato-soup":"90","onion-soup":"210",chowder:"120","chicken-noodle":"90"})[id];
  }
  const temperatureIds=raw.temperatureGroups[temp].split(" ").filter(Boolean);
  const [maxToppings,choices]=raw.groups[group];
  const toppingIds=choices.split(" ").filter(Boolean);
  const modifierIds=toppingIds.flatMap(id=>{
    const base=id==="no-tomato"?"sliced-tomato":id;
    return [id,"extra-"+base,"side-"+base];
  });
  const stageSeconds=seconds?seconds.split(",").map(Number):[];
  const pours=kind==="drink"?mix(id,base,formula):[];
  const targetSeconds={main:900,starter:480,dessert:360}[kind]??0;
  const steps=stageSeconds.length||pours.length||1;
  items.push({id,label,kind,family,base,original:originals.has(id),priceCents:+price,ingredientCents:+cost,
    weight:+weight,protein,steps,stageSeconds,targetSeconds,temperatureIds,
    defaultTemperatureId:temperatureIds.includes("medium")?"medium":temperatureIds.includes("hot")?"hot":
      temperatureIds.includes("chilled")?"chilled":temperatureIds[0]??null,
    toppingIds,modifierIds,maxToppings,...(group==="salad"?{dressingIds:raw.dressings}:{}),sideCount:kind==="main"?1:0,defaultSideId,
    askTemperature:kind==="drink" && family==="Tea" && temperatureIds.length>1,fragmentId:"item."+id,
    ...(kind==="drink"?{mix:pours,toleranceMs:defaults[base][0],ml:pours.reduce((s,p)=>s+p.ml,0)}:{})});
}
for(const kind of ["main","side","starter","dessert","drink"])for(const entry of raw[kind+"s"])add(kind,entry);
const catalog={version:2,currency:"USD",items,temperatures,toppings,dressings:raw.dressings};
const speech=buildSpeech(items,toppings);
// Store clip lengths, never audio, in server data. A first generation can
// precede recording new words. --portable requires all six complete banks.
for(const v of speech.voices){
  const path=new URL("../../apps/client-godot/assets/sound/guests/"+v.id+".bank",import.meta.url);
  if(!existsSync(path) && !process.argv.includes("--portable") && !check)continue;
  const data=readFileSync(path);
  const entries=JSON.parse(data.subarray(4,4+data.readUInt32LE()));
  for(const f of speech.fragments){
    const entry=entries[f.id];
    if(entry?.[0]===f.text)(f.lengthMs??={})[v.id]=entry[3];
  }
}
for(const list of [items,temperatures,toppings,speech.fragments,speech.voices]){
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
  assert(item.modifierIds.every(key=>toppings.some(t=>t.id===key)),id+" modifier");
  const fixed=kind==="side" || (kind==="starter" && base==="garden") || ["chicken","egg","griddle"].includes(item.protein);
  assert.equal(item.temperatureIds.length===0,fixed,id);
  if(kind==="starter" && base==="tomato")assert(item.stageSeconds[0]>0,id);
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
const {layouts,urls}=buildMenuArt(items,readFileSync(local("../../apps/client-godot/assets/menu/illustrations.bank")));
emit("../../../apps/client-godot/assets/menu/layouts.bank",JSON.stringify(layouts));
const html=text("directory.html")
  .replace("/* MENU_DATA */",()=> "const catalog="+JSON.stringify(catalog)+"; const speech="+JSON.stringify(speech)+
    ";\nconst sprites="+JSON.stringify(urls,null,1)+";\nconst layouts="+JSON.stringify(layouts)+";\n"+
    "const packed=/* VOICE_BANKS */null;\n"+[illustration,compose,selection].join("\n").replaceAll("\r\n","\n"))
  .replace("/* DIRECTORY_CODE */",()=>text("directory.js"));
if(!check)mkdirSync(local("../../docs/menu/"),{recursive:true});
emit("../../../docs/menu/index.html",html);
if(process.argv.includes("--portable") || preview){
  const banks={};
  const cast=speech.voices.map(v=>v.id);
  if(preview)cast.push("guest");
  for(const id of cast){
    const data=readFileSync(id==="guest"?preview:local("../../apps/client-godot/assets/sound/guests/"+id+".bank"));
    const start=4+data.readUInt32LE(0);
    const entries=JSON.parse(data.subarray(4,start));
    for(const phrase of speech.fragments){
      const [word,pos,len,duration,pause,variants=[]]=entries[phrase.id];
      assert.equal(word,phrase.text,id+" "+phrase.id);
      assert(duration>0 && pause>=0);
      for(const [offset,size] of [[pos,len],...variants]){
        assert.equal(data.toString("ascii",start+offset,start+offset+4),"OggS");
        assert(offset>=0 && size>4 && start+offset+size<=data.length);
      }
    }
    banks[id]=data.toString("base64");
  }
  if(preview || !check){
    // Never include personal recordings in the public page, ordinary portable
    // book, shared speech timings, or any of the six installed game voices.
    const folder=local(preview?"../../run/voice/review/":"../../run/models/");
    mkdirSync(folder,{recursive:true});
    const name=preview?"Menu-book-"+basename(preview,".bank").replace(/[^a-zA-Z0-9_-]/g,"-")+".html":"Menu-book.html";
    const target=new URL(name,folder);
    writeFileSync(target,html.replace("/* VOICE_BANKS */null",()=>JSON.stringify(banks)));
    console.log(fileURLToPath(target));
  }
}
console.log(items.length+" menu items, "+(items.length-originals.size)+" additions, "+speech.fragments.length+" reusable fragments for "+speech.voices.length+" voices.");
