import {canHeat,checkOperator,freeBurner} from "./burners.js";
import {finishWork} from "./cleanup.js";
import {coldQuality,coldRecipe} from "./cold-prep.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {bainCapacity,ovenRacks} from "./equipment-ranks.js";
import {entreeStarter} from "./entree-starters.js";
import {sideOrder} from "./grill-cooking.js";
import {houseMenu} from "./house-menu.js";
import {holdingMsPerPoint} from "./plate-timing.js";
import {courseDish,sides} from "./menu.js";
import {catalog,recipeItem,type Board} from "./menu-board.js";
import {servedCovers} from "./service-pass.js";
import {addWaste} from "./trash-cans.js";
import {ApiError,type Database} from "./types.js";

type Ticket=Record<string,unknown>;
const cold=new Set(["salad","slaw","cucumber","caesar-side","fruit","yogurt","pasta-salad"]);
// Oven trays use the same recipes and portion counts as sides from the line.
// Keep pan-only foods (risotto, soups, mash) off the oven menu.
const bakeable=new Set(["potatoes","vegetables","baked-potato","sweet-potato","wedges","fries","sweet-fries",
  "gratin","corn","asparagus","green-beans","brussels","mac","biscuits","cornbread","garlic-toast",
  "hash-browns","soup-beans","plantains"]);
const wells=4;
const recipes=new Map(catalog.filter(item=>item.kind==="side" || entreeStarter(item.id)).map(item=>{
  const hot=item.kind==="starter"?item.family==="Soup":!cold.has(item.id);
  const seconds=hot?sideOrder(item.id,item.label,600,null)?.seconds??150:35;
  return [item.id,{sideId:item.id,label:item.label,hot,seconds}];
}));
type Side={sideId:string;label:string;hot:boolean;needed:number};
const needs=(c:Ticket)=>Array.isArray(c.sideOrders)?c.sideOrders as Side[]:[];

// Save the actual recipe (including the chef's variation), never a menu
// slot that might be reassigned after a guest ordered. Dress at plating.
export function ticketSides(c:Ticket,size:number,heat:boolean){
  if(c.withEntree && c.extra){
    const id=recipeItem(c.extra,c.board as Board|undefined)?.id;
    const recipe=id && recipes.get(id);
    return recipe?[{...recipe,needed:1}]:[];
  }
  if(c.practice || c.guestChallenge || c.extra || c.tomato || c.drinkOnly)return [];
  const board=c.board as Board|undefined;
  const detail=c.servingDetails as {side?:string;course?:string}|undefined;
  if(detail?.course && detail.course!=="main")return [];
  const resolve=(name:unknown)=>{
    const slot=sides.find(s=>s.id===name || s.label===name || recipeItem(s.id,board)?.label===name);
    return slot?recipeItem(slot.id,board)?.id:undefined;
  };
  const first=resolve(c.orderSide)??detail?.side??resolve(courseDish(c.menuId,c.course,c.tomato)?.side);
  const second=resolve(c.secondSide)??first;
  const demand=new Map<string,Side>();
  const portions=heat && Number(c.quantity)>1?1:servedCovers(c,size);
  for(let i=0;i<portions;i++){
    const key=heat && c.plate===2 || i===1?second:first;
    const recipe=key?recipes.get(key):undefined;
    if(!recipe)continue;
    const side=demand.get(recipe.sideId)??{...recipe,needed:0};
    side.needed++;
    demand.set(recipe.sideId,side);
  }
  return [...demand.values()];
}

type Batch={id:string;side_id:string;worker_id:string;amount:number;remaining:number;
  started_at:number;ready_at:number;held_at:number|null;quality:number;grill_id:string|null;
  position:number|null;storage_id:string|null;oven:number|null};
function pans(db:Database,shift:string,now:number){
  const rows=db.prepare(`SELECT b.*,o.definition_id='convection-oven' AS oven FROM side_batches b
    LEFT JOIN object_instances o ON o.id=b.grill_id WHERE b.shift_id=? ORDER BY b.ready_at,b.id`).all(shift) as unknown as Batch[];
  return rows.map(b=>{
    const holding=b.held_at!==null && b.held_at<=now;
    const state:"cooking"|"holding"=holding?"holding":"cooking";
    // Preserve fractional age when a pan moves from the pass into a well.
    const loss=holding?(now-b.held_at!)/holdingMsPerPoint:0;
    return {id:b.id,...recipes.get(b.side_id)!,workerId:b.worker_id,amount:b.amount,remaining:b.remaining,
      startedAt:b.started_at,readyAt:b.ready_at,position:b.position??0,applianceId:b.grill_id??"",
      storageId:b.storage_id??"",state,quality:Math.max(0,b.quality-loss),...(b.oven?{oven:true}:{})};
  });
}
type Pan=ReturnType<typeof pans>[number];

