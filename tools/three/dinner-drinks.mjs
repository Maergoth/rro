// Optional instrumentation of the existing offline dinner replay. No writes to
// a player's save. The guest uses ordinary admission, menu choices and bills.
import {randomUUID} from "node:crypto";
import {signup} from "../../dist/server/auth.js";
import {adultSeat,barSnapshot} from "../../dist/server/bar-service.js";
import {barRecipe} from "../../dist/server/bar-stock.js";
import {defaultsForVisit,visitFor} from "../../dist/server/dining-visit.js";
import {restaurantMenu} from "../../dist/server/menu.js";

const median=n=>n.length?n.sort((a,b)=>a-b)[Math.floor(n.length/2)]:null;
const sec=(end,start)=>end && start?Math.round((end-start)/1000):null;
export function drinkProbe(db,reg,live,shift,house){
  const blocked=new Set(),visitor={};
  const {account}=signup(db,reg,{username:"Probe",displayName:"Probe",email:"diner@test.invalid",password:randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id<>? AND is_npc=1 AND region_id=(
      SELECT region_id FROM restaurants WHERE id=?) ORDER BY id LIMIT 1`)
    .run(randomUUID(),account.characterId,Date.now(),house,house);
  let party,done=false,stage,lastCall=0;
  const sample=elapsed=>{
    if(elapsed>0 && elapsed%30000===0){
      for(const row of barSnapshot(db,shift,house,Date.now()).orders)if(row.shortage)blocked.add(row.id);
    }
    if(elapsed<20*60000 || done)return;
    if(!party){
      party=live.join(account,shift,{kind:"guest",partySize:1}).partyId;
      visitor.arrivedAt=Date.now();
    }
    const v=visitFor(db,shift,account.characterId);
    if(!v || v.stage==="paid" || v.stage==="closed"){
      visitor.leaveSec=sec(Date.now(),visitor.arrivedAt);
      done=true;
      return;
    }
    if(elapsed%30000===0)live.heartbeat(account,shift);
    if(!["drink","starter","main","dessert","refill","check"].includes(v.stage))return;
    if(stage!==v.revision){stage=v.revision;lastCall=Date.now();}
    const order=live.view(live.snapshot(shift),account.characterId).visit;
    visitor.table=order?.tableLabel;
    if(!order?.takingOrder){
      if(Date.now()-lastCall>=90000){
        live.handleCommand(account,{id:randomUUID(),shiftId:shift,type:"guest.call",payload:{partyId:party,level:2}});
        lastCall=Date.now();
        visitor.signals=(visitor.signals??0)+1;
      }
      return;
    }
    const options=defaultsForVisit(v);
    // Prefer an available mixed soft drink to exercise both sides of the well.
    const choice=v.stage==="drink"?options.find(o=>o.id && barRecipe(o.id))??options[0]:options[0];
    live.handleCommand(account,{id:randomUUID(),shiftId:shift,type:"guest.course",payload:{partyId:party,revision:v.revision,...choice}});
  };
  const report=()=>{
    const rows=db.prepare(`SELECT party_id,seat,ordered_at,mixed_at,served_at,status,recipe->>'alcoholic' alcohol,
      recipe->>'label' label FROM bar_glasses WHERE shift_id=? ORDER BY ordered_at,rowid`).all(shift);
    const served=rows.filter(r=>r.served_at);
    const groups=db.prepare(`SELECT p.id,p.size,EXISTS(SELECT 1 FROM order_refusals f WHERE f.party_id=p.id) refund
      FROM parties p WHERE p.service_shift_id=? AND p.party_kind='npc'`).all(shift);
    let eligible=0,mixedAge=0;
    for(const group of groups){
      const adults=Array.from({length:group.size},(_,i)=>adultSeat(group.id,i+1)).filter(Boolean).length;
      eligible+=adults;
      if(adults<group.size)mixedAge++;
    }
    const menu=restaurantMenu(db,house);
    // Count actual seat handoffs, including the fountain. A bar source
    // closes with its tray, so never count it a second time as a delivery.
    const glasses=new Map(),handoffs=db.prepare(`SELECT t.party_id,p.size,t.context_json FROM service_tasks t
      JOIN parties p ON p.id=t.party_id WHERE t.service_shift_id=? AND p.party_kind='npc'
      AND t.activity_id='server-delivery-seat-match' AND t.state='completed'
      AND (t.context_json->>'drinkOnly'=1 OR t.context_json->>'includeDrink'=1)`).all(shift);
    for(const r of handoffs){
      const c=JSON.parse(r.context_json);
      if(c.spilled || c.refused || c.droppedWithoutReplacement)continue;
      const seats=c.drinkSeats??(c.refillSeat!=null?[c.refillSeat+1]:Array.from({length:r.size},(_,i)=>i+1));
      for(const seat of seats){
        const key=r.party_id+"/"+seat;
        glasses.set(key,1+(glasses.get(key)??0));
      }
    }
    const orders=party?JSON.parse(db.prepare("SELECT lines_json FROM dining_visits WHERE party_id=?").get(party).lines_json):[];
    const first=orders.find(l=>l.course==="drink"),pour=rows.find(r=>r.party_id===party);
    return {menu:menu.drinks.map(slot=>menu.variations?.[slot]??slot),npcParties:groups.length,mixedAge,eligible,
      npcSeats:groups.reduce((n,g)=>n+g.size,0),refundParties:groups.filter(g=>g.refund).length,
      orders:rows.length,blocked:blocked.size,void:rows.filter(r=>r.status==="void").length,served:served.length,
      alcoholic:served.filter(r=>r.alcohol).length,npcServedSeats:glasses.size,repeatSeats:[...glasses.values()].filter(n=>n>=2).length,
      medianToMixSec:median(served.map(r=>sec(r.mixed_at,r.ordered_at))),
      medianToGuestSec:median(served.map(r=>sec(r.served_at,r.mixed_at))),
      visitor:{table:visitor.table,drink:first?.label,signals:visitor.signals??0,waiterSec:sec(first?.orderedAt,visitor.arrivedAt),toMixSec:sec(pour?.mixed_at,first?.orderedAt),
        toGuestSec:sec(first?.deliveredAt,pour?.mixed_at),leaveSec:visitor.leaveSec,
        items:orders.length,delivered:orders.filter(l=>l.delivered).length,refunded:orders.filter(l=>l.refunded).length}};
  };
  return {sample,report,leave:()=>{if(party && !done)live.leave(account,shift);}};
}
