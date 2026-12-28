import type {ContentRegistry} from "./content.js";
import {prepareOnce} from "./statements.js";
import {newId} from "./database.js";
import {ApiError,type Database} from "./types.js";
import {barWells} from "./bar-access.js";
import {houseIds,inspectIds} from "./bar-id.js";
export {adultSeat,allAdults} from "./bar-id.js";
import {barIce,checkIce,iceCommand,iceNeeded,npcIce,shatter,wellLevels} from "./bar-ice.js";
import {barRecipe,barIds,inventory,loadBottle,readyBottle,judgePour,buyBarStock,PACK_ML,stockKey,prepSteps,type Recipe} from "./bar-stock.js";
import {menuPrice,recipeItem} from "./menu-board.js";
import {restaurantMenu} from "./menu.js";
import {canUsePos} from "./pos.js";
import {markWorkPoints,near,workStop} from "./floor-work.js";
import {earn,actionNode,BEVERAGE} from "./mastery.js";
import {attributeBonus,characterAttributes} from "./attributes.js";
import {editionBonus,gearForAction,spendBoost} from "./gear-stats.js";
import {drinkBonus,stockEffort} from "./bar-skills.js";
import {commuteBonus} from "./commute-xp.js";
import {dutyBonus} from "./duty-xp.js";
import {diningXp} from "./dining-xp.js";
import {reviseGuestDrink} from "./dining-visit.js";
import {useRestedXp} from "./rested-xp.js";
import {regionalTime} from "./regional-time.js";
import {earnShiftLoot} from "./shift-loot.js";
import {condition,fatiguePenalty,spend,toll} from "./vitals.js";
import {hygieneStep,dirtyHands} from "./hygiene.js";
import {jobReview} from "./npc-jobs.js";
import {training} from "./training.js";
import {creditRefusedOrder,refreshPayment} from "./pos-checks.js";

type C=Record<string,any>;
type Glass={id:string,shift_id:string,party_id:string,seat:number,source:string|null,price:number,recipe:string,
  server:string,ordered_at:number,due_at:number,well:string,started:number,slot:number,mixer:string,status:string,
  label:string,table_label:string,attempts:number,table_object:string};
type MakeTray=(party:string,ctx:C)=>string;
const limit=2; // House policy, per person per visit. Wine, beer and cocktails all count.

function menuFor(db:Database,house:string){
  const menu=restaurantMenu(db,house);
  const edits=new Map(db.prepare("SELECT item,price,enabled FROM bar_menu WHERE restaurant_id=?").all(house).map(r=>[String(r.item),r]));
  return barIds.map(id=>{
    const recipe=barRecipe(id)!;
    const slot=menu.drinks.find(d=>recipeItem(d,menu)?.id===id);
    const edit=edits.get(id);
    return {id,label:recipe.label,alcoholic:recipe.alcoholic,frozen:!!recipe.blendMs,primary:!!slot,
      enabled:!!slot || edit?.enabled!==0,priceCents:slot?menuPrice(slot,menu):Number(edit?.price??menuPrice(id))};
  });
}
// Keep purchasing decisions tied to real, unpoured orders. A glass on
// the rail already debited its bottle. A replacement needs a new measure.
function stockDemand(db:Database,shift:string){
  const needs=new Map<string,{ml:number;labels:Set<string>;measures:number[]}>();
  const rows=production(db).all(shift) as unknown as WorkGlass[];
  const open=openPours(db,shift,rows);
  for(const row of rows){
    if(row.status==="ready" || open.matches.has(row.id))continue;
    const recipe=JSON.parse(String(row.recipe)) as Recipe;
    for(const part of recipe.ingredients){
      let demand=needs.get(part.id);
      if(!demand)needs.set(part.id,demand={ml:0,labels:new Set(),measures:[]});
      demand.ml+=part.ml;
      demand.labels.add(recipe.label);
      demand.measures.push(part.ml);
    }
  }
  return needs;
}
export function barOffice(db:Database,house:string,shift?:string){
  if(!db.prepare("SELECT 1 FROM object_instances WHERE restaurant_id=? AND definition_id='bar-well'").get(house))return;
  const demand=shift?stockDemand(db,shift):undefined;
  const stock=inventory(db,house,Date.now()).map(item=>{
    const queued=demand?.get(item.id);
    if(!queued || queued.ml<=item.available)return item;
    // A measure cannot span packs. Count every change of pack in ticket
    // order rather than treating a row of nearly empty packs as one supply.
    let open=item.available,needed=0;
    for(const ml of queued.measures){
      if(open<ml){needed++;open=item.unitMl;}
      open-=ml;
    }
    const shortMl=Math.max(0,needed*item.unitMl-open-item.reserve);
    const ordered=Math.floor((item.incoming+(item.creditMl??0))/item.unitMl);
    return {...item,demand:{ml:queued.ml,count:queued.measures.length,labels:[...queued.labels],shortMl,
      units:Math.max(0,needed-item.reserve/item.unitMl-ordered)}};
  });
  return {menu:menuFor(db,house),stock};
}
export function barPurchase(db:Database,house:string,p:C,now:number){
  const office=barOffice(db,house);
  if(!office)throw new ApiError(409,"Place a bar well first.");
  if(p.action==="barStock")return buyBarStock(db,house,p.item,p.count,now);
  const row=office.menu.find(m=>m.id===p.item);
  if(!row || row.primary)throw new ApiError(409,"Edit this drink on the main menu.");
  if(!Number.isSafeInteger(p.priceCents) || p.priceCents<0 || p.priceCents>6000 || typeof p.enabled!=="boolean")
    throw new ApiError(400,"Choose a price from $0 to $60.");
  db.prepare(`INSERT INTO bar_menu(restaurant_id,item,price,enabled) VALUES(?,?,?,?)
    ON CONFLICT(restaurant_id,item) DO UPDATE SET price=excluded.price,enabled=excluded.enabled`)
    .run(house,p.item,p.priceCents,Number(p.enabled));
}

function add(db:Database,shift:string,party:string,seat:number,recipe:Recipe,source:string|null,server:string,price:number,at:number){
  const id=newId("glass");
  db.prepare(`INSERT INTO bar_glasses(id,shift_id,party_id,seat,source,server,price,recipe,ordered_at,due_at)
    VALUES(?,?,?,?,?,?,?,?,?,?)`).run(id,shift,party,seat,source,server,price,JSON.stringify(recipe),at,at+180_000);
  return id;
}
export function routeBarRound(db:Database,shift:string,party:string,task:string,ctx:C,recipe:Recipe,at:number){
  const p=db.prepare("SELECT size FROM parties WHERE id=?").get(party)!;
  const seats:number[]=ctx.drinkSeats??(ctx.part==="refill" || ctx.refillSeat!=null || ctx.reorderStage?
    [Number(ctx.refillSeat??0)+1]:Array.from({length:Number(p.size)},(_,i)=>i+1));
  const order=db.prepare(`SELECT COALESCE(c.name,json_extract(t.history_json,'$[0].npcName'),'Server') name
    FROM service_tasks t LEFT JOIN characters c ON c.id=coalesce(json_extract(t.context_json,'$.noteTaker'),t.claimed_by_character_id)
    WHERE t.party_id=? AND t.activity_id='server-contextual-greeting' ORDER BY t.rowid LIMIT 1`).get(party);
  if(recipe.alcoholic)houseIds(db,party,seats);
  // Never mutate a cached recipe. Preserve the order on the glass through
  // reclaims and remakes, even if another course replaces the guest's choice.
  const details=ctx.servingDetails;
  if(details?.id===recipe.id){
    const glass=recipe.glass==="mug" && details.temperature==="cold"?"tall":recipe.glass;
    recipe={...recipe,glass,temperature:details.temperature,modifiers:details.modifiers};
    Object.assign(recipe,prepSteps(recipe));
  }
  for(const seat of seats){
    add(db,shift,party,seat,recipe,task,String(order?.name??"Server"),Number(ctx.drinkUnitCents??ctx.orderCents??0),Number(ctx.drinkOrderedAt??at));
  }
}

