import {type Database,type Snapshot,ApiError} from "./types.js";
import {recordGreeting} from "./host-rotation.js";
import {rewardVisit} from "./dining-xp.js";
import {npcServerId} from "./server-sections.js";
import {barRecipe,type Recipe} from "./bar-stock.js";
import {recipeItem} from "./menu-board.js";
import {near} from "./floor-work.js";
import {INTERACTION_RADIUS} from "./floor-visits.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {apportion,visitSeatItems} from "./pos-checks.js";
import {prepareOnce} from "./statements.js";
import {availableMains} from "./protein-stock.js";
import {reserveMain} from "./protein-cuts.js";
import {chooseCourse,visitMenu,type VisitChoice,type VisitItem} from "./visit-menu.js";
import {dinnerTrays} from "./table-conversation.js";
import {currentParty,diners,type GuestSeat} from "./dining-seats.js";

type Line=VisitChoice & {seat?:number,tray?:number,resume?:Stage,orderedAt:number,delivered:boolean,deliveredAt?:number,refunded?:boolean,
  bites?:number,nextBiteAt?:number,sipTimes?:number[],freezeUntil?:number,burnUntil?:number,waiter?:ReturnType<typeof visitServer>};
type Stage="seating"|"drink"|"starter"|"main"|"dessert"|"waiting"|"eating"|"refill"|"check"|"settling"|"paid"|"closed";
type Visit={partyId:string,house:string,shift:string,character:string,size:number,stage:Stage,members:GuestSeat[],creditCents:number,
  menu:VisitItem[],lines:Line[],revision:number,tableObjectId:string|null,tableLabel:string,admittedAt:number};
type Issue=(activity:string,context:Record<string,unknown>)=>string;

// Only the diner gets this copy of the menu and the running check. Kitchen
// work still uses the ordinary chain, shift clock, stock, burners and staff.
export function beginVisit(db:Database,reg:ContentRegistry,house:string,party:string){
  const order=db.prepare("SELECT guest_voice,offered_drinks_json FROM party_orders WHERE party_id=?").get(party)!;
  const voice=JSON.parse(String(order.guest_voice));
  const menu=visitMenu(db,house,reg,voice.board && {...voice.board,drinks:JSON.parse(String(order.offered_drinks_json))});
  db.prepare("INSERT INTO dining_visits(party_id,stage,menu_json) VALUES(?,'seating',?)").run(party,JSON.stringify(menu));
  delete voice.trays;
  voice.bulk=false;
  voice.plan={starter:"",refill:"",dessert:"",after:"",pair:false,
    starters:menu.filter(i=>i.course==="starter").map(i=>i.slot),desserts:menu.filter(i=>i.course==="dessert").map(i=>i.slot)};
  // A diner reading the menu hasn't reserved a random steak yet.
  db.prepare("UPDATE party_orders SET guest_voice=?,quantity=0,bulk=0,order_cents=0 WHERE party_id=?").run(JSON.stringify(voice),party);
}

// The menu is a fixed quote for this visit. Once a client has it, only the
// main course stock check still needs those recipes during publication.
const partyVisit=prepareOnce(`SELECT v.stage,v.revision,v.lines_json,
    COALESCE(c.discount_cents,0)+COALESCE(r.cost_cents,0) AS credit,
    CASE WHEN v.party_id=? AND v.stage<>'main' THEN NULL ELSE v.menu_json END AS menu_json,
    p.guest_character_id,p.table_label,p.size,p.service_shift_id,p.created_at,t.object_id,s.restaurant_id
    FROM dining_visits v JOIN parties p ON v.party_id=p.id JOIN service_shifts s ON s.id=p.service_shift_id
    LEFT JOIN pos_checks c ON c.party_id=p.id LEFT JOIN service_recoveries r ON r.party_id=p.id
    LEFT JOIN party_tables t ON t.party_id=p.id WHERE v.party_id=?`);
function read(db:Database,party:string,knownMenu?:string):Visit|undefined{
  const row=partyVisit(db).get(knownMenu??null,party);
  if(!row)return;
  return {partyId:party,shift:String(row.service_shift_id),house:String(row.restaurant_id),character:String(row.guest_character_id),members:diners(db,party),
    size:Number(row.size),creditCents:Number(row.credit),stage:row.stage as Stage,menu:row.menu_json===null?[]:JSON.parse(String(row.menu_json)),lines:JSON.parse(String(row.lines_json)),
    revision:Number(row.revision),tableObjectId:row.object_id?String(row.object_id):null,tableLabel:String(row.table_label),admittedAt:Number(row.created_at)};
}
function change(db:Database,v:Visit,stage:Stage){
  if(v.members.length)db.prepare("UPDATE dining_seats SET responded=0 WHERE party_id=? AND responded=1").run(v.partyId);
  db.prepare("UPDATE dining_visits SET stage=?,lines_json=?,revision=revision+1 WHERE party_id=?")
    .run(stage,JSON.stringify(v.lines),v.partyId);
  if(["drink","starter","main","dessert","check"].includes(stage))
    db.prepare("UPDATE parties SET service_phase='reading-menu',state='dining' WHERE id=?").run(v.partyId);
}

// Index drinks and plates in the diner's private receipt, never in another
// person's check. The line references are shared with the row we persist.
function ownVisit(db:Database,v:Visit,character:string):Visit{
  const member=v.members.find(m=>m.character===character);
  let creditCents=0;
  if(v.creditCents){
    // Split the net bill using the same tie break as the printed receipt.
    // Splitting the discount itself would move the odd cent to another seat.
    const amounts=Array.from({length:v.size},()=>0);
    for(const item of visitSeatItems(db,v.partyId,v.size,v.lines))amounts[item.seat-1]!+=item.totalCents;
    const net=Math.max(0,amounts.reduce((a,b)=>a+b,0)-v.creditCents);
    const i=(member?.seat??1)-1;
    creditCents=amounts[i]!-apportion(net,amounts)[i]!;
  }
  return {...v,character,creditCents,lines:member?v.lines.filter(l=>l.seat===member.seat):v.lines};
}

