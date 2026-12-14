import {type Database,ApiError} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {newId} from "./database.js";
import {availableMains} from "./protein-stock.js";
import {chooseCourse,visitMenu,type VisitChoice,type VisitItem} from "./visit-menu.js";
import {dinnerTrays} from "./table-conversation.js";

type Line=VisitChoice & {resume?:Stage,orderedAt:number,delivered:boolean,deliveredAt?:number,refunded?:boolean};
type Stage="seating"|"drink"|"starter"|"main"|"dessert"|"waiting"|"eating"|"check"|"paid"|"closed";
type Visit={partyId:string,house:string,shift:string,character:string,size:number,stage:Stage,
  menu:VisitItem[],lines:Line[],revision:number,tableObjectId:string|null,tableLabel:string,admittedAt:number};
type Issue=(activity:string,context:Record<string,unknown>)=>string;

// Only the diner gets this copy of the menu and the running check. Kitchen
// work still uses the ordinary chain, shift clock, stock, burners and staff.
export function beginVisit(db:Database,reg:ContentRegistry,house:string,party:string){
  const menu=visitMenu(db,house,reg);
  db.prepare("INSERT INTO dining_visits(party_id,stage,menu_json) VALUES(?,'seating',?)").run(party,JSON.stringify(menu));
  const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(party)!.guest_voice));
  delete voice.trays;
  voice.bulk=false;
  voice.plan={starter:"",refill:"",dessert:"",after:"",pair:false,
    starters:menu.filter(i=>i.course==="starter").map(i=>i.slot),desserts:menu.filter(i=>i.course==="dessert").map(i=>i.slot)};
  // A diner reading the menu hasn't reserved a random steak yet.
  db.prepare("UPDATE party_orders SET guest_voice=?,quantity=0,bulk=0,order_cents=0 WHERE party_id=?").run(JSON.stringify(voice),party);
}

function read(db:Database,party:string):Visit|undefined{
  const row=db.prepare(`SELECT v.*,p.guest_character_id,p.table_label,p.size,p.service_shift_id,p.created_at,t.object_id,s.restaurant_id
    FROM dining_visits v JOIN parties p ON v.party_id=p.id JOIN service_shifts s ON s.id=p.service_shift_id
    LEFT JOIN party_tables t ON t.party_id=p.id WHERE v.party_id=?`).get(party);
  if(!row)return;
  return {partyId:party,shift:String(row.service_shift_id),house:String(row.restaurant_id),character:String(row.guest_character_id),
    size:Number(row.size),stage:row.stage as Stage,menu:JSON.parse(String(row.menu_json)),lines:JSON.parse(String(row.lines_json)),
    revision:Number(row.revision),tableObjectId:row.object_id?String(row.object_id):null,tableLabel:String(row.table_label),admittedAt:Number(row.created_at)};
}
function change(db:Database,v:Visit,stage:Stage){
  db.prepare("UPDATE dining_visits SET stage=?,lines_json=?,revision=revision+1 WHERE party_id=?")
    .run(stage,JSON.stringify(v.lines),v.partyId);
  if(["drink","starter","main","dessert","check"].includes(stage))
    db.prepare("UPDATE parties SET service_phase='reading-menu',state='dining' WHERE id=?").run(v.partyId);
}