// The well never needs served history, table names or complete ticket
// records. Fetch just the fields used to plan and resume active pours.
const production=prepareOnce(`SELECT g.id,g.recipe,g.status,g.source,g.well,g.due_at,g.ordered_at
  FROM bar_glasses g JOIN parties p ON p.id=g.party_id LEFT JOIN service_tasks src ON src.id=g.source
  WHERE g.shift_id=? AND g.status IN ('waiting','mixing','ready')
    AND p.departed_at IS NULL AND p.state<>'walked-out' AND (g.source IS NULL OR src.state='open')
  ORDER BY g.due_at,g.rowid`);
type WorkGlass=Pick<Glass,"id"|"recipe"|"status"|"source"|"well"|"due_at"|"ordered_at">;
type Preparation={id:string,well:string,mixer:string,recipe:string,started:number,slot:number|null,score:number,bartender:number};
const openList=prepareOnce("SELECT * FROM bar_prepared WHERE shift_id=? ORDER BY started,id");
// Reserve each measured glass for at most one compatible waiting seat.
// No assignment persists until the worker pairs it with the actual ticket.
function openPours(db:Database,shift:string,rows:WorkGlass[]){
  const all=openList(db).all(shift) as unknown as Preparation[];
  const mixing=all.filter(p=>p.slot===null);
  const spare=all.filter(p=>p.slot!==null);
  const matches=new Map<string,Preparation>();
  for(const g of rows){
    if(!spare.length)break;
    if(g.status!=="waiting")continue;
    const r=JSON.parse(g.recipe) as Recipe;
    const index=spare.findIndex(p=>p.recipe===r.id);
    if(index<0 || r.modifiers?.length)continue;
    const original=barRecipe(r.id)!;
    const temperature=original.blendMs?"frozen":original.glass==="mug"?"hot":"cold";
    if(r.glass!==original.glass || r.garnish!==original.garnish || (r.temperature && r.temperature!==temperature))continue;
    if(original.alcoholic && !db.prepare(`SELECT 1 FROM bar_glasses g JOIN bar_ids b ON b.party_id=g.party_id
      AND b.seat=g.seat WHERE g.id=? AND b.age>=21`).get(g.id))continue;
    matches.set(g.id,spare.splice(index,1)[0]!);
  }
  return {all,mixing,spare,matches};
}
type OpenPours=ReturnType<typeof openPours>;
function reserved(rows:WorkGlass[],open:OpenPours,except?:string){
  return [...rows.filter(r=>r.id!==except && !open.matches.has(r.id) && (r.status==="mixing" || r.status==="waiting"))
    .map(r=>JSON.parse(r.recipe) as Recipe),...open.mixing.filter(p=>p.id!==except).map(p=>barRecipe(p.recipe)!)];
}
function wellStock(db:Database,house:string,now:number,rows:WorkGlass[],open:OpenPours){
  // An in-progress human pour at another well has first call on the
  // open bottle, even if an NPC started walking there a moment earlier.
  const stock=new Map(inventory(db,house,now).map(p=>[p.id,{...p,loaded:p.available}]));
  for(const recipe of reserved(rows.filter(r=>r.status==="mixing"),open)){
    for(const part of recipe.ingredients){
      const bottle=stock.get(part.id)!;
      bottle.available-=part.ml;
    }
  }
  return stock;
}
// Called inside the glass commit, after the pad and timing checks. Only
// trigger time draws product. Aiming, pauses and pad selection are free.
// Use the frozen ingredient, since a house menu slot can change recipes.
export function dispenseGun(db:Database,shift:string,house:string,now:number,
    part:{label:string,msPerMl:number}|undefined,aimedMs:number,heldMs:number|undefined){
  if(!part || !Number.isSafeInteger(aimedMs) || aimedMs<80 || heldMs===undefined ||
      !Number.isSafeInteger(heldMs) || heldMs<aimedMs || heldMs>5000)
    throw new ApiError(400,"Finish a measured pour with the bar gun.");
  const item=stockKey(part.label);
  const dispensedMl=Math.round(heldMs/part.msPerMl);
  const missedMl=dispensedMl-Math.round(aimedMs/part.msPerMl);
  if(item!=="water"){
    const rows=production(db).all(shift) as unknown as WorkGlass[];
    const pack=wellStock(db,house,now,rows,openPours(db,shift,rows)).get(item);
    if(!pack || pack.loaded<dispensedMl)throw new ApiError(409,"Restock "+part.label+" at the bar well.");
    if(pack.available<dispensedMl)throw new ApiError(409,part.label+" is reserved for another pour.");
    db.prepare("UPDATE bar_stock SET loaded=loaded-? WHERE restaurant_id=? AND item=?").run(dispensedMl,house,item);
  }
  return {dispensedMl,missedMl};
}
function list(db:Database,shift:string){
  return db.prepare(`SELECT g.*,p.table_label,pt.object_id AS table_object FROM bar_glasses g JOIN parties p ON p.id=g.party_id
    LEFT JOIN party_tables pt ON pt.party_id=p.id
    LEFT JOIN service_tasks src ON src.id=g.source
    WHERE g.shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out' AND g.status<>'void'
    AND (g.status='served' OR g.source IS NULL OR src.state='open') ORDER BY g.due_at,g.rowid`).all(shift) as unknown as Glass[];
}
function ageRows(db:Database,shift:string,rows:Glass[]){
  const counts=new Map<string,number>();
  for(const row of rows)if(JSON.parse(row.recipe).alcoholic){
    const key=row.party_id+"/"+row.seat;
    counts.set(key,(counts.get(key)??0)+1);
  }
  return db.prepare(`SELECT b.* FROM bar_ids b JOIN parties p ON p.id=b.party_id WHERE p.service_shift_id=? AND p.departed_at IS NULL`)
    .all(shift).map(r=>{
      const cutOff=(counts.get(r.party_id+"/"+r.seat)??0)>=limit;
      return {partyId:String(r.party_id),seat:Number(r.seat),age:Number(r.age),allowed:Number(r.age)>=21 && !cutOff,cutOff};
    });
}
// The only partial pack is the open one. A subsequent pour that cannot
// fit discards that remainder and starts at the next whole pack.
function reserveMeasure(remaining:Map<string,number>,part:{id:string,ml:number}){
  const total=remaining.get(part.id)??0,open=total%PACK_ML;
  remaining.set(part.id,Math.max(0,total-part.ml-(open<part.ml?open:0)));
}

// Extra rounds share stock with the initial order. Reserve one recipe
// measure for every unkept glass. Ready and carried drinks already paid
// their actual pour, so subtracting those again would hide valid choices.
function barSupply(stock:ReturnType<typeof inventory>,held:Recipe[]){
  const remaining=new Map(stock.map(row=>[row.id,row.available+row.reserve]));
  for(const recipe of held)for(const part of recipe.ingredients)reserveMeasure(remaining,part);
  const inStock=(recipe:Recipe)=>recipe.ingredients.every(part=>(remaining.get(part.id)??0)>=part.ml);
  const spare=Object.fromEntries([...remaining].map(([id,ml])=>[id,Math.max(0,ml)]));
  return {inStock,spare};
}