export function sideStatus(db:Database,shift:string,now=Date.now()){
  const sidePans=pans(db,shift,now);
  // This runs on each kitchen snapshot. Resolve the four side slots without
  // rebuilding pricing, demand, dressing options and the entire menu.
  const house=db.prepare(`SELECT r.id,r.is_npc,r.concept,m.mains_json,m.sides_json,m.board_json
    FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
    LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id WHERE s.id=?`).get(shift)!;
  const stations=db.prepare(`SELECT id,definition_id,equipment_rank,state,wear FROM object_instances WHERE restaurant_id=?
    AND definition_id IN ('bain-marie','convection-oven')`).all(house.id!)
    .filter(o=>canHeat(String(o.state),Number(o.wear)));
  const ovens=stations.filter(o=>o.definition_id==="convection-oven")
    .map(o=>({id:String(o.id),count:ovenRacks(Number(o.equipment_rank))}));
  const sideStores=stations.filter(o=>o.definition_id==="bain-marie")
    .map(s=>({id:String(s.id),capacity:bainCapacity(Number(s.equipment_rank)),wells,
      used:sidePans.reduce((n,p)=>n+(p.storageId===s.id?p.remaining:0),0)}));
  const totals=new Map<string,number>();
  const menu=houseMenu(house);
  const active=house.sides_json?JSON.parse(String(house.sides_json)) as string[]:sides.map(s=>s.id);
  for(const slot of active){
    const id=recipeItem(slot,menu)?.id;
    if(id)totals.set(id,0);
  }
  // A pair has two grill tasks, then one pass ticket. Keep the first
  // finished pan's side on the list until its partner also comes off heat.
  const tickets=db.prepare(`WITH active AS (
      SELECT party_id,activity_id,json_extract(context_json,'$.dinnerTray') tray,
        json_extract(context_json,'$.sideOrders') items
      FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed')
        AND activity_id IN ('cook-heat-control','chef-plate-inspection')
        AND json_type(context_json,'$.sideOrders')='array'
    )
    SELECT items FROM active
    UNION ALL
    SELECT json_extract(t.context_json,'$.sideOrders') FROM active a
      JOIN service_tasks t ON t.party_id=a.party_id AND t.state='completed' AND t.activity_id=a.activity_id
      WHERE a.activity_id='cook-heat-control' AND json_extract(t.context_json,'$.dinnerTray') IS a.tray
        AND json_extract(t.context_json,'$.restingPan') IS NOT NULL
        AND json_type(t.context_json,'$.sideOrders')='array'`).all(shift);
  for(const task of tickets){
    for(const line of JSON.parse(String(task.items)) as Side[])
      totals.set(line.sideId,(totals.get(line.sideId)??0)+line.needed);
  }
  const sideOrders=[...totals.entries()].map(([id,needed])=>{
    let ready=0,cooking=0,finishGrill=0,finishOven=0;
    for(const pan of sidePans)if(pan.sideId===id){
      if(pan.state==="holding")ready+=pan.remaining;
      else {
        cooking+=pan.remaining;
        // A hot side still occupies a burner until a cook takes it off.
        if(pan.hot && pan.readyAt<=now){
          if(pan.oven)finishOven+=pan.remaining;
          else finishGrill+=pan.remaining;
        }
      }
    }
    const recipe=recipes.get(id)!;
    return {...recipe,...(!recipe.hot?{prep:coldRecipe(id)}:{}),needed,ready,cooking,bakeable:bakeable.has(id),
      ...(finishGrill?{finishGrill}:{}),...(finishOven?{finishOven}:{})};
  });
  return {sidePans,sideOrders,sideStores,ovens};
}

function dirtyPan(db:Database,shift:string,pan:Pan,at:number){
  finishWork(db,shift,pan.hot?"cook-heat-control":"cook-knife-prep",null,0,undefined,1,pan.id,at);
}