export function visitFor(db:Database,shift:string,character:string){
  const id=db.prepare(`SELECT p.id FROM parties p JOIN dining_visits v ON p.id=v.party_id
    WHERE p.service_shift_id=? AND p.guest_character_id=? ORDER BY p.rowid DESC LIMIT 1`).get(shift,character);
  if(!id)return;
  const v=read(db,String(id.id))!;
  const {house,lines,stage,menu,partyId,revision,tableLabel,tableObjectId,admittedAt,size}=v;
  const stock=stage==="main"?availableMains(db,house,shift,true):null;
  const soldOut=stock?menu.filter(i=>i.course==="main" && !(stock.get(i.slot)??0)).map(i=>i.id):[];
  const clear=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND state='dining' AND activity_id='server-dessert-check-read'").get(partyId);
  const served=lines.find(l=>l.course==="main")?.deliveredAt;
  return {stage,menu,lines,revision,soldOut,partyId,tableLabel,tableObjectId,admittedAt,size,
    canFinish:stage==="eating" && !!clear && !!served && Date.now()-served>=360_000,
    balance:Number(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(character)!.cash_cents),
    total:lines.reduce((n,l)=>n+(l.refunded?0:l.priceCents),0)};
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

// Called inside the same transaction that publishes an ordinary service task.
export function orderCourse(db:Database,shift:string,character:string,payload:Record<string,unknown>,issue:Issue){
  const party=db.prepare(`SELECT id FROM parties WHERE id=? AND service_shift_id=? AND guest_character_id=?
    AND departed_at IS NULL AND state<>'walked-out'`).get(String(payload.partyId),shift,character);
  const v=party && read(db,String(party.id));
  if(!v || v.revision!==payload.revision)throw new ApiError(409,"Your table has changed. Check the menu again.");
  const stage=v.stage;
  if(payload.course==="finished" && stage==="eating"){
    const last=v.lines.find(l=>l.course==="main");
    if(!last?.deliveredAt || Date.now()-last.deliveredAt<360_000)throw new ApiError(409,"Give everyone time to eat.");
    // Finish the dining pause only. The server still visits and clears the plates.
    const now=Date.now();
    const advanced=db.prepare(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),created_at=?,updated_at=?
      WHERE party_id=? AND state='dining' AND activity_id='server-dessert-check-read'`).run(now,now,now,v.partyId);
    if(!advanced.changes)throw new ApiError(409,"Your server is on the way.");
    change(db,v,"waiting");
    return {costCents:0};
  }
  if(payload.skip===true){
    if(stage!=="starter" && stage!=="dessert")throw new ApiError(409,"That course can’t be skipped.");
    change(db,v,stage==="starter"?"main":"check");
    return {costCents:0};
  }
  if(payload.course==="check" && (stage==="check" || stage==="dessert" || stage==="main")){
    change(db,v,"waiting");
    return {taskId:issue("server-split-payment",{pauseMs:0}),costCents:0};
  }
  const again=payload.course==="drink" && ["starter","main","eating","dessert","check"].includes(stage);
  if(!again && (!(["drink","main","starter","dessert"] as string[]).includes(stage) || payload.course!==stage))
    throw new ApiError(409,"Wait for your current course first.");
  const item=chooseCourse(v.menu,payload);
  const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(v.partyId)!.guest_voice));
  voice.playerChoice=item;
  const context:Record<string,unknown>={pauseMs:0,quantity:1};
  let activity="server-seat-order";
  if(item.course==="drink"){
    if(again)Object.assign(context,{part:"refill",item:item.slot,drinkId:item.slot});
    else {
      activity="server-contextual-greeting";
      db.prepare("UPDATE party_orders SET drink_id=? WHERE party_id=?").run(item.slot,v.partyId);
    }
  }else if(item.course==="main"){
    const stock=availableMains(db,v.house,shift,true)!;
    const left=stock.get(item.slot)??0;
    if(!left)throw new ApiError(409,"The kitchen just sold out of that dish.");
    voice.side=item.sideSlot;
    if(v.size>1){
      stock.set(item.slot,left-1);
      const others=dinnerTrays(v.partyId,v.size-1,v.menu.filter(i=>i.course==="main").map(i=>i.slot),stock,voice.sides);
      if(!others)throw new ApiError(409,"There aren’t enough portions for the whole table. You can ask for the check.");
      for(const tray of others)for(const seat of tray.places)seat.index++;
      voice.trays=[{menuId:item.slot,places:[{index:0,side:item.sideSlot}]},...others];
    }
    db.prepare("UPDATE party_orders SET menu_id=?,order_cents=?,price_delta=?,quantity=1 WHERE party_id=?")
      .run(item.slot,item.supplementCents,item.bandCents,v.partyId);
    const course=voice.plan.starter?2:1;
    Object.assign(context,{part:"main",menuId:item.slot,course,courses:course,tomato:false});
  }else{
    voice.plan[item.course]=item.slot;
    Object.assign(context,{part:item.course,item:item.slot});
  }
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(voice),v.partyId);
  post(db,v,-item.priceCents);
  v.lines.push({...item,...(again?{resume:stage}:{}),orderedAt:Date.now(),delivered:false});
  change(db,v,"waiting");
  return {taskId:issue(activity,context),costCents:item.priceCents};
}

// True means the ordinary party chain must wait for the diner or their companions.
export function diningHandoff(db:Database,party:string,activity:string,c:Record<string,unknown>,waitingForGroup=false){
  const v=read(db,party);
  if(!v || v.stage==="closed")return false;
  const line=v.lines.at(-1);
  if(activity==="host-busser-arrival-dialogue"){
    change(db,v,"drink");
    return true;
  }
  if(activity==="server-beverage-discovery" && line?.course==="drink"){
    line.delivered=true;
    line.deliveredAt=Date.now();
    change(db,v,line.resume??afterDrink(v));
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
    const next=v.menu.some(i=>i.course==="dessert")?"dessert":"check";
    // The server can clear the table while a second drink is being mixed.
    if(line?.resume==="eating" && !line.delivered){
      line.resume=next;
      change(db,v,"waiting");
    }else change(db,v,next);
    return true;
  }
  if(activity==="server-split-payment")change(db,v,"paid");
  return false;
}

export function closeVisit(db:Database,party:string){
  const v=read(db,party);
  if(!v || v.stage==="paid" || v.stage==="closed")return;
  for(const line of v.lines)if(!line.delivered && !line.refunded){
    post(db,v,line.priceCents);
    line.refunded=true;
  }
  change(db,v,"closed");
}

export function closeVisits(db:Database,shift:string){
  const active=db.prepare("SELECT p.id FROM parties p JOIN dining_visits v ON p.id=v.party_id WHERE p.service_shift_id=? AND v.stage NOT IN ('paid','closed')").all(shift);
  for(const p of active)closeVisit(db,String(p.id));
}