// Allocate reserve and open bottles to active pours first, then to
// complete recipes in order. An inbound case is never pourable stock.
function shortages(rows:{r:Glass;recipe:Recipe}[],stock:ReturnType<typeof inventory>,open:OpenPours){
  const left=new Map(stock.map(item=>[item.id,item.available+item.reserve]));
  for(const p of open.mixing)for(const i of barRecipe(p.recipe)!.ingredients)reserveMeasure(left,i);
  const shortage=new Map<string,string>();
  for(const state of ["mixing","waiting"])for(const {r,recipe} of rows){
    if(r.status!==state || open.matches.has(r.id))continue;
    const missing=recipe.ingredients.find(i=>(left.get(i.id)??0)<i.ml);
    if(state==="waiting" && missing){
      shortage.set(r.id,missing.label);
      continue;
    }
    for(const i of recipe.ingredients)reserveMeasure(left,i);
  }
  return shortage;
}

// Called inside the same transaction as the normal bar commands. The
// reservation and its seat survive a swap. A void removes only that glass.
export function resolveShortage(db:Database,reg:ContentRegistry,layout:C,current:C,house:string,p:C,now:number){
  const shift=String(current.service_shift_id),party=String(p.partyId);
  markWorkPoints(layout,reg);
  const rows=list(db,shift).map(r=>({r,recipe:JSON.parse(r.recipe) as Recipe}));
  const sale=rows.find(({r})=>r.party_id===party && r.id===p.ticketId && r.status==="waiting");
  if(!sale || !sale.r.source || sale.recipe.id!==p.original)throw new ApiError(409,"The drink order has changed.");
  const seats=db.prepare("SELECT object_id FROM party_group_tables WHERE party_id=?").all(party);
  if(!seats.length)seats.push(...db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").all(party));
  if(!seats.some(row=>{
    const stop=workStop(layout,reg,"order",{},0,String(row.object_id));
    return stop && near(current,stop,layout);
  }))throw new ApiError(409,"Walk up to this table to discuss the order.");
  const stock=inventory(db,house,now),{r,recipe}=sale;
  const glasses=rows.map(e=>e.r),open=openPours(db,shift,glasses);
  if(!shortages(rows,stock,open).has(r.id))throw new ApiError(409,"Supplies are available now. The original order is still open.");
  const guest="Seat "+r.seat+" · ";
  if(p.action==="wait"){
    db.prepare("UPDATE bar_glasses SET recipe=json_set(recipe,'$.awaitingDelivery',1) WHERE id=?").run(r.id);
    return {message:guest+"Waiting for "+recipe.label+". The original order time still applies."};
  }
  const source=String(r.source);
  const task=db.prepare("SELECT context_json FROM service_tasks WHERE id=? AND party_id=? AND state='open'").get(source,party);
  if(!task)throw new ApiError(409,"This order is no longer open.");
  const c=JSON.parse(String(task.context_json));
  if(p.action==="substitute"){
    // Only zero-proof alternatives. Never upgrade a soft drink to alcohol,
    // increase its price, or take a pour reserved for another customer.
    const item=menuFor(db,house).find(i=>i.id===p.drinkId && i.enabled && !i.alcoholic);
    const replacement=item && barRecipe(item.id);
    if(!replacement || replacement.id===recipe.id)throw new ApiError(400,"Select a different nonalcoholic drink.");
    const {inStock}=barSupply(stock,reserved(glasses,open,r.id));
    if(!inStock(replacement))throw new ApiError(409,"That substitute just sold out.");
    db.prepare("UPDATE bar_glasses SET recipe=? WHERE id=?").run(JSON.stringify(replacement),r.id);
    if(!c.barExtra)reviseGuestDrink(db,party,r.seat,recipe.id,replacement);
    db.prepare("UPDATE pos_checks SET printed_at=NULL,printed_cents=NULL WHERE party_id=?").run(party);
    return {message:guest+replacement.label+" instead of "+recipe.label+". Same price and order time."};
  }
  if(p.action!=="refund")throw new ApiError(400,"Choose a substitute, wait, or refund.");
  db.prepare("UPDATE bar_glasses SET status='void' WHERE id=?").run(r.id);
  if(!c.barExtra){
    reviseGuestDrink(db,party,r.seat,recipe.id);
    creditRefusedOrder(db,party,c,true,[r.seat]);
    const amount=Number(c.orderCents??0),count=Number(db.prepare("SELECT COUNT(*) n FROM bar_glasses WHERE source=? AND status<>'void'").get(source)!.n);
    c.orderCents=Math.max(0,amount-Math.round(amount/(count+1)));
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify(c),source);
  }
  db.prepare("UPDATE pos_checks SET printed_at=NULL,printed_cents=NULL WHERE party_id=?").run(party);
  const finished=finishRound(db,source,now);
  refreshPayment(db,party);
  return {message:guest+recipe.label+" cancelled and removed from the bill.",finished};
}

export function barSnapshot(db:Database,shift:string,house:string,now:number,layout:C={}){
  const rows=list(db,shift);
  const inventoryRows=inventory(db,house,now);
  const parsed=rows.map(r=>({r,recipe:JSON.parse(r.recipe) as Recipe}));
  const open=openPours(db,shift,rows);
  const shortagesByGlass=shortages(parsed,inventoryRows,open);
  const orders=parsed.map(({r,recipe})=>({id:r.id,partyId:r.party_id,seat:r.seat,label:recipe.label,status:r.status,
    ...(shortagesByGlass.has(r.id)?{shortage:shortagesByGlass.get(r.id),original:recipe.id,waiting:!!(recipe as C).awaitingDelivery}:{}),
    priceCents:r.price,alcoholic:recipe.alcoholic,iceScoops:iceNeeded(recipe),
    ...(recipe.pendingPriceCents?{pendingPriceCents:recipe.pendingPriceCents,drinkId:recipe.id}:{})}));
  const tickets=parsed.filter(({r})=>r.status==="waiting" || r.status==="mixing").map(({r,recipe})=>({
    id:r.id,partyId:r.party_id,tableLabel:r.table_label,seat:r.seat,label:recipe.label,server:r.server,dueAt:r.due_at,recipe:Object.assign(recipe,prepSteps(recipe)),iceUnits:iceNeeded(recipe),
    claimedByCharacterId:r.mixer,wellId:r.well,counterWells:layout.counterWells?.[r.table_object],
    preparedId:open.matches.get(r.id)?.id
  }));
  const ready=parsed.filter(({r})=>r.status==="ready").map(({r,recipe})=>({
    id:r.id,tableLabel:r.table_label,seat:r.seat,label:recipe.label,drinkId:recipe.id,glass:recipe.glass,
    color:recipe.color,garnish:recipe.garnish,modifiers:recipe.modifiers,wellId:r.well,slot:r.slot,iceScoops:iceNeeded(recipe)
  }));
  const preparing=open.mixing.map(p=>{
    const recipe=barRecipe(p.recipe)!;
    return {id:p.id,openPour:true,wellId:p.well,claimedByCharacterId:p.mixer,recipe,label:recipe.label,iceUnits:iceNeeded(recipe)};
  });
  for(const p of open.all)if(p.slot!==null){
    const r=barRecipe(p.recipe)!;
    const drink={id:p.id,tableLabel:"Open pour",seat:0,openPour:true,label:r.label,drinkId:r.id,glass:r.glass,
      color:r.color,garnish:r.garnish,modifiers:r.modifiers,wellId:p.well,slot:p.slot,iceScoops:iceNeeded(r)};
    ready.push(drink);
  }
  const {inStock,spare}=barSupply(inventoryRows,reserved(rows,open));
  const menu=menuFor(db,house);
  return {...barIce(db,shift,layout),orders,tickets,ready,preparing,spare,inventory:inventoryRows,stock:Object.fromEntries(inventoryRows.map(p=>[p.id,p.available])),
    offMenu:menu.filter(d=>!d.enabled).map(({id,label,alcoholic,frozen})=>({id,label,alcoholic,frozen})),
    menu:menu.filter(d=>d.enabled).map(d=>({...d,available:inStock(barRecipe(d.id)!) || open.spare.some(p=>p.recipe===d.id)})),
    ids:ageRows(db,shift,rows)};
}

