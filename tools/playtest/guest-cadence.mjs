// From the repo root, run npm run build:server, then
// node tools/playtest/guest-cadence.mjs [--tables 15000] [--seed 3172026]
// Offline four-top replay. Each sample covers a party's planned order lines.
// Cooking, walking, user inputs and time spent eating are outside these totals.
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {parseArgs} from "node:util";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {restaurantMenu} from "../../dist/server/menu.js";
import {audience,chooseMeal} from "../../dist/server/menu-demand.js";
import {planVisit} from "../../dist/server/meal-sequence.js";
import {applyPreferences,newPreferences,planTopping,talk} from "../../dist/server/table-conversation.js";
import {phaseCount} from "../../dist/server/visual-tasks.js";

const {values}=parseArgs({options:{tables:{type:"string",default:"15000"},seed:{type:"string",default:"3172026"}}});
const tables=Number(values.tables),seed=Number(values.seed);
assert.ok(Number.isSafeInteger(tables) && tables>0,"Use a positive integer for --tables");
assert.ok(Number.isInteger(seed) && seed>=0 && seed<=0xffffffff,"Use an unsigned 32-bit integer for --seed");
const region="us-mid-atlantic",at=Date.UTC(2026,11,13,17);
const script=JSON.parse(readFileSync("packages/game-data/menu/speech.json","utf8"));
const normalize=text=>text.toLowerCase().replace(/[….,!?"’“”:;—']/gu,"").trim();
const words=text=>normalize(text).split(/ +/);

// Independently match the shipped Godot banks, never the answer keys.
// Check that the audio slices and measured lengths are the ones in the catalog.
function loadBank(id){
  const data=readFileSync("apps/client-godot/assets/sound/guests/"+id+".bank");
  const start=data.readUInt32LE(0)+4;
  const index=JSON.parse(data.subarray(4,start).toString("utf8"));
  const rows=new Map();
  let longest=0;
  for(const clip of script.fragments){
    const key=id+"/"+clip.id;
    const [text,offset,size,duration]=index[clip.id]??[];
    assert.equal(text,clip.text,key+" text");
    assert.ok(offset>=0 && size>0 && start+offset+size<=data.length,key+" location");
    assert.equal(data.toString("ascii",start+offset,start+offset+4),"OggS",key+" audio header");
    assert.equal(duration,clip.lengthMs[id],key+" duration");
    assert.ok(!rows.has(normalize(text)),key+" duplicate phrase");
    rows.set(normalize(text),duration);
    longest=Math.max(longest,words(text).length);
  }
  assert.equal(Object.keys(index).length,rows.size,id+" bank size");
  return {rows,longest};
}
const banks=new Map(script.voices.map(({id})=>[id,loadBank(id)]));
function measure(c){
  const {rows,longest}=banks.get(c.voice);
  const tokens=words(c.line);
  let audio=0,count=0;
  for(let start=0;start<tokens.length;){
    let end=Math.min(tokens.length,start+longest);
    while(end>start && !rows.has(tokens.slice(start,end).join(" ")))end--;
    assert.ok(end>start,"Unmatched speech at word "+start+" in "+c.line);
    audio+=rows.get(tokens.slice(start,end).join(" "));
    start=end;
    count++;
  }
  const pauses=c.phraseGaps.reduce((sum,n)=>sum+n,0);
  assert.equal(c.phraseGaps.length,count,"Wrong number of clips in "+c.line);
  assert.equal(c.readMs,audio+pauses+370,"Audio and display disagree for "+c.line);
  return {audio,pauses,playback:audio+pauses,display:c.readMs};
}

function venues(){
  const registry=loadContent(),db=createDatabase(":memory:",registry);
  try{
    return db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND region_id=? ORDER BY rowid")
      .all(region).map(({id})=>({menu:restaurantMenu(db,id),group:audience(db,id,registry,at)}));
  }finally{db.close();}
}

function replay(party,{menu,group}){
  const meal=chooseMeal(menu,group,Math.random());
  if(!meal)return;
  const {menuId,drinkId,quantity}=meal;
  const budget=meal.budget-group.base-meal.price-meal.extra;
  const person=newPreferences(party,"T1",menu.sides,menu.bulk,4);
  person.board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
  const plan=person.plan=planVisit(party,menu,menuId,drinkId,budget);
  planTopping(person,party,menuId,drinkId,quantity,budget,menu);
  const lines=[];
  function request(part,item,after=false){
    const activity_id=part==="drink"?"server-contextual-greeting":"server-seat-order";
    const task={party_id:party,id:party+part+after,activity_id,owner_role_id:"server",phase_index:0};
    const context={part,item,after,menuId,drinkId,quantity,offeredMains:menu.mains,offeredDrinks:menu.drinks};
    applyPreferences(context,activity_id,JSON.stringify(person));
    for(;task.phase_index<phaseCount(task,context);task.phase_index++){
      const {conversation}=talk(task,context);
      if(conversation.line)lines.push(conversation);
    }
  }
  request("drink");
  if(plan.starter)request("starter",plan.starter);
  request("main");
  if(plan.refill)request("refill",plan.refill);
  if(plan.dessert)request("dessert",plan.dessert);
  if(plan.after)request("refill",plan.after,true);
  const order=person.npcChoice;
  if(order)for(const extra of [...order.modifierLabels,...order.sideModifierLabels]){
    assert.ok(lines.some(c=>normalize(c.line).includes(normalize(extra))),party+" omitted "+extra);
  }
  return {lines,customized:!!order};
}

const round=n=>Number(n.toFixed(3));
function stats(values){
  values.sort((a,b)=>a-b);
  const percentile=p=>round(values[Math.floor(p*values.length)]);
  const mean=round(values.reduce((a,b)=>a+b,0)/values.length);
  return {mean,p10:percentile(.1),median:percentile(.5),p90:percentile(.9)};
}
const houses=venues(),counts={},pauses=[];
const durations={audio:[],pauses:[],playback:[],display:[]};
let sampled=0,lines=0,wordCount=0,characters=0,speakers=0,customized=0;
// chooseMeal also rolls Math.random internally. Keep both draws reproducible.
const random=Math.random;
let state=seed;
Math.random=()=>((state=(Math.imul(state,1664525)+1013904223)>>>0)/4294967296);
try{
  for(let i=0;i<tables;i++){
    const party=replay("party-"+i,houses[i%houses.length]);
    if(!party)continue;
    sampled++;
    customized+=Number(party.customized);
    speakers+=new Set(party.lines.map(c=>c.speaker.seat)).size;
    const total={audio:0,pauses:0,playback:0,display:0};
    for(const c of party.lines){
      const times=measure(c);
      for(const key of Object.keys(total))total[key]+=times[key];
      counts[c.part]=(counts[c.part]??0)+1;
      wordCount+=c.line.split(/\s+/).length;
      characters+=c.line.length;
      pauses.push(c.pauseMs);
      lines++;
    }
    for(const key of Object.keys(total))durations[key].push(total[key]/1000);
  }
}finally{Math.random=random;}
assert.ok(sampled>0 && lines>0,"No guests placed an order");
const secondsPerTable=Object.fromEntries(Object.entries(durations).map(([key,series])=>[key,stats(series)]));
console.log(JSON.stringify({
  region,date:new Date(at).toISOString(),restaurants:houses.length,seed,attempted:tables,tables:sampled,dinersPerTable:4,
  voices:banks.size,clipsPerVoice:script.fragments.length,customized,lines,counts,
  meanPerTable:{lines:round(lines/sampled),speakers:round(speakers/sampled),words:round(wordCount/sampled),characters:round(characters/sampled)},
  basePauseMsPerLine:stats(pauses),secondsPerTable
},null,2));
