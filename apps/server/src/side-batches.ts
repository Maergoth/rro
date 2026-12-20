import {canHeat,checkOperator,freeBurner} from "./burners.js";
import {finishWork} from "./cleanup.js";
import {coldQuality,coldRecipe} from "./cold-prep.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {bainCapacity,ovenRacks} from "./equipment-ranks.js";
import {entreeStarter} from "./entree-starters.js";
import {sideOrder} from "./grill-cooking.js";
import {houseMenu} from "./house-menu.js";
import {reserveSideIngredients} from "./pantry.js";
import {holdingMsPerPoint} from "./plate-timing.js";
import {courseDish,sides} from "./menu.js";
import {catalog,recipeItem,type Board} from "./menu-board.js";
import {servedCovers} from "./service-pass.js";
import {addWaste} from "./trash-cans.js";
import {prepareOnce} from "./statements.js";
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

// The four stocked produce SKUs share units with the main line. House
// staples (e.g. frying potatoes) stay on the ordinary food-cost schedule.
const hotPrep:Record<string,string[]>={
  mac:["cheese"],gratin:["cheese","onion"],"baked-potato":["cheese"],
  "soup-beans":["onion"],risotto:["onion","cheese"],"garlic-toast":["basil"],
  "tomato-soup":["tomato","tomato","basil"],"onion-soup":["onion","cheese"]
};
function sideIngredients(id:string,hot:boolean,count:number){
  const quantities=new Map<string,number>();
  const names=hot?hotPrep[id]??[]:coldRecipe(id).ingredients.map(p=>p.label.toLowerCase());
  for(const name of names){
    const item=name.includes("tomato")?"tomato":/cheese|parmesan|mozzarella|feta/.test(name)?"cheese":name;
    quantities.set(item,(quantities.get(item)??0)+count);
  }
  return quantities;
}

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

const activeSidePans=prepareOnce(`SELECT b.*,m.source_id,m.carrier,m.mixing_until,m.well,m.prepaid,m.supplies,
    o.definition_id='convection-oven' AS oven,o.grid_x,o.grid_y FROM side_batches b
    LEFT JOIN side_handling m ON m.pan_id=b.id LEFT JOIN object_instances o
    ON o.id=COALESCE(b.storage_id,m.source_id,b.grill_id) WHERE b.shift_id=? ORDER BY b.ready_at,b.id`);
const sideMenu=prepareOnce(`SELECT r.id,r.is_npc,r.concept,m.mains_json,m.sides_json,m.board_json
    FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
    LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id WHERE s.id=?`);
const sideStations=prepareOnce(`SELECT id,definition_id,equipment_rank,state,wear FROM object_instances WHERE restaurant_id=?
    AND definition_id IN ('bain-marie','convection-oven','prep','prep-table-refrigerated') ORDER BY id`);
const activeSideTickets=prepareOnce(`WITH active AS (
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
        AND json_type(t.context_json,'$.sideOrders')='array'`);

type Batch={id:string;side_id:string;worker_id:string;amount:number;remaining:number;
  started_at:number;ready_at:number;held_at:number|null;quality:number;grill_id:string|null;
  position:number|null;storage_id:string|null;oven:number|null;source_id:string|null;carrier:string|null;
  mixing_until:number|null;well:number|null;prepaid:number|null;supplies:string|null;grid_x:number|null;grid_y:number|null};
function pans(db:Database,shift:string,now:number){
  const rows=activeSidePans(db).all(shift) as unknown as Batch[];
  return rows.map(b=>{
    const holding=b.held_at!==null && b.held_at<=now;
    const state:"cooking"|"holding"=holding?"holding":"cooking";
    // Preserve fractional age when a pan moves from the pass into a well.
    const loss=holding?(now-b.held_at!)/holdingMsPerPoint:0;
    const source=b.storage_id?"Well "+(b.well??1):b.grill_id?(b.oven?"Rack ":"Pan ")+b.position:"Prep";
    const sourceLabel=source+(b.grid_x==null?"":" · "+b.grid_x+", "+b.grid_y);
    return {id:b.id,...recipes.get(b.side_id)!,workerId:b.worker_id,amount:b.amount,remaining:b.remaining,
      startedAt:b.started_at,readyAt:b.ready_at,position:b.position??0,applianceId:b.grill_id??b.source_id??"",
      sourceLabel,...(b.carrier?{carrier:b.carrier}:{}),...(b.mixing_until && b.mixing_until>now?{mixing:true}:{}),
      ...(b.well?{well:b.well}:{}),...(b.supplies?{supplies:b.supplies}:{}),...(b.prepaid?{prepaid:b.prepaid}:{}),
      storageId:b.storage_id??"",state,quality:Math.max(0,b.quality-loss),...(b.oven?{oven:true}:{})};
  });
}
type Pan=ReturnType<typeof pans>[number];