function addOn(db:Database,reg:ContentRegistry,shift:string,house:string,worker:string,p:C,now:number,check?:{layout:C,current:C}){
  const party=String(p.partyId),seat=p.seat;
  const table=db.prepare(`SELECT p.size,pt.object_id FROM parties p JOIN party_tables pt ON pt.party_id=p.id
    WHERE p.service_shift_id=? AND p.id=? AND p.state NOT IN ('waiting','walked-out','departed') AND p.departed_at IS NULL
      AND NOT EXISTS(SELECT 1 FROM dining_visits WHERE party_id=p.id)
      AND EXISTS(SELECT 1 FROM service_tasks WHERE party_id=p.id AND activity_id='server-contextual-greeting' AND state='completed')
      AND NOT EXISTS(SELECT 1 FROM service_tasks WHERE party_id=p.id AND activity_id='server-split-payment'
        AND state IN ('completed','claimed','open','dining'))`).get(shift,party);
  if(!table || !Number.isInteger(seat) || seat<1 || seat>Number(table.size))throw new ApiError(409,"Choose a seat on an open check.");
  if(check){
    const tables=[table,...db.prepare("SELECT object_id FROM party_group_tables WHERE party_id=?").all(party)];
    if(!tables.some(t=>{
      const stop=workStop(check.layout,reg,"",{},0,String(t.object_id));
      return stop && near(check.current,stop,check.layout);
    }))throw new ApiError(409,"Check ID in person at the guest’s table.");
    return inspectIds(db,shift,party,[seat],worker,p,now);
  }
  const item=menuFor(db,house).find(d=>d.id===p.drinkId && d.enabled);
  if(!item)throw new ApiError(409,"This drink is off the menu.");
  const rows=list(db,shift);
  if(rows.some(r=>r.party_id===party && r.seat===seat && r.status!=="served"))
    throw new ApiError(409,"Deliver this guest’s first glass before ordering another.");
  if(item.alcoholic){
    const id=ageRows(db,shift,rows).find(r=>r.partyId===party && r.seat===seat);
    if(p.verified!==true || !id)throw new ApiError(409,"Check this guest’s ID first.");
    if(!id.allowed)throw new ApiError(409,id.cutOff?"Two drinks served. Offer a shake.":"House policy requires age 21.");
  }
  const open=openPours(db,shift,rows);
  const {inStock}=barSupply(inventory(db,house,now),reserved(rows,open));
  const recipe=barRecipe(item.id)!;
  if(!inStock(recipe) && !open.spare.some(p=>p.recipe===item.id))throw new ApiError(409,"This drink is sold out.");
  const name=db.prepare("SELECT name FROM characters WHERE id=?").get(worker)!.name;
  // Give the round the same service clock as the first order, even if
  // nobody ever makes it to the well. Its single charge lives on the glass.
  const source=newId("task"),activity=reg.activityById.get(BEVERAGE)!;
  const context={barRound:true,barExtra:true,drinkId:item.id,drinkSeats:[seat],drinkOrderedAt:now,deliverGlass:true};
  db.prepare(`INSERT INTO service_tasks(id,service_shift_id,party_id,activity_id,owner_role_id,lane,priority,
      state,context_json,history_json,created_at,due_at,updated_at)
    VALUES(?,?,?,?,?,?,?,'open',?,'[]',?,?,?)`).run(source,shift,party,BEVERAGE,activity.roleId,activity.lane,115,
      JSON.stringify(context),now,now+180_000,now);
  const id=add(db,shift,party,seat,recipe,source,String(name),item.priceCents,now);
  db.prepare("UPDATE pos_checks SET printed_at=NULL,printed_cents=NULL WHERE party_id=?").run(party);
  return {ticketId:id};
}

const RAIL=[1,2,3,4,5,6,7,8];

// A loose glass is paid for out of stock once. The party, seat and sale are
// intentionally unknown until the actual handoff, even if a ticket arrives.
function looseGlass(p:Preparation){
  const r=barRecipe(p.recipe)!;
  return {loose:{looseBar:true,freePour:true,drinkOnly:true,drinkTray:1,menuId:"house",
    drinkId:r.id,drinkLabel:r.label,pourScore:p.score,pouredBy:p.mixer,barWell:p.well,
    barBartender:!!p.bartender,drinkOrderedAt:p.started,seatPlan:{seats:[],targets:[],sides:[]},
    servingDetails:{course:"drink",slot:r.id,id:r.id,glass:r.glass,color:r.color,garnish:r.garnish,
      iceScoops:iceNeeded(r),modifiers:[],temperature:r.blendMs?"frozen":r.glass==="mug"?"hot":"cold"}}};
}

export function looseTable(db:Database,shift:string,party:string){
  const visit=db.prepare(`SELECT p.size FROM parties p WHERE p.service_shift_id=? AND p.id=? AND p.departed_at IS NULL
    AND p.state NOT IN ('waiting','departed','walked-out') AND p.party_kind='npc'
    AND NOT EXISTS(SELECT 1 FROM dining_visits WHERE party_id=p.id)
    AND NOT EXISTS(SELECT 1 FROM service_tasks WHERE party_id=p.id AND activity_id='server-split-payment'
      AND state IN ('claimed','completed'))`).get(shift,party);
  if(!visit)throw new ApiError(409,"Choose a guest with an open check.");
  return Number(visit.size);
}

export function seatLooseGlass(db:Database,shift:string,house:string,party:string,seat:number,tray:string,c:C,now:number){
  const size=looseTable(db,shift,party);
  if(!Number.isInteger(seat) || seat<1 || seat>size)throw new ApiError(400,"Choose a seat at this table.");
  const recipe=barRecipe(c.drinkId)!;
  const rows=list(db,shift);
  const pending=rows.find(r=>r.party_id===party && r.seat===seat && r.status!=="served");
  if(recipe.alcoholic){
    const check=ageRows(db,shift,rows).find(r=>r.partyId===party && r.seat===seat);
    if(!check || check.age<21)throw new ApiError(409,"Check this guest’s ID before serving alcohol.");
    if(check.cutOff && !pending)throw new ApiError(409,"Two drinks served. Offer a zero-proof drink.");
  }
  let id:string;
  if(pending){
    const requested=JSON.parse(pending.recipe) as Recipe;
    if(pending.status!=="waiting" || requested.id!==recipe.id || requested.modifiers?.length ||
      requested.glass!==recipe.glass || requested.garnish!==recipe.garnish ||
      (requested.temperature && requested.temperature!==c.servingDetails.temperature))
      throw new ApiError(409,"That seat has a different order or a glass already on its way.");
    id=pending.id;
  }else{
    const price=menuFor(db,house).find(item=>item.id===recipe.id)?.priceCents;
    if(!price)throw new ApiError(409,"No price for this drink.");
    const name=db.prepare("SELECT name FROM characters WHERE id=?").get(c.pouredBy)?.name;
    id=add(db,shift,party,seat,{...recipe,pendingPriceCents:price},null,String(name??"Bar"),0,now);
  }
  db.prepare(`UPDATE bar_glasses SET status='carried',well=?,tray=?,mixer=?,bartender=?,mixed_at=?,score=? WHERE id=?`)
    .run(c.barWell,tray,c.pouredBy,Number(c.barBartender),now,c.pourScore,id);
  c.barGlass=id;
  c.barSource=pending?.source??null;
  c.barExtra=!pending?.source;
  c.drinkSeats=[seat];
  delete c.freePour;
  delete c.looseBar;
  return !pending;
}