export function makeSide(db:Database,reg:ContentRegistry,shift:string,worker:string,
    payload:Ticket,now:number,reachable?:Set<string>){
  return transaction(db,()=>{
    const {action,sideId,count,applianceId,position}=payload;
    const {sidePans,sideOrders,sideStores,ovens}=sideStatus(db,shift,now);
    let id=String(payload.id??"");
    if(action==="finish"){
      const pan=sidePans.find(p=>p.id===id && p.hot && p.state==="cooking");
      if(!pan)throw new ApiError(409,"That side is no longer cooking.");
      if(applianceId!==undefined && applianceId!==pan.applianceId)throw new ApiError(409,"That pan is on another appliance.");
      if(reachable && !reachable.has(pan.applianceId))throw new ApiError(409,pan.oven?"Walk to that oven.":"Walk to that grill.");
      if(!pan.oven)checkOperator(db,shift,pan.applianceId,worker);
      if(pan.readyAt>now)throw new ApiError(409,pan.label+" is still cooking.");
      db.prepare("UPDATE side_batches SET held_at=ready_at WHERE id=?").run(id);
    }else if(action==="store"){
      const pan=sidePans.find(p=>p.id===id && !p.storageId && p.state==="holding");
      if(!pan)throw new ApiError(409,"Choose a finished batch.");
      const unit=sideStores.find(s=>s.id===applianceId);
      if(!unit)throw new ApiError(409,"Choose a working bain-marie.");
      const stored=sidePans.filter(p=>p.storageId===unit.id);
      const current=stored.find(p=>p.sideId===pan.sideId);
      if(!current && stored.length>=wells || unit.used+pan.remaining>unit.capacity)
        throw new ApiError(409,"There is no room for this batch.");
      if(current){
        const total=current.remaining+pan.remaining;
        const average=(current.remaining*current.quality+pan.remaining*pan.quality)/total;
        db.prepare("UPDATE side_batches SET amount=?,remaining=?,quality=?,held_at=? WHERE id=?")
          .run(total,total,average,now,current.id);
        db.prepare("DELETE FROM side_batches WHERE id=?").run(id);
        id=current.id;
      }else db.prepare("UPDATE side_batches SET storage_id=?,quality=?,held_at=?,amount=remaining WHERE id=?")
        .run(unit.id,pan.quality,now,id);
      dirtyPan(db,shift,pan,now);
    }else{
      const side=sideOrders.find(o=>o.sideId===sideId);
      if(!side || (action==="bake"?!side.bakeable:action!==(side.hot?"start":"prep")))
        throw new ApiError(400,"Choose a side for this station.");
      if(typeof count!=="number" || !Number.isInteger(count) || count<1 || count>4)
        throw new ApiError(400,"Choose one to four portions.");
      if(!side.hot && sidePans.some(p=>!p.hot && p.state==="cooking" && p.workerId===worker))
        throw new ApiError(409,"Finish preparing the current batch first.");
      let slot:ReturnType<typeof freeBurner>|null=null;
      if(action==="bake"){
        const oven=ovens.find(o=>o.id===applianceId);
        if(!oven)throw new ApiError(409,"Choose a working convection oven.");
        if(reachable && !reachable.has(oven.id))throw new ApiError(409,"Walk to that oven.");
        if(typeof position!=="number" || !Number.isInteger(position) || position<1 || position>oven.count)
          throw new ApiError(400,"Choose a rack in this oven.");
        if(sidePans.some(p=>p.applianceId===oven.id && p.position===position && p.state==="cooking"))
          throw new ApiError(409,"That rack is already in use.");
        // The existing unique (shift, appliance, position) index protects
        // each rack. These local numbers never occupy a stovetop burner.
        slot={burner:position,burnerObjectId:oven.id,burnerPosition:position};
      }else if(side.hot)slot=freeBurner(db,reg,shift,{applianceId,position,reachable,operator:worker});
      // NPCs work on the bench for the simulated duration. A player has
      // already completed their batch by the time the bowl is submitted.
      const mixed=!side.hot && !worker.startsWith("npc:");
      const quality=mixed?coldQuality(side.sideId,count,payload.grams,payload.turns):100;
      const ready=mixed?now:now+side.seconds*1000;
      id=newId("side");
      db.prepare(`INSERT INTO side_batches
        (id,shift_id,side_id,worker_id,amount,remaining,started_at,ready_at,held_at,grill_id,position,burner,quality)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)`).run(id,shift,side.sideId,worker,count,count,now,ready,slot?null:ready,
          slot?.burnerObjectId??null,slot?.burnerPosition??null,slot?.burner??null,quality);
    }
    return pans(db,shift,now).find(p=>p.id===id)!;
  });
}

function canServe(lines:Side[],batches:Pan[]){
  return lines.every(line=>line.needed<=batches.reduce((n,p)=>
    n+(p.sideId===line.sideId && p.state==="holding"?p.remaining:0),0));
}
export function sidesReady(db:Database,shift:string,context:Ticket,now=Date.now()){
  const lines=needs(context);
  return !lines.length || canServe(lines,pans(db,shift,now));
}

// Claim is advisory. Resolve all plates once more inside the completion
// transaction in case another worker just used the last matching portion.
export function pullSides(db:Database,shift:string,context:Ticket,now:number){
  const lines=needs(context);
  if(!lines.length)return;
  const batches=pans(db,shift,now);
  if(!canServe(lines,batches))throw new ApiError(409,"The sides are not ready to plate.");
  let used=0,total=0;
  for(const line of lines){
    let needed=line.needed;
    for(const p of batches){
      if(p.sideId!==line.sideId || p.state!=="holding")continue;
      const take=Math.min(needed,p.remaining);
      if(take===p.remaining){
        db.prepare("DELETE FROM side_batches WHERE id=?").run(p.id);
        if(!p.storageId)dirtyPan(db,shift,p,now);
      }else db.prepare("UPDATE side_batches SET remaining=remaining-? WHERE id=?").run(take,p.id);
      total+=take*p.quality;
      used+=take;
      needed-=take;
      if(!needed)break;
    }
  }
  return {portions:used,quality:total/used};
}

export function clearSides(db:Database,shift:string,now:number){
  const batches=pans(db,shift,now);
  if(!batches.length)return;
  let waste=0;
  for(const pan of batches){
    if(!pan.storageId)dirtyPan(db,shift,pan,now);
    waste+=pan.remaining;
  }
  if(db.prepare("UPDATE shift_cleanup SET trash=trash+? WHERE shift_id=?").run(waste,shift).changes)
    addWaste(db,shift,waste);
  db.prepare("DELETE FROM side_batches WHERE shift_id=?").run(shift);
}
