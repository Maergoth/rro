// Both catalog audits run with isolated settings and identical staged inputs.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {furnitureById} from "../../dist/server/home-layout.js";

const data="apps/client-godot/runtime3d/data/";
const load=file=>JSON.parse(fs.readFileSync(file,"utf8"));
export const catalog=load(data+"catalog.json").models;
export const supply=load(data+"supply.json").items;
export const menu=load("packages/game-data/menu/catalog.json").items;
export const furniture=[...furnitureById.values()];

export const metadata=new Map();
for(const m of catalog)metadata.set(m.key,{group:m.category==="Utility points"?"Utilities":({F:"Restaurant furniture",B:"Base floors and walls",C:"Crew",P:"Props"})[m.key[0]]??"Equipment",name:m.name});
for(const item of supply)for(const [i,v] of item.variants.entries()){
  const family="supply-"+item.code;
  const group=item.bay==="personal"?"Personal vehicles":item.zone==="Fleet"?"Fleet":"Supplies";
  metadata.set(family+"/V"+i,{group,name:item.name+" · "+v.tier,family});
}
for(const def of furniture)metadata.set("home/"+def.id,{group:"Home furniture",name:def.name,flat:def.carpet});
for(const dish of menu)metadata.set("plate/"+dish.id,{group:"Food and drinks",name:dish.label});
export const groups={finish:"Finish variants",ground:"Ground",building:"Buildings",tree:"Trees",garden:"Garden",
  bicycle:"Street bicycles",house:"Stairs",service:"Service and tables",land:"Landscape",wear:"Wardrobe"};

export function measure(folder,script,files){
  const output=path.resolve("run/repo-verify",folder);
  const here=file=>path.join(output,file);
  const write=(file,body)=>fs.writeFileSync(here(file),JSON.stringify(body,null,2)+"\n");
  fs.mkdirSync(output,{recursive:true});
  write("definitions.json",{furniture,menu});
  const exe=process.env.GODOT||"godot";
  const start=Date.now();
  const probe=spawnSync(exe,["--headless","--audio-driver","Dummy","--path","apps/client-godot",
    "--script",path.resolve("tools/three/"+script+".gd"),"--",output],
    {encoding:"utf8",timeout:180000,windowsHide:true,env:{...process.env,APPDATA:output,LOCALAPPDATA:output,XDG_DATA_HOME:output}});
  if(probe.error)throw probe.error;
  const log=probe.stdout+probe.stderr;
  fs.writeFileSync(here("probe.log"),log);
  if(probe.status!==0||/ERROR:|WARNING:/.test(log))throw Error(log.slice(0,2000));
  for(const name of files)assert(fs.statSync(here(name)).mtimeMs>=start-1000,"Missing fresh "+name);
  return {here,write,read:name=>load(here(name))};
}