function ringServed(db:Database,shift:string,p:C){
  const party=String(p.partyId);
  looseTable(db,shift,party);
  const glass=db.prepare(`UPDATE bar_glasses SET price=json_extract(recipe,'$.pendingPriceCents'),
    recipe=json_remove(recipe,'$.pendingPriceCents') WHERE shift_id=? AND party_id=? AND id=? AND seat=?
    AND status='served' AND source IS NULL AND price=0 AND json_extract(recipe,'$.pendingPriceCents')>0
    RETURNING price`).get(shift,party,String(p.servedId),Number(p.seat));
  if(!glass)throw new ApiError(409,"Check the seat. This glass is no longer awaiting entry.");
  db.prepare("UPDATE pos_checks SET printed_at=NULL,printed_cents=NULL WHERE party_id=?").run(party);
  refreshPayment(db,party);
  return {rungIn:true,priceCents:glass.price};
}
// Bar gun and bottle pours share the same eight physical pickup positions.
function occupiedSlots(db:Database,well:string){
  const slots=db.prepare("SELECT slot FROM bar_glasses WHERE well=? AND status='ready'").all(well);
  slots.push(...db.prepare("SELECT slot FROM bar_prepared WHERE well=? AND slot IS NOT NULL").all(well));
  slots.push(...db.prepare("SELECT json_extract(context_json,'$.dispensedSlot') AS slot FROM service_tasks "+
    "WHERE state IN ('open','claimed') AND activity_id='server-delivery-seat-match' AND json_extract(context_json,'$.dispenserId')=? "+
    "AND json_extract(context_json,'$.drinkCarried') IS NOT 1").all(well));
  return slots;
}
export function freeSlot(db:Database,well:string,requested?:number){
  const slots=occupiedSlots(db,well);
  return RAIL.find(n=>(requested===undefined || n===requested) && !slots.some(r=>r.slot===n));
}

type Grade={score:number,used:{id:string,ml:number}[]};
function debit(db:Database,house:string,shift:string,well:string,recipe:Recipe,grade:Grade,now:number){
  checkIce(db,shift,well,recipe,now);
  const take=db.prepare("UPDATE bar_stock SET loaded=loaded-? WHERE restaurant_id=? AND item=? AND loaded>=?");
  for(const i of grade.used)if(!take.run(i.ml,house,i.id,i.ml).changes)throw new ApiError(409,"Restock the "+i.id+" first.");
}
function keep(db:Database,house:string,glass:Glass,well:string,mixer:string,now:number,grade:Grade,make:MakeTray,bartender:boolean,placement?:{destination:"guest"|"carry"|"pass";slot?:number},prepared?:Preparation){
  const direct=placement?.destination==="guest",carry=placement?.destination==="carry";
  const requested=placement?.slot;
  const slot=direct || carry?null:freeSlot(db,well,requested)??null;
  if(!slot && !direct && !carry)throw new ApiError(409,requested?"Spot "+requested+" is occupied. Choose another pad.":"Clear a pickup spot first.");
  const recipe=JSON.parse(glass.recipe) as Recipe;
  if(!prepared)debit(db,house,glass.shift_id,well,recipe,grade,now);
  const src=glass.source?db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(glass.source):undefined;
  const c=JSON.parse(String(src?.context_json??"{}"));
  const ctx={barWell:well,barSource:glass.source,barGlass:glass.id,barExtra:!!c.barExtra || !glass.source,
    drinkOnly:true,drinkSeats:[glass.seat],drinkId:recipe.id,drinkLabel:recipe.label,
    drinkOrderedAt:glass.ordered_at,roundId:glass.source??glass.id,part:c.part,after:c.after,openingRound:c.openingRound,
    earlyRefill:c.earlyRefill,repeatDrink:c.repeatDrink,refillSeat:c.refillSeat,mainServedAt:c.mainServedAt,
    orderCents:0,quantity:1,servingDetails:{course:"drink",id:recipe.id,slot:c.drinkId??recipe.id,modifiers:recipe.modifiers??[],
      glass:recipe.glass,color:recipe.color,garnish:recipe.garnish,iceScoops:iceNeeded(recipe),
      temperature:recipe.blendMs?"frozen":recipe.temperature??(recipe.glass==="mug"?"hot":"cold")}};
  const tray=make(glass.party_id,direct?{...ctx,counterHandoff:true}:carry?{...ctx,barHandCarry:true}:ctx);
  hygieneStep(db,{activity_id:BEVERAGE,party_id:glass.party_id,service_shift_id:glass.shift_id},ctx,mixer,now,true);
  db.prepare(`UPDATE bar_glasses SET status='ready',well=?,slot=?,mixed_at=?,mixer=?,score=?,tray=?,bartender=?
    WHERE id=?`).run(well,slot,now,mixer,grade.score,tray,Number(bartender),glass.id);
  return {kept:true,ticketId:glass.id,...(direct?{handoff:tray}:carry?{carrying:tray}:{slot})};
}

function pair(db:Database,house:string,glass:Glass,pour:Preparation,now:number,make:MakeTray){
  if(!pour.slot || !db.prepare("DELETE FROM bar_prepared WHERE id=? AND shift_id=? AND slot=?")
      .run(pour.id,glass.shift_id,pour.slot).changes)throw new ApiError(409,"This pad changed. Check the rail again.");
  const result=keep(db,house,glass,pour.well,pour.mixer,now,{score:pour.score,used:[]},make,
    !!pour.bartender,{destination:"pass",slot:pour.slot},pour);
  return {...result,paired:true};
}

function barXP(db:Database,shift:string,worker:string,job:string,at:number,score:number,duty?:string){
  const growth=earn(db,worker,job,job!=="bartender-restock");
  // A pickup already contributes its tray score through the normal task.
  // A kept glass or a refill has no separate task to count toward offers.
  if(duty)earnShiftLoot(db,shift,worker,"bartender",duty,score,false,at);
  const xp=Math.max(8,Math.round(score/4));
  jobReview(db,shift,worker,newId("bar"),"bartender",xp,score,at);
  db.prepare(`UPDATE role_progress SET xp=xp+?,tasks_completed=tasks_completed+1,level=MIN(50,1+CAST((xp+?)/500 AS INTEGER))
    WHERE character_id=? AND role_id='bartender'`).run(xp,xp,worker);
  const personal=xp+commuteBonus(db,shift,worker,xp,at)+dutyBonus(db,shift,worker,"bartender",xp)+useRestedXp(db,worker,xp)+diningXp(db,worker,xp,at);
  db.prepare("UPDATE characters SET xp=xp+? WHERE id=?").run(personal,worker);
  return growth;
}
export const BAR_RESTOCK_MS=20_000;
export type BottleLoad={id:string,shift:string,well:string,item:string,readyAt:number,discardMl?:number};

