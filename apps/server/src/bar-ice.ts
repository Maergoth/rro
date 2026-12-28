import {ApiError,type Database} from "./types.js";
import {prepareOnce} from "./statements.js";
import {newId} from "./database.js";
import {handsBusy,near,workStop,markWorkPoints} from "./floor-work.js";
import {inventory,prepSteps,type Recipe} from "./bar-stock.js";
import type {BottleLoad} from "./bar-service.js";
import type {ContentRegistry} from "./content.js";

type Row=Record<string,any>;
const CAPACITY=36,PAIL=12;
const read=prepareOnce("SELECT * FROM bar_ice WHERE shift_id=? AND well=?");
const all=prepareOnce("SELECT * FROM bar_ice WHERE shift_id=?");
const save=prepareOnce(`INSERT INTO bar_ice(shift_id,well,remaining,cracked_at,hot_left,changed,npc_pail) VALUES(?,?,?,?,?,?,?)
  ON CONFLICT(shift_id,well) DO UPDATE SET remaining=excluded.remaining,cracked_at=excluded.cracked_at,
    hot_left=excluded.hot_left,changed=excluded.changed,npc_pail=excluded.npc_pail`);
const pails=prepareOnce("SELECT character_id,ice_pail FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL AND ice_pail IS NOT NULL");
const setPail=prepareOnce("UPDATE shift_presences SET ice_pail=? WHERE service_shift_id=? AND character_id=? AND left_at IS NULL");
const release=prepareOnce("UPDATE bar_glasses SET status='waiting',well=NULL,mixer=NULL,started=NULL WHERE id=? AND shift_id=? AND well=? AND mixer=? AND status='mixing'");

function describe(row?:Row){
  const remaining=Number(row?.remaining??CAPACITY),hotLeft=Number(row?.hot_left??0);
  return {capacity:CAPACITY,remaining,crackedAt:Number(row?.cracked_at??0),hotLeft,loadsLeft:Math.ceil((CAPACITY-remaining)/PAIL)};
}
type Fill=ReturnType<typeof describe>;
export function iceNeeded(recipe:Recipe){
  return prepSteps(recipe).iceScoops;
}
export function iceMachine(layout:Row):string{
  const id=layout.iceMachine?.id;
  return id && (!layout.interactionPoints || layout.interactionPoints[id]?.length)?id:"";
}

export function wellLevels(db:Database,shift:string,layout?:Row){
  const ice:Record<string,Fill>={};
  for(const obj of layout?.objects??[])if(obj.definitionId==="bar-well")ice[obj.id]=describe();
  for(const row of all(db).all(shift))ice[String(row.well)]=describe(row);
  return ice;
}

export function barIce(db:Database,shift:string,layout:Row){
  return {ice:wellLevels(db,shift,layout),machineId:iceMachine(layout),
    pails:Object.fromEntries(pails(db).all(shift).map(p=>[String(p.character_id),String(p.ice_pail)]))};
}

export function checkIce(db:Database,shift:string,well:string,recipe:Recipe,now?:number){
  takeIce(db,shift,well,iceNeeded(recipe),now);
}

export function takeIce(db:Database,shift:string,well:string,amount:number,now?:number){
  const current=describe(read(db).get(shift,well));
  if(current.crackedAt)throw new ApiError(409,"Glass in Ice. Clear the well and refill it first.");
  if(!Number.isInteger(amount) || amount<0 || amount>2)throw new ApiError(400,"Invalid ice amount.");
  if(amount>current.remaining)throw new ApiError(409,"Fill an ice bucket at the kitchen machine.");
  if(amount && now!==undefined)save(db).run(shift,well,current.remaining-amount,0,0,now,null);
}

// A collision is a discrete local input, like a mis-pour. Validate ownership,
// station, ingredient and stock here. A replay cannot break a second bottle.
export function shatter(db:Database,house:string,shift:string,worker:string,well:string,recipe:Recipe,p:Row,now:number){
  const product=inventory(db,house,now).find(row=>row.id===p.item);
  if(!product || !product.available || ![p.index,p.other].every(i=>Number.isInteger(i)&&i>=0&&i<7) ||
      p.index===p.other || !recipe.ingredients.some(i=>i.id===p.item))throw new ApiError(400,"Invalid bottle collision.");
  if(!release(db).run(p.ticketId,shift,well,worker).changes &&
    !db.prepare("DELETE FROM bar_prepared WHERE id=? AND shift_id=? AND well=? AND mixer=? AND slot IS NULL")
      .run(p.ticketId,shift,well,worker).changes)throw new ApiError(409,"That drink is no longer yours.");
  db.prepare("UPDATE bar_stock SET loaded=max(0,loaded-?) WHERE restaurant_id=? AND item=?").run(product.unitMl,house,product.id);
  save(db).run(shift,well,0,now,3,now,null);
  return {broken:true,wellId:well};
}

function needed(v:Fill){
  if(v.hotLeft)return "hot";
  return v.remaining<CAPACITY?"ice":"";
}

function deposit(db:Database,shift:string,well:string,v:Fill,pail:string,now:number){
  if(!pail || needed(v)!==pail)throw new ApiError(409,"The well changed. Check the ice before pouring.");
  const hot=pail==="hot",remaining=hot?0:Math.min(CAPACITY,v.remaining+PAIL);
  const hotLeft=hot?v.hotLeft-1:0;
  const cracked=remaining===CAPACITY?0:v.crackedAt;
  save(db).run(shift,well,remaining,cracked,hotLeft,now,null);
  return {remaining,hotLeft,clean:!cracked};
}