// A refill replaces the glass only when served. Temperature cooldowns
// belong to the diner and survive both a refill and a reconnect.
function currentGlass(v:Visit){
  if(!v.tableObjectId || ["seating","paid","closed"].includes(v.stage))return;
  const drinkIndex=v.lines.findLastIndex(line=>line.course==="drink" && line.delivered && !line.refunded);
  if(drinkIndex<0)return;
  const sips=v.lines[drinkIndex]!.sipTimes?.length??0;
  const freezeUntil=v.lines.reduce((latest,line)=>Math.max(latest,line.freezeUntil??0),0);
  const burnUntil=v.lines.reduce((latest,line)=>Math.max(latest,line.burnUntil??0),0);
  return {partyId:v.partyId,drinkIndex,sips,freezeUntil,...(burnUntil?{burnUntil}:{})};
}

export function sipDrink(db:Database,shift:string,character:string,payload:Record<string,unknown>,at:number){
  const party=currentParty(db,shift,character);
  const all=party && party===payload.partyId?read(db,party):undefined;
  const v=all && ownVisit(db,all,character);
  const glass=v && currentGlass(v);
  if(!v || !glass || payload.drinkIndex!==glass.drinkIndex || payload.sips!==glass.sips)
    throw new ApiError(409,"Your glass has changed.");
  if(glass.sips>=6 || at<Math.max(glass.freezeUntil,glass.burnUntil??0))return {...glass,drank:false};
  const line=v.lines[glass.drinkIndex]!;
  (line.sipTimes??=[]).push(at);
  if(line.temperature==="cold"){
    const recent=v.lines.filter(l=>l.temperature==="cold").flatMap(l=>l.sipTimes??[]).filter(t=>t>at-6000);
    if(recent.length>=3)line.freezeUntil=at+10_000;
  }else if(line.temperature==="hot" && at-(line.deliveredAt??line.orderedAt)<300_000){
    // A rested cup cools without ticking the table. The last sip of a
    // previous, still-hot cup counts even if a refill has just arrived.
    const recent=v.lines.filter(l=>l.temperature==="hot" && at-(l.deliveredAt??l.orderedAt)<300_000)
      .flatMap(l=>l.sipTimes??[]).filter(t=>t>at-4000);
    if(recent.length>=2)line.burnUntil=at+10_000;
  }
  // Preserve the menu revision. Drinking does not invalidate a concurrent
  // course selection or call a server away from another table.
  db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(all!.lines),v.partyId);
  return {...currentGlass(v)!,drank:true};
}

function plateFor(v:Visit){
  if(!v.tableObjectId || ["paid","closed","seating"].includes(v.stage))return;
  const plateIndex=v.lines.findLastIndex(l=>l.course!=="drink" && l.delivered && !l.refunded);
  if(plateIndex<0)return;
  const line=v.lines[plateIndex]!;
  return {partyId:v.partyId,plateIndex,bites:line.bites??0,portions:line.course==="main"?8:4,nextBiteAt:line.nextBiteAt??0};
}

// The known bite count rejects repeated clicks on the same portion. Counts
// live with the delivered line, independent of the order/check revision.
export function biteFood(db:Database,shift:string,character:string,payload:Record<string,unknown>,at:number){
  const party=currentParty(db,shift,character);
  const all=party && party===payload.partyId?read(db,party):undefined;
  const v=all && ownVisit(db,all,character);
  const plate=v && plateFor(v);
  if(!v || !plate || plate.partyId!==payload.partyId || plate.plateIndex!==payload.plateIndex)
    throw new ApiError(409,"This plate is no longer on the table.");
  if(plate.bites!==payload.bites || plate.bites>=plate.portions || at<plate.nextBiteAt)return {...plate,ate:false};
  const line=v.lines[plate.plateIndex]!;
  line.bites=plate.bites+1;
  line.nextBiteAt=at+2800;
  db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(all!.lines),v.partyId);
  return {...plateFor(v)!,ate:true};
}

const latestVisit=prepareOnce(`SELECT p.id FROM parties p JOIN dining_visits v ON p.id=v.party_id
  LEFT JOIN dining_seats d ON d.party_id=p.id WHERE p.service_shift_id=? AND coalesce(d.character_id,p.guest_character_id)=?
    AND d.left_at IS NULL ORDER BY p.rowid DESC LIMIT 1`);