export function barCommand(db:Database,reg:ContentRegistry,layout:C,current:C,house:string,action:string,p:C,now:number,make:MakeTray,loads:Map<string,BottleLoad>){
  const shift=current.service_shift_id,worker=current.character_id;
  if(action==="bar.release"){
    db.prepare("DELETE FROM bar_prepared WHERE shift_id=? AND mixer=? AND slot IS NULL AND (id=? OR (well=? AND recipe=?))")
      .run(shift,worker,String(p.ticketId),String(p.wellId),String(p.recipeId));
    db.prepare(`UPDATE bar_glasses SET status='waiting',well=NULL,mixer=NULL,started=NULL
      WHERE id=? AND shift_id=? AND status='mixing' AND mixer=?`).run(String(p.ticketId),shift,worker);
    return {released:true};
  }
  markWorkPoints(layout,reg);
  const wells=barWells(layout,reg);
  if(action==="bar.ice")return iceCommand(db,reg,layout,current,wells,p,now,loads);
  if(!wells.length)throw new ApiError(409,"No working bar well.");
  if(action==="bar.id")return addOn(db,reg,shift,house,worker,p,now,{layout,current});
  if(action==="bar.order"){
    if(!canUsePos(layout,reg,current,p.objectId))throw new ApiError(409,"Use a POS terminal.");
    if(p.servedId!==undefined)return ringServed(db,shift,p);
    return addOn(db,reg,shift,house,worker,p,now);
  }
  const well=String(p.wellId);
  const stop=workStop(layout,reg,"",{},0,well);
  if(!wells.some(w=>w.id===well) || !stop || !near(current,stop,layout))throw new ApiError(409,"Stand at the bar well.");
  if(action==="bar.restock"){
    if(db.prepare("SELECT 1 FROM bar_glasses WHERE shift_id=? AND well=? AND status='mixing' AND mixer<>?")
        .get(shift,well,worker) || db.prepare("SELECT 1 FROM bar_prepared WHERE shift_id=? AND well=? AND slot IS NULL AND mixer<>?")
        .get(shift,well,worker))throw new ApiError(409,"The well is in use.");
    const item=String(p.item);
    const load=loads.get(worker);
    if(p.cancel===true){
      if(load?.id===p.loadId)loads.delete(worker);
      return {canceled:true};
    }
    if(p.loadId===undefined){
      const discardMl=readyBottle(db,house,item,now).available;
      const id=newId("load");
      loads.set(worker,{shift,well,item,id,discardMl,readyAt:now+BAR_RESTOCK_MS});
      return {loadId:id,durationMs:BAR_RESTOCK_MS,discardMl};
    }
    if(!load || load.id!==p.loadId || load.shift!==shift || load.well!==well || load.item!==item || now>load.readyAt+30_000)
      throw new ApiError(409,"Restock interrupted. Start again.");
    if(now<load.readyAt)throw new ApiError(409,"Still restocking.");
    loads.delete(worker);
    const result=loadBottle(db,house,item,now,load.discardMl);
    const skill=training(db,reg,worker).roles.find(r=>r.id==="bartender")!;
    const cost=stockEffort(skill.bar??{},result.unitMl);
    dirtyHands(db,shift,worker,"Restocking",now,cost.soil);
    spend(db,shift,worker,now,cost.physical,cost.mental);
    const growth=barXP(db,shift,worker,"bartender-restock",now,Math.min(100,90+(skill.bar?.refill??0)+(skill.treeBonus["bartender/stock"]??0)),current.role_id);
    return {...result,growth};
  }
  const rows=list(db,shift),open=openPours(db,shift,rows);
  if(action==="bar.keep" && p.destination==="discard"){
    const staged=open.all.find(r=>r.slot && r.slot===p.slot && r.id===p.preparedId && r.well===well);
    if(!staged)throw new ApiError(409,"This pad changed. Check the rail again.");
    if([...open.matches.values()].includes(staged))throw new ApiError(409,"A guest has ordered this drink. Pair it under Tickets.");
    db.prepare("DELETE FROM bar_prepared WHERE id=?").run(staged.id);
    return {discarded:true,slot:staged.slot};
  }
  if(action==="bar.claim"){
    if(p.destination==="carry" && p.preparedId && !p.ticketId){
      const ready=open.all.find(r=>r.id===p.preparedId && r.well===well && r.slot && r.slot===p.slot);
      if(!ready)throw new ApiError(409,"This pad changed. Check the rail again.");
      db.prepare("DELETE FROM bar_prepared WHERE id=?").run(ready.id);
      return looseGlass(ready);
    }
    if(rows.some(g=>g.status==="mixing" && (g.well===well || g.mixer===worker)) ||
      open.mixing.some(g=>g.well===well || g.mixer===worker))throw new ApiError(409,"The drink or well is already in use.");
    if(p.recipeId!==undefined){
      const recipe=barRecipe(p.recipeId);
      if(!recipe || p.ticketId || p.preparedId)throw new ApiError(400,"Choose a bar recipe.");
      checkIce(db,shift,well,recipe);
      const {inStock}=barSupply(inventory(db,house,now),reserved(rows,open));
      if(!inStock(recipe))throw new ApiError(409,"Out of stock or reserved for an order.");
      const id=newId("mix");
      db.prepare("INSERT INTO bar_prepared(id,shift_id,well,mixer,recipe,started) VALUES(?,?,?,?,?,?)")
        .run(id,shift,well,worker,recipe.id,now);
      return {ticketId:id,openPour:true};
    }
  }
  const pouring=open.mixing.find(g=>g.id===p.ticketId && g.well===well && g.mixer===worker);
  if(pouring){
    const recipe=barRecipe(pouring.recipe)!;
    if(action==="bar.break")return shatter(db,house,shift,worker,well,recipe,p,now);
    const carry=p.destination==="carry";
    if(action!=="bar.keep" || (carry?p.slot!==undefined:p.destination!=="pass" || !RAIL.includes(p.slot)) || p.ticketSlot!==undefined)
      throw new ApiError(400,"Take the glass in hand or place it on a numbered pad.");
    if(!carry && !freeSlot(db,well,p.slot))throw new ApiError(409,"Spot "+p.slot+" is occupied. Choose another pad.");
    const attributes=characterAttributes(db,worker);
    const skill=training(db,reg,worker,attributes).roles.find(r=>r.id==="bartender");
    const grade=judgePour(recipe,p,now-pouring.started,skill?.pourMs,skill?.bar?.blend);
    const {spare}=barSupply(inventory(db,house,now),reserved(rows,open,pouring.id));
    for(const part of grade.used)if(part.ml>(spare[part.id]??0))throw new ApiError(409,"The remaining stock is reserved for an order.");
    const strain=toll("pour",grade.score<50,false,attributes,{}, {});
    grade.score=Math.max(5,grade.score-fatiguePenalty(condition(db,shift,worker,now),strain)-(current.role_id==="bartender"?0:skill?.cover??18));
    debit(db,house,shift,well,recipe,grade,now);
    if(carry)db.prepare("DELETE FROM bar_prepared WHERE id=?").run(pouring.id);
    else db.prepare("UPDATE bar_prepared SET slot=?,score=?,bartender=? WHERE id=?")
      .run(p.slot,grade.score,Number(current.role_id==="bartender"),pouring.id);
    dirtyHands(db,shift,worker,"Mixing drinks",now,1);
    spend(db,shift,worker,now,strain.physical,strain.mental);
    if(carry)return looseGlass({...pouring,score:grade.score,bartender:Number(current.role_id==="bartender")});
    return {kept:true,openPour:true,slot:p.slot};
  }
  const drink=rows.find(r=>r.id===p.ticketId);
  if(!drink)throw new ApiError(409,"That round has closed.");
  const atCounter=layout.counterWells?.[drink.table_object]?.includes(well);
  if(action==="bar.claim"){
    if(drink.status!=="waiting")throw new ApiError(409,"The drink or well is already in use.");
    const match=open.matches.get(drink.id);
    if(match || p.preparedId!==undefined){
      if(!match || match.well!==well || match.id!==p.preparedId || match.slot!==p.slot)
        throw new ApiError(409,"Check the guest’s ID, recipe and reserved pad.");
      return pair(db,house,drink,match,now,make);
    }
    checkIce(db,shift,well,JSON.parse(drink.recipe));
    // Even a full rail permits a bartender to walk a glass out by hand.
    db.prepare("UPDATE bar_glasses SET status='mixing',mixer=?,well=?,started=? WHERE id=?").run(worker,well,now,drink.id);
    return {ticketId:drink.id};
  }
  if(drink.status!=="mixing" || drink.well!==well || drink.mixer!==worker)throw new ApiError(409,"Claim this drink first.");
  if(action==="bar.break")return shatter(db,house,shift,worker,well,JSON.parse(drink.recipe),p,now);
  const direct=p.destination==="guest";
  if(direct && (!atCounter || p.seat!==drink.seat))throw new ApiError(409,"Only hand this drink to the guest who ordered it at this bar.");
  const carry=p.destination==="carry";
  if(!direct && !carry && p.destination!=="pass")throw new ApiError(400,"Choose the drink pass, carry the glass or serve the ordering guest.");
  // Only simulated staff use the first available pad. Never move a player’s
  // paired glass and ticket to a different pad after a stale snapshot.
  if(p.destination==="pass" || p.slot!==undefined || p.ticketSlot!==undefined){
    if(carry || direct || !RAIL.includes(p.slot) || p.slot!==p.ticketSlot)
      throw new ApiError(400,"Place the drink and ticket on the same numbered pad.");
  }
  const recipe=JSON.parse(drink.recipe) as Recipe;
  const job=recipe.blendMs?"bartender-blend":"bartender-pour";
  const attributes=characterAttributes(db,worker);
  const skill=training(db,reg,worker,attributes).roles.find(r=>r.id==="bartender");
  const grade=judgePour(recipe,p,now-drink.started,skill?.pourMs,skill?.bar?.blend);
  // Two wells can share the last bottle. Keep a full recipe measure for
  // the other tickets even if this pour is inside the scoring tolerance.
  if(grade.used.some((part,i)=>part.ml>recipe.ingredients[i]!.ml)){
    const {spare}=barSupply(inventory(db,house,now),reserved(rows,open));
    for(const [i,part] of grade.used.entries()){
      const target=recipe.ingredients[i]!;
      if(part.ml>target.ml+(spare[part.id]??0))
        throw new ApiError(409,`Measure ${target.label} again. The rest is reserved.`);
    }
  }
  const gear=gearForAction(db,reg,worker,"bartender",shift,current.role_id,job,{});
  const strain=toll("pour",grade.score<50,false,attributes,gear.stats,{});
  const role=reg.roleById.get("bartender")!;
  const region=db.prepare("SELECT region_id FROM restaurants WHERE id=?").get(house)!.region_id;
  const rush=regionalTime(String(region),drink.ordered_at).rush;
  const edition=editionBonus(db,reg,worker,current.role_id,"bartender",{activityId:job,
    first:true,final:true,controlled:true,success:grade.score>=80,guest:true,rush,
    late:0,pressure:0,timing:grade.score-100},shift);
  const technique=attributeBonus(role,attributes,gear.stats)+edition+
    drinkBonus(skill?.bar??{},recipe,p,grade,rush,now<=drink.due_at)+(skill?.treeBonus[actionNode.get(job)!]??0);
  const fatigue=fatiguePenalty(condition(db,shift,worker,now),strain);
  if(grade.score<100 && skill && Math.random()*100<skill.resist)grade.score=Math.round((100+grade.score)/2);
  grade.score=Math.min(100,Math.max(5,grade.score+technique-fatigue-(current.role_id==="bartender"?0:skill?.cover??18)));
  const result=keep(db,house,drink,well,worker,now,grade,make,current.role_id==="bartender",{destination:p.destination,slot:p.slot});
  if(gear.boost)spendBoost(db,gear.boost);
  if(gear.consume)db.prepare("DELETE FROM house_stock WHERE id=? AND shift_id=? AND borrower=?")
    .run(gear.consume,shift,worker);
  spend(db,shift,worker,now,strain.physical,strain.mental);
  const growth=barXP(db,shift,worker,job,now,grade.score,current.role_id);
  return {...result,growth};
}