export function sideStatus(db:Database,shift:string,now=Date.now()){
  const sidePans=pans(db,shift,now);
  // This runs on each kitchen snapshot. Resolve the four side slots without
  // rebuilding pricing, demand, dressing options and the entire menu.
  const house=sideMenu(db).get(shift)!;
  const stations=sideStations(db).all(house.id!)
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
  const tickets=activeSideTickets(db).all(shift);
  for(const task of tickets){
    for(const line of JSON.parse(String(task.items)) as Side[])
      totals.set(line.sideId,(totals.get(line.sideId)??0)+line.needed);
  }
  const sideOrders=[...totals.entries()].map(([id,needed])=>{
    let ready=0,cooking=0,finishGrill=0,finishOven=0;
    for(const pan of sidePans)if(pan.sideId===id){
      if(pan.carrier)cooking+=pan.remaining;
      else if(pan.state==="holding")ready+=pan.remaining;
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
  const benches=stations.filter(s=>s.definition_id==="prep" || s.definition_id==="prep-table-refrigerated")
    .map(s=>String(s.id)).filter(id=>!sidePans.some(p=>!p.hot && p.applianceId===id && p.state==="cooking"));
  return {sidePans,sideOrders,sideStores,ovens,benches};
}

function dirtyPan(db:Database,shift:string,pan:Pan,at:number){
  finishWork(db,shift,pan.hot?"cook-heat-control":"cook-knife-prep",null,0,undefined,1,pan.id,at);
}

export function carriedSide(db:Database,shift:string,worker:string){
  return db.prepare("SELECT pan_id FROM side_handling WHERE shift_id=? AND carrier=?").get(shift,worker)?.pan_id;
}

// If a worker leaves, unserved portions are back at the source with their
// original clock. A started bowl stays on the bench for the relief cook.
export function releaseSides(db:Database,shift:string,now:number,worker?:string){
  db.prepare("UPDATE side_handling SET carrier=NULL WHERE shift_id=? AND carrier IS NOT NULL AND (? IS NULL OR carrier=?)")
    .run(shift,worker??null,worker??null);
  const unfinished=db.prepare(`SELECT m.pan_id FROM side_handling m JOIN side_batches b ON b.id=m.pan_id
    WHERE m.shift_id=? AND m.mixing_until>? AND (? IS NULL OR b.worker_id=?)`).all(shift,now,worker??null,worker??null);
  for(const pan of unfinished)takeOver(db,String(pan.pan_id),now);
}
function takeOver(db:Database,id:string,now:number){
  db.prepare("UPDATE side_handling SET mixing_until=NULL WHERE pan_id=?").run(id);
  db.prepare("UPDATE side_batches SET worker_id=?,ready_at=?,held_at=? WHERE id=?")
    .run("npc:relief/"+id,now+35000,now+35000,id);
}

export function makeSide(db:Database,reg:ContentRegistry,shift:string,worker:string,
    payload:Ticket,now:number,reachable?:Set<string>){
  return transaction(db,()=>{
    const {action,sideId,count,applianceId,position}=payload;
    const {sidePans,sideOrders,sideStores,ovens}=sideStatus(db,shift,now);
    let id=String(payload.id??"");
    const carried=sidePans.find(p=>p.carrier===worker);
    if(carried && (carried.id!==id || action!=="store" && action!=="return"))
      throw new ApiError(409,"Store the batch or return it to "+carried.sourceLabel+" first.");
    if(action==="pickup" || action==="return"){
      const pan=sidePans.find(p=>p.id===id && !p.storageId && p.state==="holding");
      if(!pan || action==="pickup" && pan.carrier || action==="return" && pan.carrier!==worker)
        throw new ApiError(409,"That batch is not available here.");
      if(reachable && !reachable.has(pan.applianceId))throw new ApiError(409,"Go to "+pan.sourceLabel+" first.");
      db.prepare(`INSERT INTO side_handling(pan_id,shift_id,source_id,carrier) VALUES(?,?,?,?)
        ON CONFLICT(pan_id) DO UPDATE SET carrier=excluded.carrier`)
        .run(id,shift,pan.applianceId,action==="pickup"?worker:null);
    }else if(action==="prep" && payload.id!==undefined || action==="relief"){
      const pan=sidePans.find(p=>p.id===id && p.mixing && p.workerId===worker);
      if(!pan)throw new ApiError(409,"That bowl is no longer waiting for you.");
      if(action==="relief")takeOver(db,id,now);
      else{
        if(applianceId!==pan.applianceId)throw new ApiError(409,"Finish the bowl at "+pan.sourceLabel+".");
        const score=coldQuality(pan.sideId,pan.amount,payload.grams,payload.turns);
        db.prepare("UPDATE side_batches SET ready_at=?,held_at=?,quality=MIN(100,quality*?/75) WHERE id=?")
          .run(now,now,score,id);
        db.prepare("UPDATE side_handling SET mixing_until=NULL WHERE pan_id=?").run(id);
      }
    }else if(action==="finish"){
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
      if(pan.carrier!==worker)throw new ApiError(409,"Pick up this batch at "+pan.sourceLabel+" first.");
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
        db.prepare("UPDATE side_handling SET prepaid=prepaid+? WHERE pan_id=?").run(pan.prepaid??0,current.id);
        db.prepare("DELETE FROM side_batches WHERE id=?").run(id);
        id=current.id;
      }else{
        const well=Array.from({length:wells},(_,i)=>i+1).find(n=>stored.every(p=>p.well!==n))!;
        db.prepare("UPDATE side_handling SET carrier=NULL,well=? WHERE pan_id=?").run(well,id);
        db.prepare("UPDATE side_batches SET storage_id=?,quality=?,held_at=?,amount=remaining WHERE id=?")
          .run(unit.id,pan.quality,now,id);
      }
      dirtyPan(db,shift,pan,now);
    }else{
      const side=sideOrders.find(o=>o.sideId===sideId);
      if(!side || (action==="bake"?!side.bakeable:action!==(side.hot?"start":"prep") && !(action==="begin" && !side.hot)))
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
      const house=String(db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)!.restaurant_id);
      const source=slot?.burnerObjectId??String(applianceId??db.prepare(`SELECT id FROM object_instances WHERE restaurant_id=?
        AND definition_id IN ('prep','prep-table-refrigerated') AND state!='broken' AND wear<100 ORDER BY id LIMIT 1`).get(house)?.id??"");
      if(!side.hot && sidePans.some(p=>p.applianceId===source && !p.hot && p.state==="cooking"))
        throw new ApiError(409,"That prep bench is in use.");
      // New clients reserve immediately. Atomic prep remains valid for
      // earlier single-message clients. Both paths debit a single recipe.
      const mixing=action==="begin";
      const mixed=action==="prep" && !worker.startsWith("npc:");
      const recipeScore=mixed?coldQuality(side.sideId,count,payload.grams,payload.turns):mixing?75:100;
      const stock=reserveSideIngredients(db,house,shift,sideIngredients(side.sideId,side.hot,count),now);
      const quality=recipeScore*stock.quality/100;
      const ready=mixed?now:now+(mixing?120:side.seconds)*1000;
      id=newId("side");
      db.prepare(`INSERT INTO side_batches
        (id,shift_id,side_id,worker_id,amount,remaining,started_at,ready_at,held_at,grill_id,position,burner,quality)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)`).run(id,shift,side.sideId,worker,count,count,now,ready,slot?null:ready,
          slot?.burnerObjectId??null,slot?.burnerPosition??null,slot?.burner??null,quality);
      db.prepare("INSERT INTO side_handling(pan_id,shift_id,source_id,mixing_until,prepaid,supplies) VALUES(?,?,?,?,?,?)")
        .run(id,shift,source,mixing?ready:null,stock.prepaid,stock.supplies);
    }
    return pans(db,shift,now).find(p=>p.id===id)!;
  });
}

function canServe(lines:Side[],batches:Pan[]){
  const available=new Map<string,number>();
  for(const p of batches)if(p.state==="holding" && !p.carrier)
    available.set(p.sideId,(available.get(p.sideId)??0)+p.remaining);
  for(const {sideId,needed} of lines){
    const left=(available.get(sideId)??0)-needed;
    if(left<0)return false;
    available.set(sideId,left);
  }
  return true;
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
  let used=0,total=0,prepaid=0;
  const portions:{sideId:string;quality:number;batch:string}[]=[];
  for(const line of lines){
    let needed=line.needed;
    for(const p of batches){
      if(p.sideId!==line.sideId || p.state!=="holding" || p.carrier || !p.remaining)continue;
      const take=Math.min(needed,p.remaining);
      const credit=Math.round((p.prepaid??0)*take/p.remaining);
      prepaid+=credit;
      p.remaining-=take;
      if(!p.remaining){
        db.prepare("DELETE FROM side_batches WHERE id=?").run(p.id);
        if(!p.storageId)dirtyPan(db,shift,p,now);
      }else{
        db.prepare("UPDATE side_batches SET remaining=? WHERE id=?").run(p.remaining,p.id);
        if(credit){
          p.prepaid=p.prepaid!-credit;
          db.prepare("UPDATE side_handling SET prepaid=? WHERE pan_id=?").run(p.prepaid,p.id);
        }
      }
      for(let i=0;i<take;i++)portions.push({sideId:p.sideId,quality:p.quality,batch:p.id});
      total+=take*p.quality;
      used+=take;
      needed-=take;
      if(!needed)break;
    }
  }
  return {portions:used,quality:total/used,prepaid,plates:portions};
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