const clearingTask=prepareOnce("SELECT created_at FROM service_tasks WHERE party_id=? AND state='dining' AND activity_id='server-dessert-check-read'");
const dinerBalance=prepareOnce("SELECT cash_cents FROM characters WHERE id=?");
export function visitFor(db:Database,shift:string,character:string,knownMenu?:string){
  const id=latestVisit(db).get(shift,character);
  if(!id)return;
  const v=ownVisit(db,read(db,String(id.id),knownMenu)!,character);
  const member=v.members.find(m=>m.character===character);
  if(member && !["closed","paid"].includes(v.stage)){
    if(member.done)v.stage="settling";
    else if(member.responded)v.stage="waiting";
  }
  const {house,lines,stage,menu,partyId,revision,tableLabel,tableObjectId,admittedAt,size}=v;
  const stock=stage==="main"?availableMains(db,house,shift,true,
    {variations:Object.fromEntries(menu.map(i=>[i.slot,i.id])),prices:{}}):null;
  const soldOut=stock?menu.filter(i=>i.course==="main" && !(stock.get(i.slot)??0)).map(i=>i.id):[];
  const clear=stage==="eating" && clearingTask(db).get(partyId);
  const served=lines.find(l=>l.course==="main")?.deliveredAt;
  return {stage,menu,revision,soldOut,partyId,tableLabel,tableObjectId,admittedAt,size,sip:currentGlass(v),plate:plateFor(v),
    ...(member?{seat:member.seat,waitingForOthers:!!member.responded || !!member.done && stage==="settling"}:{}),
    lines:lines.map(({sipTimes,freezeUntil,burnUntil,...line})=>line.course==="drink"?{...line,sips:sipTimes?.length??0}:line),
    canFinish:stage==="eating" && !!clear && !!served && (Date.now()-served>=360_000 ||
      size===1 && lines.some(l=>l.course==="main" && l.bites===8)),
    balance:Number(dinerBalance(db).get(character)!.cash_cents),
    ...(v.creditCents?{creditCents:v.creditCents}:{}),
    total:lines.reduce((n,l)=>n+(l.refunded?0:l.priceCents),0)-v.creditCents};
}

function post(db:Database,v:Visit,cents:number){
  if(!cents)return;
  const result=db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=? AND (? > 0 OR cash_cents>=?)")
    .run(cents,v.character,cents,-cents);
  if(!result.changes)throw new ApiError(409,"You don’t have enough for that order.");
  db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES(?,?,?,?,?,'party',?,?)`).run(newId("ledger"),v.house,v.character,cents>0?"meal-refund":"meal-order",cents,v.partyId,Date.now());
}

function afterDrink(v:Visit):Stage{return v.menu.some(i=>i.course==="starter")?"starter":"main";}

function waitingLines(v:Visit){
  return v.lines.filter(l=>!l.delivered && !l.refunded).sort((a,b)=>a.seat!-b.seat!);
}

function refund(db:Database,v:Visit,l:Line){
  if(l.delivered || l.refunded)return;
  const payer=v.members.find(m=>m.seat===l.seat)?.character??v.character;
  post(db,{...v,character:payer},l.priceCents);
  l.refunded=true;
}

// The bar may resolve a shortage while other drinks for the same table
// are already in flight. Preserve the quoted slot, price and original
// waiting clock for payroll, even if a different glass will be served.
export function reviseGuestDrink(db:Database,party:string,seat:number,original:string,replacement?:Recipe){
  const v=read(db,party);
  if(!v || v.stage!=="waiting")return;
  const l=waitingLines(v).find(l=>l.course==="drink" && (l.seat??1)===seat && l.id===original);
  if(!l)return;
  if(replacement){
    const temp=replacement.temperature??recipeItem(replacement.id)?.defaultTemperatureId??"";
    l.id=replacement.id;
    l.label=replacement.label;
    l.modifiers=[];
    l.temperature=temp;
    l.temperatureLabel=temp==="hot"?"Hot":temp==="cold"?"Cold":"";
  }else refund(db,v,l);
  db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(v.lines),party);
}

// A check belongs to an individual. The physical clearing and payment task
// remains shared, and is fired once when every diner has finished.
function requestSettlement(db:Database,v:Visit,issue:Issue){
  const job=db.prepare(`SELECT id FROM service_tasks WHERE party_id=?
    AND activity_id IN ('server-two-bite-check','server-dessert-check-read')
    AND state IN ('dining','open','claimed') LIMIT 1`).get(v.partyId);
  change(db,v,"settling");
  if(!job)return issue("server-split-payment",{pauseMs:0});
  const now=Date.now();
  db.prepare(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),created_at=?,updated_at=?
    WHERE id=? AND state='dining'`).run(now,now,now,String(job.id));
}

function traysFor(lines:Line[]){
  return lines.map((l,i)=>{
    l.tray=i+1;
    return {menuId:l.slot,places:[{index:l.seat!-1,side:l.sideSlot}]};
  });
}

// Each guest commits their own order against the same menu revision. The
// second reply releases one conversation and distinct tickets by real seat.
// Extras keep their individual place in line and go through the ordinary
// service path so every plate still needs stock, a cook and a runner.
function fireShared(db:Database,v:Visit,issue:Issue){
  const lines=waitingLines(v),first=lines[0];
  if(!first){
    if(v.members.every(m=>m.done))return requestSettlement(db,v,issue);
    if(v.stage==="eating"){
      finishDinner(db,v);
      return;
    }
    change(db,v,v.stage==="starter"?"main":v.stage==="refill"?"eating":"check");
    return;
  }
  const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(v.partyId)!.guest_voice));
  let activity="server-seat-order";
  const context:Record<string,unknown>={pauseMs:0,quantity:1,orderedAt:first.orderedAt};
  const opening=first.course==="drink" && !first.resume;
  const choices=opening || first.course==="main"?lines:[first];
  voice.sharedChoices=choices.map(({orderedAt,waiter,delivered,...choice})=>choice);
  if(opening){
    const waiter=first.waiter;
    if(waiter?.serverSlotId){
      recordGreeting(db,v.partyId,npcServerId(String(waiter.serverSlotId)),String(waiter.serverName));
      context.heardAtTable=true;
    }else if(waiter?.serverCharacterId)recordGreeting(db,v.partyId,String(waiter.serverCharacterId));
    activity="server-contextual-greeting";
    // Each invited diner pays for their own seat. Keep that instruction
    // on the original greeting so reprints and handoffs cannot regroup it.
    context.splitAfter=Array.from({length:v.size-1},(_,i)=>i+1);
    voice.plan.opening=lines.map(l=>l.slot);
    db.prepare("UPDATE party_orders SET drink_id=? WHERE party_id=?").run(first.slot,v.partyId);
  }else if(first.course==="main"){
    voice.side=first.sideSlot;
    voice.trays=traysFor(lines);
    db.prepare("UPDATE party_orders SET menu_id=?,order_cents=?,price_delta=?,quantity=1 WHERE party_id=?")
      .run(first.slot,first.supplementCents,first.bandCents,v.partyId);
    const course=voice.plan.starter?2:1;
    Object.assign(context,{part:"main",menuId:first.slot,course,courses:course,tomato:false});
  }else if(first.course==="drink"){
    Object.assign(context,{part:"refill",item:first.slot,drinkId:first.slot,refillSeat:first.seat!-1});
  }else{
    voice.plan[first.course]=first.slot;
    Object.assign(context,{part:first.course,item:first.slot});
  }
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(voice),v.partyId);
  change(db,v,"waiting");
  return issue(activity,context);
}