export function barCleanup(db:Database,shift:string,now:number,carrying?:(id:string)=>boolean){
  db.prepare(`DELETE FROM bar_prepared WHERE shift_id=? AND slot IS NULL AND (started<? OR NOT EXISTS (
    SELECT 1 FROM shift_presences p WHERE p.service_shift_id=? AND p.character_id=mixer AND p.left_at IS NULL))`)
    .run(shift,now-120000,shift);
  if(!db.prepare("SELECT 1 FROM bar_glasses WHERE shift_id=? AND status IN ('waiting','mixing','ready','carried')").get(shift))return;
  db.prepare(`UPDATE bar_glasses SET status='void',slot=NULL WHERE shift_id=? AND status IN ('waiting','mixing','ready','carried')
    AND (EXISTS (SELECT 1 FROM parties p WHERE p.id=bar_glasses.party_id AND (p.departed_at IS NOT NULL OR p.state='walked-out'))
      OR (source IS NOT NULL AND NOT EXISTS (SELECT 1 FROM service_tasks s WHERE s.id=bar_glasses.source AND s.state='open'))
      OR (tray IS NOT NULL AND EXISTS(SELECT 1 FROM service_tasks d WHERE d.id=bar_glasses.tray AND d.state='expired')))`).run(shift);
  db.prepare(`UPDATE bar_glasses SET status='waiting',mixer=NULL,well=NULL,started=NULL
    WHERE shift_id=? AND status='mixing' AND (started<? OR NOT EXISTS (
      SELECT 1 FROM shift_presences p WHERE p.service_shift_id=? AND p.character_id=mixer AND p.left_at IS NULL))`)
    .run(shift,now-120000,shift);
  // NPC pickup keeps tasks open while the route owns them. Losing a
  // worker or reloading mid-walk must not strand an invisible glass.
  if(carrying)for(const row of db.prepare(`SELECT DISTINCT t.id FROM bar_glasses b JOIN service_tasks t ON t.id=b.tray
      WHERE b.shift_id=? AND b.status='carried' AND t.state='open'`).all(shift)){
    const id=String(row.id);
    if(carrying(id))continue;
    db.prepare("UPDATE service_tasks SET state='expired',updated_at=? WHERE id=?").run(now,id);
    remakeGlass(db,id,now);
  }
}

export function barPickup(db:Database,reg:ContentRegistry,tray:string,shift:string,worker:string|null,at:number){
  const changes=db.prepare("UPDATE bar_glasses SET status='carried',slot=NULL WHERE tray=? AND status='ready'").run(tray).changes;
  if(worker && changes){
    const skill=training(db,reg,worker).roles.find(r=>r.id==="bartender")!;
    return barXP(db,shift,worker,"bartender-pickup",at,Math.min(100,90+(skill.bar?.pickup??0)+(skill.treeBonus["bartender/fundamentals"]??0)));
  }
}
export function remakeGlass(db:Database,tray:string,at:number,missing?:number[]){
  if(missing){
    db.prepare(`UPDATE bar_glasses SET status='served',served_at=?,slot=NULL
      WHERE tray=? AND status='carried' AND seat NOT IN (SELECT value FROM json_each(?))`)
      .run(at,tray,JSON.stringify(missing));
  }
  db.prepare(`UPDATE bar_glasses SET status='waiting',well=NULL,slot=NULL,tray=NULL,mixer=NULL,score=NULL,mixed_at=NULL,
    started=NULL,attempts=attempts+1,due_at=MIN(due_at,?) WHERE tray=? AND status IN ('ready','carried')`).run(at,tray);
}
export function serveBar(db:Database,tray:string,source:unknown,now:number){
  // Guard the last handoff too, including prepared, shared and direct
  // counter trays. A previous party's approval never travels with a drink.
  if(db.prepare(`SELECT 1 FROM bar_glasses g LEFT JOIN bar_ids b ON b.party_id=g.party_id AND b.seat=g.seat
      WHERE g.tray=? AND g.status IN ('ready','carried') AND json_extract(g.recipe,'$.alcoholic')=1
      AND (b.age IS NULL OR b.age<21) LIMIT 1`).get(tray))
    throw new ApiError(409,"Check this guest’s ID before serving alcohol.");
  const changed=db.prepare(`UPDATE bar_glasses SET status='served',served_at=?,slot=NULL
    WHERE tray=? AND status IN ('ready','carried')`).run(now,tray).changes;
  if(!changed || !source)return;
  return finishRound(db,String(source),now);
}
function finishRound(db:Database,source:string,now:number){
  if(db.prepare("SELECT 1 FROM bar_glasses WHERE source=? AND status NOT IN ('served','void')").get(source))return;
  return db.prepare(`UPDATE service_tasks SET state='completed',completed_at=?,updated_at=?,
    context_json=json_set(context_json,'$.servedOrder',json_extract(context_json,'$.barExtra') IS NOT 1,'$.menuSupplyCents',0)
    WHERE id=? AND state='open' RETURNING *`).get(now,now,String(source));
}
export function barGrade(db:Database,tray:string,delivery:number){
  const mean=db.prepare("SELECT AVG(score) AS grade FROM bar_glasses WHERE tray=?").get(tray)?.grade;
  return mean==null?delivery:Math.round((delivery+Number(mean))/2);
}