// Two visits per bucket. Movement cancels the current timed interaction,
// never the contents of an already filled bucket. No progress ticks.
export function iceCommand(db:Database,reg:ContentRegistry,layout:Row,current:Row,wells:{id:string}[],p:Row,now:number,loads:Map<string,BottleLoad>){
  const shift=current.service_shift_id,worker=current.character_id,operation=p.operation;
  const held=current.ice_pail,load=loads.get(worker);
  if(operation==="drop"){
    if(held)setPail(db).run(null,shift,worker);
    loads.delete(worker);
    return {dropped:true};
  }
  if(operation==="cancel"){
    if(load && load.id===p.loadId && load.item.startsWith("pail/"))loads.delete(worker);
    return {canceled:true};
  }
  if(!["pour","ice","hot"].includes(operation))throw new ApiError(400,"Choose a bucket action.");
  markWorkPoints(layout,reg);
  const pour=operation==="pour",target=pour?String(p.wellId):iceMachine(layout);
  if(!target || (pour?!wells.some(w=>w.id===target):p.objectId!==target))throw new ApiError(409,"Choose a working station.");
  const stop=workStop(layout,reg,"",{},0,target);
  if(!stop || !near(current,stop,layout))throw new ApiError(409,"Move closer to the "+(pour?"ice well.":operation==="hot"?"hot tap on the ice machine.":"ice machine."));
  if(current.serving_tray && !current.tray_at || handsBusy(db,shift,worker) ||
    db.prepare("SELECT 1 FROM bar_glasses WHERE shift_id=? AND status='mixing' AND mixer=?").get(shift,worker) ||
    db.prepare("SELECT 1 FROM bar_prepared WHERE shift_id=? AND slot IS NULL AND mixer=?").get(shift,worker) ||
    db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shift,worker))
    throw new ApiError(409,"Free your hands before using the bucket.");
  const state=pour?describe(read(db).get(shift,target)):undefined;
  if(pour){
    if(!held || needed(state!)!==held)throw new ApiError(409,"Check the ice well before pouring.");
  }else{
    if(held)throw new ApiError(409,"You are carrying a bucket already.");
    if(!all(db).all(shift).some(r=>wells.some(w=>w.id===r.well)&&needed(describe(r))===operation))
      throw new ApiError(409,"No well needs that bucket right now.");
  }
  const item="pail/"+operation;
  if(p.loadId===undefined){
    const durationMs=operation==="hot"?25_000:20_000;
    const id=newId("pail");
    loads.set(worker,{id,shift,well:target,item,readyAt:now+durationMs});
    return {loadId:id,durationMs};
  }
  if(!load || load.id!==p.loadId || load.shift!==shift || load.item!==item || load.well!==target || now>load.readyAt+30_000)
    throw new ApiError(409,"Bucket work interrupted. Start again.");
  if(now<load.readyAt)throw new ApiError(409,"Still working on this bucket.");
  loads.delete(worker);
  if(!pour){
    setPail(db).run(operation,shift,worker);
    return {carryingPail:operation};
  }
  const result=deposit(db,shift,target,state!,held,now);
  setPail(db).run(null,shift,worker);
  return {poured:held,...result};
}

// NPCs make the same trips. Use the normal coworker planner for travel and
// work time. A revision prevents an old route undoing another worker’s pour.
export function iceJobs(db:Database,shift:string,wells:string[],layout:Row,now:number,human:boolean){
  const jobs=[];
  for(const row of all(db).all(shift)){
    const well=String(row.well),v=describe(row),kind=needed(v),at=Number(row.changed);
    if(!kind || !wells.includes(well) || !v.crackedAt && v.remaining>PAIL)continue;
    // Give staff a head start, then let relief continue without a new
    // ninety-second wait after every trip. Yield to an actual bucket carrier.
    if(human && !row.npc_pail && (now-(v.crackedAt||at)<90_000 || pails(db).all(shift).some(p=>p.ice_pail===kind)))continue;
    const pour=row.npc_pail===kind;
    const target=pour?well:iceMachine(layout);
    if(!target)continue;
    const id="ice/"+well+"/"+at+"/"+kind+(pour?"/pour":"/fill");
    jobs.push({id,party_id:null,activity_id:"bartender-restock",owner_role_id:"bartender",priority:128,
      due_at:at+60_000,created_at:at,updated_at:at,phase_index:0,context_json:JSON.stringify({mixAt:target}),
      barJob:{id,well,target,kind,pour,at,ms:!pour&&kind==="hot"?25_000:20_000}});
  }
  return jobs;
}

export function npcIce(db:Database,shift:string,job:Row,now:number){
  const row=read(db).get(shift,job.well);
  if(!row || row.changed!==job.at || needed(describe(row))!==job.kind)return;
  if(job.pour){
    if(row.npc_pail===job.kind)deposit(db,shift,job.well,describe(row),job.kind,now);
  }else if(!row.npc_pail)db.prepare("UPDATE bar_ice SET npc_pail=?,changed=? WHERE shift_id=? AND well=?")
    .run(job.kind,now,shift,job.well);
}