function orderShared(db:Database,v:Visit,character:string,payload:Record<string,unknown>,issue:Issue,
    receive?: (table:string|null)=>ReturnType<typeof visitServer>){
  const member=v.members.find(m=>m.character===character);
  if(!member || member.leftAt!==null || member.done || member.responded)
    throw new ApiError(409,"Your seat has already answered.");
  const stage=v.stage;
  const check=payload.course==="check";
  const skip=payload.skip===true;
  if(stage==="eating" && payload.course==="refill"){
    change(db,v,"refill");
    return {costCents:0};
  }
  const finished=payload.course==="finished" && stage==="eating";
  if(finished)checkDinnerTime(ownVisit(db,v,character));
  if(!["drink","starter","main","dessert","refill","check"].includes(stage) && !(check && stage==="eating") && !finished)
    throw new ApiError(409,"Wait for your current course first.");
  if(skip && !["starter","dessert","refill"].includes(stage) ||
     !skip && !check && !finished && (stage==="refill"?"drink":stage)!==payload.course)
    throw new ApiError(409,"That choice isn't available for this course.");
  const waiter=stage==="eating"?undefined:receive?.(v.tableObjectId);
  if(waiter && !waiter.takingOrder)throw new ApiError(409,"Wait for your server to reach the table.");
  const item=check || skip || finished?undefined:chooseCourse(v.menu,payload);
  if(item){
    const line:Line={...item,seat:member.seat,orderedAt:Date.now(),delivered:false,...(waiter?{waiter}:{}),
      ...(stage==="refill"?{resume:"eating"}:{})};
    v.lines.push(line);
    if(item.course==="main"){
      const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(v.partyId)!.guest_voice));
      const stock=availableMains(db,v.house,v.shift,true,voice.board)!;
      if(!stock.get(item.slot))throw new ApiError(409,"The kitchen just sold out of that dish.");
      // Reserve the first plate now. Other orders, including the same dish
      // from the other seat, must see that stock as spoken for.
      db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.trays',json(?)) WHERE party_id=?")
        .run(JSON.stringify(traysFor(waitingLines(v))),v.partyId);
    }
    post(db,{...v,character},-item.priceCents);
  }
  member.responded=1;
  member.done=Number(check);
  db.prepare("UPDATE dining_seats SET responded=1,done=? WHERE party_id=? AND seat=?")
    .run(member.done,v.partyId,member.seat);
  const costCents=item?.priceCents??0;
  if(v.members.some(m=>!m.done && !m.responded)){
    db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(v.lines),v.partyId);
    return {costCents,waitingForOthers:true,waiter};
  }
  return {costCents,taskId:fireShared(db,v,issue),waiter};
}

// Disconnects don't call this. Explicitly leaving one seat cannot cancel a
// peer's order, hand over their receipt or give a stranger the vacant chair.
export function leaveSeat(db:Database,party:string,character:string,issue:Issue){
  const v=read(db,party);
  const me=v?.members.find(m=>m.character===character && m.leftAt===null);
  if(!v || !me || !v.members.some(m=>m!==me && m.leftAt===null))return false;
  db.prepare("UPDATE dining_seats SET left_at=?,done=1 WHERE party_id=? AND character_id=?")
    .run(Date.now(),party,character);
  me.done=1;
  if(["drink","starter","main","dessert","check","refill","eating"].includes(v.stage)){
    for(const l of v.lines)if(l.seat===me.seat)refund(db,v,l);
    db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(v.lines),party);
    if(v.stage==="main")db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.trays',json(?)) WHERE party_id=?")
      .run(JSON.stringify(traysFor(waitingLines(v))),party);
    if(v.members.every(m=>m.done || m.responded))fireShared(db,v,issue);
  }
  return true;
}

function checkDinnerTime(v:Visit){
  const last=v.lines.find(l=>l.course==="main");
  if(!last?.deliveredAt || Date.now()-last.deliveredAt<360_000 && !(v.size===1 && last.bites===8))
    throw new ApiError(409,"Give everyone time to eat.");
}

