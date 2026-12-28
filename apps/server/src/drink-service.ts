import {recipeItem,type Board} from "./menu-board.js";
import {counterId} from "./dining-tables.js";
import {restaurantMenu} from "./menu.js";
import {barRecipe} from "./bar-stock.js";
import {softDrinkCapacity,softDrinkOptions} from "./soft-drinks.js";
import {availableDispensers,barWells,houseBarWells,houseDispensers} from "./bar-access.js";
import {markWorkPoints,near,workStop} from "./floor-work.js";
import {ApiError,type Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {BEVERAGE} from "./mastery.js";
import {glass,trayContents} from "./service-pass.js";

type Context=Record<string,unknown>;
// Practice and live service accept one complete glass, with no overlapping
// holds. A tap, a pump stroke and an infusion still use their own step judge.
export function checkedPours(parts:unknown,count:number,availableMs:number){
  if(!Array.isArray(parts) || !parts.length || parts.length!==count)
    throw new ApiError(400,"Finish the whole drink before keeping it.");
  let elapsed=0;
  for(const part of parts){
    const duration=Array.isArray(part?.inputs)?part.inputs.at(-1):null;
    if(!Number.isSafeInteger(duration) || duration<0 || !Number.isSafeInteger(part.elapsedMs) || part.elapsedMs<duration)
      throw new ApiError(400,"Invalid pour duration.");
    elapsed+=part.elapsedMs;
  }
  if(elapsed>availableMs+250)throw new ApiError(400,"Pour exceeds elapsed time.");
  return parts as {inputs:number[],elapsedMs:number,action?:string}[];
}

type Drink={id:string,label:string,slot:string,board:Board|undefined};
function drink(slot:string,board?:Board):Drink{
  const item=recipeItem(slot,board);
  if(!item || item.kind!=="drink")throw new ApiError(409,"That drink is unavailable.");
  return {id:item.id,label:item.label,slot,board};
}

// Preserve a recipe ordered just before a menu change. Only names go on
// the station buttons. There is no list of destinations or right answers.
export function drinkMenu(menu:ReturnType<typeof restaurantMenu>,contexts:Context[]){
  const options=new Map<string,Drink>();
  const board={variations:menu.variations,prices:menu.prices};
  for(const slot of menu.drinks){
    const item=drink(slot,board);
    options.set(item.id,item);
  }
  for(const option of softDrinkOptions(menu.drinks,menu)){
    if(!options.has(option.id))options.set(option.id,{...option,board});
  }
  for(const c of contexts){
    if(!c.drinkId || !c.deliverGlass || c.practice || c.guestChallenge)continue;
    const item=drink(String(c.drinkId),c.board as Board|undefined);
    if(!options.has(item.id))options.set(item.id,item);
  }
  return options;
}

// A round is one drink per diner. An individual refill is a single glass.
// Reserve a matching round against NPC pickup while a player is handling
// it, but allow delivery to any table that requested the same round.
export function requests(db:Database,shift:string,except:readonly string[]=[],replacingWorker?:string){
  const busy=new Set<string>(),staged=new Set<string>();
  const reservations=db.prepare(`SELECT id,activity_id,claimed_by_character_id,json_extract(context_json,'$.roundId') AS round,
      (state='claimed' OR updated_at>?) AS busy FROM service_tasks
    WHERE service_shift_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.freePour')=1`)
    .all(Date.now()-60_000,shift);
  for(const row of reservations){
    if(!row.round || except.includes(String(row.id)))continue;
    // A successful switch to another pour cancels this worker's unfinished glass.
    if(replacingWorker && row.activity_id===BEVERAGE && row.claimed_by_character_id===replacingWorker)continue;
    if(row.busy)busy.add(String(row.round));
    else staged.add(String(row.round));
  }
  return db.prepare(`SELECT t.*,p.size FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND t.activity_id=? AND t.state='open' AND t.phase_index=0
    AND p.departed_at IS NULL AND p.state<>'walked-out' AND json_extract(t.context_json,'$.deliverGlass')=1
    ORDER BY t.created_at,t.rowid`).all(shift,BEVERAGE).flatMap(row=>{
    if(busy.has(String(row.id)))return [];
    const c=JSON.parse(String(row.context_json));
    if(c.practice || c.guestChallenge || c.reorderStage || c.barRound)return [];
    return [{row,c,staged:staged.has(String(row.id)),id:drink(c.drinkId,c.board).id,
      count:c.drinkSeats?.length??(c.part==="refill" || c.refillSeat!=null?1:Number(row.size))}];
  });
}

export function startDrink(db:Database,reg:ContentRegistry,shift:string,house:string,id:unknown,worker:string,
  tap?:{station:unknown;line:unknown;layout:Record<string,unknown>}){

  const recipe=typeof id==="string"?barRecipe(id):undefined;
  if(recipe && (recipe.alcoholic || houseBarWells(db,reg,house).length))
    throw new ApiError(409,"This drink needs a bar well.");
  const open=requests(db,shift,[],worker);
  const accessible=tap?availableDispensers(tap.layout,reg):houseDispensers(db,reg,house);
  const posted=restaurantMenu(db,house,!!tap && !!accessible?.gunCapacity,accessible);
  const menu=drinkMenu(posted,open.map(o=>o.c));
  const selected=typeof id==="string"?menu.get(id):undefined;
  if(!selected)throw new ApiError(400,"Choose a drink from this restaurant's menu.");
  let dispenser={};
  if(tap){
    const station=(tap.layout.objects as Record<string,any>[]).find(o=>o.id===tap.station);
    if(!station || !["service-station","bar-well"].includes(station.definitionId) ||
      station.state==="broken" || station.wear>=100)throw new ApiError(409,"Use a working dispenser.");
    const gun=station.definitionId==="bar-well";
    if(gun && !barWells(tap.layout,reg).some(w=>w.id===station.id))throw new ApiError(409,"The bar well is unavailable.");
    const line=tap.line;
    const option=typeof line==="number" && Number.isInteger(line) && line>=0 && line<softDrinkCapacity(station.rank)
      ?softDrinkOptions(posted.drinks,posted)[line]:undefined;
    if(!option || option.id!==id)throw new ApiError(409,"The dispenser changed. Check the tap again.");
    dispenser={dispenserId:station.id,sodaGun:gun,drinkColor:option.color};
  }
  // Give unfilled requests priority over remaking a round left at the station.
  const round=open.find(o=>o.id===id && !o.staged)??open.find(o=>o.id===id);
  // Copy just the requested preparation. A loose glass must never reveal
  // which table, diner or private conversation generated a request.
  const detail=round?.c.servingDetails;
  const servingDetails=detail?.course==="drink" && detail.id===id
    ?{course:"drink",slot:selected.slot,id:selected.id,temperature:detail.temperature,
      modifiers:detail.modifiers??[],sideSlot:"",side:"",sideModifiers:[]}:undefined;
  const request=round?.c.servingRequest;
  const servingRequest=servingDetails && request
    ?{temperature:request.temperature,modifiers:request.modifiers??[],sideModifiers:[]}:undefined;
  return {...dispenser,freePour:true,roundId:round?.row.id,roundSize:round?.count??1,menuId:"house",
    drinkId:selected.slot,drinkLabel:selected.label,board:selected.board,servingDetails,servingRequest};
}

export type DrinkLoad={taskId:string,count:number,label:string,drinkArt:{id:string,temperature:string,modifiers:string[]}}[];

// Reserve one physical pickup at a time. An existing tray may travel to a
// second counter, but its next load must all be within reach at that counter.
export function planDrinkLoad(db:Database,shift:string,worker:string,first:string,others:unknown):DrinkLoad{
  if(!Array.isArray(others) || !others.length || others.length>7 || others.some(id=>typeof id!=="string")
      || new Set([first,...others]).size!==others.length+1)throw new ApiError(400,"Choose distinct drinks.");
  const ready=db.prepare(`SELECT party_id,context_json FROM service_tasks WHERE service_shift_id=? AND id=?
    AND activity_id='server-delivery-seat-match' AND phase_index=0 AND state='open'
    AND claimed_by_character_id IS NULL`);
  let total=0,well:string|undefined,station:string|undefined;
  return [first,...others].map((taskId,index)=>{
    const row=ready.get(shift,taskId);
    const c=row && JSON.parse(String(row.context_json));
    if(!row || !c?.drinkOnly || c.practice || c.guestChallenge || c.drinkCarried ||
        (c.freePour ? (!c.dispenserId && c.pouredBy!==worker) || row.party_id!=null : !row.party_id) ||
        !Number.isSafeInteger(c.drinkTray) || c.drinkTray<1)throw new ApiError(409,"That drink is no longer available.");
    if(!index){well=c.barWell;station=c.dispenserId;}
    if(c.barWell!==well || (!well && c.dispenserId!==station))throw new ApiError(409,"Collect those drinks at their own counter.");
    if(c.barGlass && db.prepare(`SELECT COUNT(*) AS n FROM bar_glasses
        WHERE shift_id=? AND well=? AND party_id=? AND tray=? AND status='ready'`)
        .get(shift,well!,row.party_id!,taskId)?.n!==c.drinkTray)
      throw new ApiError(409,"That glass is no longer at the bar.");
    total+=c.drinkTray;
    if(total>8)throw new ApiError(409,"A large tray holds up to 8 drinks.");
    const glass=trayContents(c).drinks[0];
    if(!glass)throw new ApiError(409,"That drink is unavailable.");
    return {taskId,count:c.drinkTray,label:c.drinkLabel??drink(c.drinkId,c.board).label,drinkArt:glass};
  });
}

export function otherOnTray(db:Database,shift:string,worker:string,id:string,run:unknown){
  if(typeof run!=="string")return [];
  return db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
    AND id<>? AND state='claimed' AND activity_id='server-delivery-seat-match' AND phase_index=1
    AND json_extract(context_json,'$.drinkRun')=? ORDER BY created_at,rowid`).all(shift,worker,id,run);
}

export function servingParty(db:Database,reg:ContentRegistry,layout:Context,worker:any,objectId:string){
  const guest=db.prepare(`SELECT p.id FROM parties p JOIN party_tables pt ON pt.party_id=p.id
    LEFT JOIN party_group_tables g ON g.party_id=p.id
    WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state NOT IN ('waiting','walked-out','departed')
    AND coalesce(g.object_id,pt.object_id)=?
    AND (coalesce(g.second_stool,0)=? OR instr(g.table_label,'+')>0)`)
    .get(worker.service_shift_id,counterId(objectId),Number(objectId!==counterId(objectId)));
  markWorkPoints(layout,reg);
  const stop=workStop(layout,reg,"",{},0,objectId);
  if(!guest || !stop || !near(worker,stop,layout))throw new ApiError(409,"Approach a seated party.");
  return guest;
}

export function drinkDestination(db:Database,reg:ContentRegistry,layout:Context,worker:any,taskId:string,objectId:string){
  const shift=worker.service_shift_id;
  const tray=db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=? AND claimed_by_character_id=?
    AND state='claimed' AND activity_id='server-delivery-seat-match' AND phase_index=1
    AND (party_id IS NULL OR json_extract(context_json,'$.looseBar')=1)
    AND json_extract(context_json,'$.freePour')=1 AND json_extract(context_json,'$.drinkCarried')=1`)
    .get(taskId,shift,worker.character_id);
  if(!tray)throw new ApiError(409,"Pick up the drinks first.");
  const guest=servingParty(db,reg,layout,worker,objectId);
  const ctx=JSON.parse(String(tray.context_json));
  // Opening a table is only a preview for an unassigned cocktail. Keep tray
  // (or a rejected ID) must leave it available for another guest. Never
  // redirect an order once any glass has actually been handed out.
  if(ctx.firstHandoffAt || ctx.partialDelivery || ctx.handedOut?.some(Boolean))
    throw new ApiError(409,"Finish serving this table first.");
  if(tray.party_id)return {tray,ctx,party:String(guest.id),match:undefined};
  // Two pours can share a request after a station reservation expires.
  // Match loose glasses on this tray together. Started handoffs and
  // glasses on another worker's tray still reserve their own requests.
  const loose=[tray,...otherOnTray(db,shift,worker.character_id,taskId,ctx.drinkRun)].filter(row=>!row.party_id);
  const open=requests(db,shift,loose.map(row=>String(row.id))).filter(o=>o.row.party_id===guest.id);
  for(const candidate of loose){
    const c=JSON.parse(String(candidate.context_json));
    if(c.looseBar)continue;
    const item=drink(c.drinkId,c.board);
    const poured=glass(c);
    const match=open.find(o=>{
      if(o.id!==item.id || o.count!==c.drinkTray || !poured)return false;
      const requested=glass(o.c);
      return requested && requested.temperature===poured.temperature &&
        requested.modifiers.length===poured.modifiers.length && requested.modifiers.every(m=>poured.modifiers.includes(m));
    });
    if(match)return {tray:candidate,ctx:c,party:String(guest.id),match};
  }
  return {tray,ctx,party:String(guest.id),match:undefined};
}

// A released tray can outlive its one-minute reservation. Once another
// worker fills the request, only trays already assigned to it go away.
// An unassigned pour may still serve any matching party.
export function retireDrinkTrays(db:Database,at:number,party?:string){
  db.prepare(`UPDATE service_tasks AS tray SET state='expired',claimed_by_character_id=NULL,updated_at=?,
      context_json=json_remove(context_json,'$.drinkCarried')
    WHERE ${party?"tray.party_id=?":"tray.party_id IS NOT NULL"} AND tray.state IN ('open','claimed')
      AND tray.activity_id='server-delivery-seat-match' AND json_extract(tray.context_json,'$.freePour')=1
      AND json_extract(tray.context_json,'$.looseBar') IS NOT 1
      AND NOT EXISTS (SELECT 1 FROM service_tasks AS request
        WHERE request.id=json_extract(tray.context_json,'$.roundId') AND request.party_id=tray.party_id
          AND request.activity_id=? AND request.state IN ('open','claimed'))`)
    .run(at,...(party?[party]:[]),BEVERAGE);
}