// Use one setup and blend for identical glasses on the same ticket.
// Measure every serving. No second well can plan the same glass.
const pitcherMl=1000;
export function barJobs(db:Database,shift:string,house:string,wells:string[],now:number,human:boolean){
  const rows=production(db).all(shift) as unknown as WorkGlass[];
  const waiting=rows.filter(r=>r.status==="waiting" && (!human || now-r.ordered_at>=30_000));
  if(!waiting.length)return [];
  const open=openPours(db,shift,rows);
  const stock=wellStock(db,house,now,rows,open);
  const jobs=[];
  const ice=wellLevels(db,shift);
  for(const well of wells){
    if(ice[well]?.crackedAt)continue;
    const cubes=ice[well]?.remaining??Infinity;
    if(!waiting.length)break;
    if(rows.some(r=>r.status==="mixing" && r.well===well) || open.mixing.some(p=>p.well===well))continue;
    const paired=waiting.findIndex(g=>open.matches.get(g.id)?.well===well);
    if(paired!==-1){
      const g=waiting.splice(paired,1)[0]!,prepared=open.matches.get(g.id)!;
      jobs.push({id:"bar/"+g.id,party_id:null,activity_id:"bartender-pour",owner_role_id:"bartender",
        due_at:g.due_at,created_at:g.ordered_at,updated_at:g.ordered_at,priority:115,phase_index:0,
        context_json:JSON.stringify({mixAt:well}),barJob:{well,id:g.id,preparedId:prepared.id,ms:1200}});
      continue;
    }
    const spaces=RAIL.length-occupiedSlots(db,well).length;
    if(spaces<=0)continue;
    // Skip a blocked recipe while its shipment is in transit. Other
    // guests can still be served in due order from the available stock.
    const next=waiting.findIndex(glass=>!open.matches.has(glass.id) && iceNeeded(JSON.parse(glass.recipe))<=cubes && (JSON.parse(glass.recipe) as Recipe).ingredients.every(i=>{
      const p=stock.get(i.id)!;
      if(p.available>=i.ml)return true;
      // Another well has already earmarked this serving. Let it finish.
      if(p.loaded>=i.ml)return false;
      return p.reserve>0 || (!p.incoming && !!db.prepare(
        "SELECT 1 FROM restaurants WHERE id=? AND is_npc=1 AND treasury_cents>=?").get(house,p.cents*3-(p.creditCents??0)));
    }));
    if(next===-1)continue;
    const g=waiting.splice(next,1)[0]!,recipe=JSON.parse(g.recipe) as Recipe;
    const need=recipe.ingredients.find(i=>stock.get(i.id)!.available<i.ml);
    const batch=[g.id],volume=recipe.ingredients.reduce((sum,i)=>sum+i.ml,0);
    while(!need && g.source && batch.length<spaces && volume*(batch.length+1)<=pitcherMl && iceNeeded(recipe)*(batch.length+1)<=cubes &&
        recipe.ingredients.every(i=>stock.get(i.id)!.available>=i.ml*(batch.length+1))){
      const index=waiting.findIndex(r=>!open.matches.has(r.id) && r.source===g.source && r.recipe===g.recipe);
      if(index<0)break;
      batch.push(waiting.splice(index,1)[0]!.id);
    }
    if(!need)for(const i of recipe.ingredients)stock.get(i.id)!.available-=i.ml*batch.length;
    const ms=need?BAR_RESTOCK_MS:Math.round(recipe.ingredients.reduce((t,i)=>t+batch.length*i.ml*1000/i.mlPerSec+650,1800)
      +recipe.blendMs+900*(batch.length-1)+batch.length*650*iceNeeded(recipe)+300*prepSteps(recipe).shakeStrokes);
    jobs.push({id:"bar/"+batch.join("/"),party_id:null,activity_id:need?"bartender-restock":recipe.blendMs?"bartender-blend":"bartender-pour",
      owner_role_id:"bartender",due_at:g.due_at,created_at:g.ordered_at,updated_at:g.ordered_at,priority:115,phase_index:0,
      context_json:JSON.stringify({mixAt:well}),barJob:{well,id:g.id,batch,ms,restock:need?.id}});
  }
  return jobs;
}

export function npcMix(db:Database,shift:string,house:string,npc:string,level:number,job:C,now:number,make:MakeTray){
  if(job.kind)return npcIce(db,shift,job,now);
  const rows=list(db,shift);
  const g=rows.find(r=>r.id===job.id && r.status==="waiting");
  if(!g || rows.some(r=>r.status==="mixing" && r.well===job.well))return;
  const open=openPours(db,shift,rows);
  if(open.mixing.some(p=>p.well===job.well))return;
  const prepared=open.matches.get(g.id);
  if(prepared || job.preparedId){
    if(prepared && prepared.well===job.well && prepared.id===job.preparedId)pair(db,house,g,prepared,now,make);
    return;
  }
  if(!freeSlot(db,job.well))return;
  const recipe=JSON.parse(g.recipe) as Recipe;
  const stock=wellStock(db,house,now,rows,open);
  if(job.restock){
    const product=stock.get(job.restock)!;
    const need=recipe.ingredients.find(i=>i.id===job.restock);
    if(!need || product.loaded>=need.ml)return;
    if(product.reserve)loadBottle(db,house,product.id,now);
    else if(!product.reserve && !product.incoming && db.prepare("SELECT 1 FROM restaurants WHERE id=? AND is_npc=1 AND treasury_cents>=?")
        .get(house,product.cents*3-(product.creditCents??0)))buyBarStock(db,house,product.id,3,now);
    return;
  }
  const ice=wellLevels(db,shift);
  if(ice[job.well]?.crackedAt)return;
  let cubes=ice[job.well]?.remaining??Infinity;
  // A player can take a glass or consume stock while a coworker walks.
  // Keep only the unclaimed portion that still fits the rail and bottles.
  for(const id of job.batch??[g.id]){
    const glass=rows.find(r=>r.id===id && r.status==="waiting" && r.source===g.source && r.recipe===g.recipe);
    if(!glass || open.matches.has(glass.id))continue;
    if(!freeSlot(db,job.well) || recipe.ingredients.some(i=>stock.get(i.id)!.available<i.ml))break;
    if(cubes<iceNeeded(recipe))break;
    cubes-=iceNeeded(recipe);
    for(const i of recipe.ingredients)stock.get(i.id)!.available-=i.ml;
    keep(db,house,glass,job.well,npc,now,{score:Math.min(99,65+level*5+Math.round(Math.random()*10)),used:recipe.ingredients},make,true);
  }
}