function finishDinner(db:Database,v:Visit){
  // Finish the dining pause only. Staff still visit and clear the plates.
  const now=Date.now();
  const advanced=db.prepare(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),created_at=?,updated_at=?
    WHERE party_id=? AND state='dining' AND activity_id='server-dessert-check-read'`).run(now,now,now,v.partyId);
  if(!advanced.changes && !v.members.length)throw new ApiError(409,"Your server is on the way.");
  change(db,v,"waiting");
}

// Called inside the same transaction that publishes an ordinary service task.
export function orderCourse(db:Database,shift:string,character:string,payload:Record<string,unknown>,issue:Issue,
    receive?:(table:string|null)=>ReturnType<typeof visitServer>){
  const party=currentParty(db,shift,character);
  const v=party && party===payload.partyId?read(db,party):undefined;
  if(!v || v.revision!==payload.revision)throw new ApiError(409,"Your table has changed. Check the menu again.");
  if(v.members.length)return orderShared(db,v,character,payload,issue,receive);
  const stage=v.stage;
  // A call during dinner brings the waiter back. It never selects, charges
  // or starts making a drink on the diner's behalf.
  if(payload.course==="refill" && stage==="eating"){
    change(db,v,"refill");
    return {costCents:0};
  }
  if(payload.course==="check" && (stage==="eating" || stage==="refill")){
    // Signal the existing server to return. Keep any check-back or clearing
    // job already in progress, then go straight to payment on that visit.
    return {taskId:requestSettlement(db,v,issue),costCents:0};
  }
  if(payload.course==="finished" && stage==="eating"){
    checkDinnerTime(v);
    finishDinner(db,v);
    return {costCents:0};
  }
  if(payload.skip===true && stage==="refill"){
    change(db,v,"eating");
    return {costCents:0};
  }
  if(payload.skip===true && stage!=="starter" && stage!=="dessert")throw new ApiError(409,"That course can’t be skipped.");
  const again=payload.course==="drink" && ["starter","main","refill","dessert","check"].includes(stage);
  const check=payload.course==="check" && ["drink","starter","main","dessert","check"].includes(stage);
  if(payload.skip!==true && !check && !again && (!["drink","main","starter","dessert"].includes(stage) || payload.course!==stage))
    throw new ApiError(409,"Wait for your current course first.");
  // Recheck at submit. A human server can move away between menu snapshots.
  const waiter=receive?.(v.tableObjectId);
  if(waiter && !waiter.takingOrder)throw new ApiError(409,"Wait for your server to reach the table.");
  if(payload.skip===true){
    change(db,v,stage==="starter"?"main":"check");
    return {costCents:0};
  }
  if(check){
    // The guest can leave without ordering a main. A soup or salad that
    // hasn't been fired must not remain on the check.
    if(stage==="main")for(const line of v.lines)if(line.course==="starter" && !line.delivered && !line.refunded){
      post(db,v,line.priceCents);
      line.refunded=true;
    }
    change(db,v,"waiting");
    return {taskId:issue("server-split-payment",{pauseMs:0}),costCents:0,waiter};
  }
  const item=chooseCourse(v.menu,payload);
  const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(v.partyId)!.guest_voice));
  voice.playerChoice=item;
  // A paid diner is already waiting while the server is taking notes.
  const orderedAt=Date.now();
  const context:Record<string,unknown>={pauseMs:0,quantity:1,orderedAt};
  let activity="server-seat-order";
  if(item.course==="drink"){
    if(again)Object.assign(context,{part:"refill",item:item.slot,drinkId:item.slot});
    else {
      // The waiter just heard the choice in person. Keep the ordinary
      // ticket and its POS processing, without dispatching another greeter.
      if(waiter?.serverSlotId){
        recordGreeting(db,v.partyId,npcServerId(String(waiter.serverSlotId)),String(waiter.serverName));
        context.heardAtTable=true;
      }else if(waiter?.serverCharacterId)recordGreeting(db,v.partyId,String(waiter.serverCharacterId));
      activity="server-contextual-greeting";
      db.prepare("UPDATE party_orders SET drink_id=? WHERE party_id=?").run(item.slot,v.partyId);
    }
  }else if(item.course==="main"){
    const stock=availableMains(db,v.house,shift,true,voice.board)!;
    const left=stock.get(item.slot)??0;
    if(!left)throw new ApiError(409,"The kitchen just sold out of that dish.");
    voice.side=item.sideSlot;
    if(v.size>1){
      reserveMain(stock,item.slot,1,voice.board);
      const others=dinnerTrays(v.partyId,v.size-1,v.menu.filter(i=>i.course==="main").map(i=>i.slot),stock,voice.sides,false,voice.board);
      if(!others)throw new ApiError(409,"There aren’t enough portions for the whole table. You can ask for the check.");
      for(const tray of others)for(const seat of tray.places)seat.index++;
      voice.trays=[{menuId:item.slot,places:[{index:0,side:item.sideSlot}]},...others];
    }
    db.prepare("UPDATE party_orders SET menu_id=?,order_cents=?,price_delta=?,quantity=1 WHERE party_id=?")
      .run(item.slot,item.supplementCents,item.bandCents,v.partyId);
    const course=voice.plan.starter?2:1;
    Object.assign(context,{part:"main",menuId:item.slot,course,courses:course,tomato:false});
    const pending=v.lines.find(l=>l.course==="starter" && !l.delivered && !l.refunded);
    if(pending)context.pairedStarter=pending.slot;
  }else{
    voice.plan[item.course]=item.slot;
    if(item.course==="starter")voice.playerChoices={...voice.playerChoices,starter:item};
    Object.assign(context,{part:item.course,item:item.slot});
  }
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(voice),v.partyId);
  post(db,v,-item.priceCents);
  const resume:Stage=stage==="refill"?"eating":stage;
  v.lines.push({...item,...(again?{resume}:{}),...(waiter?{waiter}:{}),orderedAt,delivered:false});
  change(db,v,"waiting");
  return {taskId:issue(activity,context),costCents:item.priceCents};
}

// True means the ordinary party chain must wait for the diner or their companions.
export function diningHandoff(db:Database,party:string,activity:string,c:Record<string,unknown>,waitingForGroup=false,issue?:Issue){
  const v=read(db,party);
  if(!v || v.stage==="closed" || v.stage==="paid")return false;
  const line=v.lines.at(-1);
  if(v.members.length && (activity==="server-beverage-discovery" || activity==="server-delivery-seat-match")){
    const pending=waitingLines(v);
    const beverage=activity==="server-beverage-discovery";
    const seats=c.drinkSeats as number[]|undefined;
    const selected=beverage?pending.filter(l=>l.course==="drink" &&
      (seats?.length?seats.includes(l.seat!):l.seat===Number(c.refillSeat??0)+1)):
      pending.filter(l=>l.course!=="drink" && (l.course==="main"?l.tray===Number(c.dinnerTray??1):l===pending[0]));
    // The last completed source may have been voided at the well. Its
    // refund already posted, but its place in the course still resolves.
    const first=selected[0]??(beverage && v.stage==="waiting"?v.lines.findLast(l=>l.course==="drink" &&
      l.refunded && (seats?.length?seats.includes(l.seat!):l.seat===Number(c.refillSeat??0)+1)):undefined);
    if(!first)return true;
    for(const l of selected){
      if(c.refused || c.droppedWithoutReplacement || v.members.find(m=>m.seat===l.seat)?.leftAt!=null)refund(db,v,l);
      else {l.delivered=true;l.deliveredAt=Date.now();}
    }
    if(waitingForGroup){
      db.prepare("UPDATE dining_visits SET lines_json=? WHERE party_id=?").run(JSON.stringify(v.lines),v.partyId);
      return true;
    }
    if(waitingLines(v).length && issue){
      fireShared(db,v,issue);
      return true;
    }
    if(v.members.every(m=>m.done) && issue){
      requestSettlement(db,v,issue);
      return true;
    }
    if(first.course==="main"){
      if(!v.lines.some(l=>l.course==="main" && l.delivered)){change(db,v,"check");return true;}
      change(db,v,"eating");
      return false;
    }
    change(db,v,first.course==="drink"?first.resume??afterDrink(v):first.course==="starter"?"main":"check");
    return true;
  }
  if(activity==="host-busser-arrival-dialogue"){
    // A host has reserved the table. Keep an upstairs diner on foot until
    // they have reached the actual chair, including on a reconnect.
    if(v.tableObjectId)db.prepare(`UPDATE shift_presences SET away_from_table=1
      WHERE service_shift_id=? AND character_id=? AND kind='guest' AND left_at IS NULL
        AND EXISTS(SELECT 1 FROM object_instances WHERE id=? AND level>0)`)
      .run(v.shift,v.character,v.tableObjectId);
    change(db,v,"drink");
    return true;
  }
  if(activity==="server-beverage-discovery" && line?.course==="drink"){
    if(c.refused && !line.delivered && !line.refunded){
      post(db,v,line.priceCents);
      line.refunded=true;
    }else if(!line.refunded){
      line.delivered=true;
      line.deliveredAt=Date.now();
    }
    change(db,v,line.resume??afterDrink(v));
    return true;
  }
  if(activity==="server-seat-order" && c.withEntree){
    change(db,v,"main");
    return true;
  }
  if(activity==="server-delivery-seat-match" && c.withEntree){
    const starter=v.lines.find(l=>l.course==="starter" && !l.delivered && !l.refunded);
    if(starter){
      if(c.droppedWithoutReplacement){post(db,v,starter.priceCents);starter.refunded=true;}
      else{starter.delivered=true;starter.deliveredAt=Date.now();}
      change(db,v,v.stage);
    }
    return true;
  }
  if(activity==="server-delivery-seat-match" && line){
    // Only the first dinner tray contains the visitor's paid plate. Companion
    // trays can arrive in any order and must never overwrite its delivery time.
    if(Number(c.dinnerTray??1)===1 && !line.delivered && !line.refunded){
      if(c.droppedWithoutReplacement){
        post(db,v,line.priceCents);
        line.refunded=true;
      }else{
        line.delivered=true;
        line.deliveredAt=Date.now();
      }
      if(waitingForGroup)change(db,v,v.stage);
    }
    if(waitingForGroup)return true;
    if(line.course==="main" && line.refunded && v.size===1){change(db,v,"check");return true;}
    if(line.course==="main"){change(db,v,"eating");return false;}
    change(db,v,line.course==="starter"?"main":"check");
    return true;
  }
  if(activity==="server-dessert-check-read"){
    if(v.stage==="settling")return false;
    const next=v.menu.some(i=>i.course==="dessert")?"dessert":"check";
    // The server can clear the table while a second drink is being mixed.
    if(v.lines.some(l=>l.resume==="eating" && !l.delivered && !l.refunded)){
      for(const glass of waitingLines(v))if(glass.resume==="eating")glass.resume=next;
      if(v.members.length && v.stage==="refill" && issue){fireShared(db,v,issue);return true;}
      change(db,v,"waiting");
    }else change(db,v,next);
    return true;
  }
  if(activity==="server-split-payment")settle(db,v,"paid");
  return false;
}

// Menu orders debit immediately. Settle each prepaid share and the closing
// stage in one write, including when the last server leaves mid-service.
function settle(db:Database,v:Visit,stage:"closed"|"paid"){
  transaction(db,()=>{
    for(const line of v.lines)refund(db,v,line);
    for(const {character} of v.members.length?v.members:[v]){
      const seat=ownVisit(db,v,character);
      if(seat.creditCents)post(db,seat,seat.creditCents);
      if(stage==="paid")rewardVisit(db,seat);
    }
    change(db,v,stage);
  });
}

export function closeVisit(db:Database,party:string){
  const v=read(db,party);
  if(!v || v.stage==="paid" || v.stage==="closed")return;
  settle(db,v,"closed");
}

type Call={party:string;guest:string;table:string;level:number;at:number;answered?:number;by?:string};

// A raised hand is transient. It stays visible to the section until a real
// employee or an available coworker gets within speaking distance.
export class TableCalls {
  private rooms=new Map<string,Map<string,Call>>();
  clear(shift:string){this.rooms.delete(shift)}
  private pending(shift:string,id:string,now:number){
    const calls=this.rooms.get(shift);
    const call=calls?.get(id);
    if(call && now-call.at<120000 && (!call.answered || now-call.answered<12000))return call;
    if(call)calls!.delete(id);
  }
  request(shift:string,id:string,v:ReturnType<typeof visitFor>,payload:Record<string,unknown>,now:number){
    if(!v || v.partyId!==payload.partyId || !v.tableObjectId || ["seating","paid","closed"].includes(v.stage))
      throw new ApiError(409,"Wait until you have a table.");
    const prior=this.pending(shift,id,now);
    const level=payload.level;
    if(level===0){
      this.rooms.get(shift)?.delete(id);
      return {cancelled:true};
    }
    if(level!==1 && level!==2 && level!==3)throw new ApiError(400,"Choose a gesture.");
    if(prior && (prior.answered || prior.level>=level || now-prior.at<2000))return {pending:true};
    if(!this.rooms.has(shift))this.rooms.set(shift,new Map());
    this.rooms.get(shift)!.set(id,{party:v.partyId,guest:id,table:v.tableObjectId,at:now,level});
    return {called:true};
  }
  active(shift:string,now=Date.now()){
    const active=new Map<string,Call>();
    for(const id of this.rooms.get(shift)?.keys()??[]){
      const call=this.pending(shift,id,now);
      if(call && (!call.answered || now-call.answered<4500))active.set(call.party,call);
    }
    return active;
  }
  publish(shift:string,state:Snapshot,at:(slot:string,stop:string)=>boolean){
    const calls=this.rooms.get(shift);
    if(!calls?.size)return;
    const now=state.serverTime;
    for(const id of calls.keys()){
      const call=this.pending(shift,id,now);
      if(!call)continue;
      const guest=state.presences.find(row=>row.characterId===id);
      if(!guest || guest.awayFromTable || !state.parties.some(p=>p.id===call.party)){
        calls.delete(id);
        continue;
      }
      if(!call.answered){
        const server=visitServer(state,call.table,at);
        if(server.serverPresent){
          call.answered=now;
          call.by=String(server.serverName);
        }
      }
      guest.tableCall={level:call.level,at:call.at,...(call.answered?{answered:call.answered,by:call.by}:{})};
    }
  }
}

type Counterpart={id:string;staffing:string;occupantCharacterId?:string;
  npc?:{name:string;roleId:string;activityId:string|null;tableObjectId:string|null;pickup?:string;returnTo?:string;
    applianceId?:string;workSpot?:unknown;visitOrder?:boolean;visitApproach?:{x:number;y:number;elevation?:number}}};

// The same assignment drives both physical movement and the crew scheduler.
// A seated guest gets a server before the order exists.
export function approachVisitors(db:Database,shift:string,slots:Counterpart[],layout?:Snapshot["layout"],calls?:Map<string,Call>){
  const visitors=db.prepare(`SELECT DISTINCT p.id,t.object_id AS desk,h.greeter_id,h.server_id,v.stage,human.id AS player,
      CASE WHEN h.greeter_id IS NULL AND v.stage='drink' THEN
        (SELECT max(completed_at) FROM service_tasks WHERE party_id=p.id AND activity_id='host-busser-arrival-dialogue')
      END seated
    FROM shift_presences s JOIN parties p ON p.service_shift_id=s.service_shift_id AND p.guest_character_id IS NOT NULL
    JOIN dining_visits v ON v.party_id=p.id JOIN party_tables t ON t.party_id=p.id
    LEFT JOIN dining_seats d ON d.party_id=p.id
    LEFT JOIN host_rotation h ON h.party_id=p.id
    LEFT JOIN duty_slots human ON human.service_shift_id=s.service_shift_id AND human.occupant_character_id=COALESCE(h.greeter_id,h.server_id)
    WHERE s.service_shift_id=? AND s.kind='guest' AND s.away_from_table=0 AND s.left_at IS NULL AND p.departed_at IS NULL
      AND coalesce(d.character_id,p.guest_character_id)=s.character_id AND d.left_at IS NULL
      AND v.stage NOT IN ('seating','closed','paid') ORDER BY p.created_at`).all(shift);
  if(!visitors.length)return;
  const points=layout?.interactionPoints as Record<string,{x:number,y:number,elevation?:number}[]>|undefined;
  const servers=slots.filter(s=>s.staffing==="npc" && s.npc?.roleId==="server");
  if(calls?.size)visitors.sort((a,b)=>(calls.get(String(b.id))?.level??0)-(calls.get(String(a.id))?.level??0));
  for(const row of visitors){
    const request=calls?.get(String(row.id));
    // A scheduled employee may be busy elsewhere. Initial greeting relief
    // starts at seating, never while waiting in line. Once greeted the
    // original owner keeps the party unless the guest signals for help.
    const relief=row.seated!=null && Date.now()-Number(row.seated)>=90000 ||
      request && Date.now()-request.at>=[0,60000,20000,4000][request.level]!;
    const table=String(row.desk);
    const target=points?.[table]?.[0];
    // Keep a carrier at the same end of the table as the greeter. The
    // service station and the pass still come first on a pickup route.
    let assigned=false;
    for(const slot of slots){
      const npc=slot.npc;
      if(!npc || npc.tableObjectId!==table || !npc.activityId?.startsWith("server-"))continue;
      if(target)npc.visitApproach=target;
      assigned=true;
    }
    if(assigned || row.player && !relief || !request && !["drink","starter","main","dessert","check","refill"].includes(String(row.stage)))continue;
    const owner=row.greeter_id??row.server_id;
    const idle=(s:Counterpart)=>s.npc && !s.npc.activityId && !s.npc.tableObjectId && !s.npc.applianceId &&
      !s.npc.pickup && !s.npc.returnTo && !s.npc.workSpot;
    const assignedServer=slots.find(s=>s.staffing==="npc" && (s.npc?.roleId==="server" || s.npc?.roleId==="bartender") &&
      npcServerId(s.id)===owner);
    const server=assignedServer && (!relief || idle(assignedServer))?assignedServer:servers.find(idle)
      ??(relief && request?.level===3?slots.find(s=>s.npc?.roleId==="manager" && idle(s)):undefined);
    if(!server || !idle(server))continue;
    const npc=server.npc!;
    npc.tableObjectId=table;
    npc.visitOrder=true;
    if(target)npc.visitApproach=target;
  }
}

export function visitServer(state:Pick<Snapshot,"layout"|"presences"|"dutySlots">,table:string|null,at:(slot:string,stop:string)=>boolean){
  if(!table)return {serverPresent:false,takingOrder:false};
  for(const slot of state.dutySlots){
    const npc=slot.npc as Counterpart["npc"];
    if(npc?.tableObjectId===table && (npc.visitOrder || npc.activityId?.startsWith("server-")) &&
      npc.activityId!=="server-beverage-discovery" && !npc.pickup && !npc.returnTo && at(String(slot.id),table))
      return {serverPresent:true,serverSlotId:slot.id,serverName:npc.name,takingOrder:!!npc.visitOrder};
  }
  // A human in the service area can take the order too, including at a
  // restaurant that turned off NPC coverage.
  const points=state.layout.interactionPoints as Record<string,{x:number,y:number,elevation?:number}[]>|undefined;
  const worker=state.presences.find(p=>p.kind==="employee" && ["server","manager","bartender"].includes(String(p.roleId)) &&
    points?.[table]?.some(point=>near({position_x:p.x,position_y:p.y,elevation:p.elevation},{...point,reach:INTERACTION_RADIUS,label:table},state.layout)));
  return worker?{serverPresent:true,serverCharacterId:worker.characterId,serverName:worker.name,takingOrder:true}:
    {serverPresent:false,takingOrder:false};
}

// Halfway through the regular 60–120 second NPC browsing window. A party's
// clock starts on contact, never during the walk or the preceding course.
export const ORDER_WINDOW_MS=90_000;
type Turn={partyId:string,revision:number,character:string,until:number};
const openCourses=prepareOnce(`SELECT v.party_id,v.revision,t.object_id,coalesce(d.character_id,p.guest_character_id) guest_character_id,
    d.responded,d.done
  FROM parties p JOIN dining_visits v ON v.party_id=p.id JOIN party_tables t ON t.party_id=p.id
  LEFT JOIN dining_seats d ON d.party_id=p.id
  WHERE p.service_shift_id=? AND p.guest_character_id IS NOT NULL AND p.departed_at IS NULL
    AND d.left_at IS NULL AND v.stage IN ('drink','starter','main','dessert','check','refill')`);
export class DiningTurns{
  private shifts=new Map<string,Turn[]>();
  clear(shift:string){this.shifts.delete(shift)}
  sync(db:Database,shift:string,state:Snapshot,at:(slot:string,stop:string)=>boolean){
    const before=new Map(this.shifts.get(shift)?.map(turn=>[turn.character,turn]));
    const turns:Turn[]=[];
    const present=new Set(state.presences.filter(p=>p.kind==="guest" && !p.awayFromTable).map(p=>p.characterId));
    const rows=present.size?openCourses(db).all(shift):[];
    const occupied=new Set(rows.filter(row=>present.has(row.guest_character_id)).map(row=>row.party_id));
    for(const row of rows){
      if(row.done || row.responded || !occupied.has(row.party_id) || !visitServer(state,String(row.object_id),at).takingOrder)continue;
      const character=String(row.guest_character_id);
      const partyId=String(row.party_id),revision=Number(row.revision);
      const prior=before.get(character);
      turns.push(prior?.revision===revision && prior.partyId===partyId?prior:
        {partyId,revision,character,until:state.serverTime+ORDER_WINDOW_MS});
    }
    if(turns.length)this.shifts.set(shift,turns);
    else this.clear(shift);
  }
  deadline(shift:string,party:string,revision:number,character?:string){
    return this.shifts.get(shift)?.find(t=>t.partyId===party && t.revision===revision && (!character || t.character===character))?.until;
  }
  expired(shift:string,now:number){
    return this.shifts.get(shift)?.filter(t=>t.until<=now)??[];
  }
}

// A timeout never spends beyond the wallet or selects a sold-out entrée.
// The ordinary order path still validates stock for the full party.
export function defaultsForVisit(v:NonNullable<ReturnType<typeof visitFor>>){
  const course=v.stage==="refill"?"drink":v.stage;
  const options:Record<string,unknown>[]=v.menu.filter(m=>m.course===course && !v.soldOut.includes(m.id) &&
    !(course==="drink" && barRecipe(m.id)?.alcoholic) &&
    m.priceCents<=v.balance).sort((a,b)=>a.priceCents-b.priceCents)
    .map(m=>({course,id:m.id}));
  if(v.stage==="starter" || v.stage==="refill")options.push({skip:true});
  if(["drink","check","main","dessert"].includes(v.stage))options.push({course:"check"});
  return options;
}

export function closeVisits(db:Database,shift:string){
  const active=db.prepare("SELECT p.id FROM parties p JOIN dining_visits v ON p.id=v.party_id WHERE p.service_shift_id=? AND v.stage NOT IN ('paid','closed')").all(shift);
  for(const p of active)closeVisit(db,String(p.id));
}
