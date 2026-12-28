import {randomInt} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {pendingOrder} from "./reorders.js";
import {menuPrice,recipeItem,type Board} from "./menu-board.js";
import {availableMains} from "./protein-stock.js";
import {checkCents,refreshPayment} from "./pos-checks.js";
import {transaction} from "./database.js";
import {returnSetting} from "./dishware.js";
import {addCovers} from "./cleanup.js";
import {canUsePos} from "./pos.js";
import type {ContentRegistry} from "./content.js";
import {trayContents} from "./service-pass.js";

export function requestInfo(partyId:string,row:Record<string,unknown>){
  return {partyId,tableLabel:row.table_label,kind:row.kind,seat:row.seat,dish:row.dish,creditCents:row.credit_cents};
}

function canReplace(db:Database,restaurant:string,shift:string,menuId:string,board?:Board){
  return (availableMains(db,restaurant,shift,true,board)?.get(menuId)??0)>0;
}

// The person who spoke to the diner owns the follow-up, even across a
// disconnect. Never generate a complaint about an undelivered or cleared item.
export function checkInPlate(db:Database,shift:string,party:string,away=new Set<number>()){
  const row=db.prepare(`SELECT p.table_label,p.satisfaction,p.size,s.restaurant_id,t.id,t.context_json
    FROM parties p JOIN service_shifts s ON p.service_shift_id=s.id JOIN service_tasks t ON t.party_id=p.id
    WHERE p.id=? AND s.id=? AND p.party_kind='npc' AND p.special_guest!='friend' AND p.unbussed_covers>0
    AND p.departed_at IS NULL AND t.activity_id='server-delivery-seat-match' AND t.state='completed'
    AND NOT EXISTS(SELECT 1 FROM service_tasks a WHERE a.party_id=p.id AND a.activity_id='server-split-payment')
    AND NOT COALESCE(json_extract(t.context_json,'$.drinkOnly'),0)
    AND json_extract(t.context_json,'$.guestChallenge') IS NULL
    ORDER BY t.completed_at DESC,t.rowid DESC LIMIT 1`).get(party,shift);
  if(!row || pendingOrder(db,party))return;
  const c=JSON.parse(String(row.context_json));
  if(c.recook || c.spilled || c.sentBack || c.extra || c.tomato || c.reorderStage || c.unavailablePlates)return;
  const dish=recipeItem(c.menuId,c.board);
  if(!dish || dish.kind!=="main")return;
  const expectations=new Map(db.prepare("SELECT seat,standards FROM guest_standards WHERE party_id=?")
    .all(party).map(r=>[Number(r.seat),Number(r.standards)]));
  const diners=Array.from({length:Math.min(Number(row.size),Number(c.quantity??1))},(_,i)=>{
    const seat=Number(c.seatPlan?.targets?.[i]??i+1);
    const finish=c.cookFinishes?.[i];
    const missed=finish==="overdone" || finish==="underdone";
    return {seat,finish,missed,standards:expectations.get(seat)??50,plate:i+1};
  }).filter(d=>!away.has(d.seat-1) && !c.returnedIndices?.includes(d.plate));
  const diner=diners.sort((a,b)=>Number(b.missed)-Number(a.missed) || b.standards-a.standards)[0];
  if(!diner)return;
  return {row,c,dish,...diner};
}

export function requestAtTable(db:Database,shift:string,party:string,worker:string,roll=randomInt(100),preferred?:number,
    served=checkInPlate(db,shift,party)){
  if(!served)return;
  const {row,c,dish,seat,standards,missed}=served;
  const issues=Number(c.lampLoss??0)+Number(c.freshnessLoss??0)+Number(c.mealWaitPenalty??0)+Math.max(0,75-Number(row.satisfaction));
  const chance=Math.min(80,4+Math.floor(standards/10)+2*issues);
  if(!missed && roll>=chance)return;
  const wantsRemake=missed || (preferred??(standards>=80 && !issues?1:randomInt(2)))===0;
  const kind=wantsRemake && canReplace(db,String(row.restaurant_id),shift,c.menuId,c.board)?"remake":"credit";
  // The house main is part of the regional cover. Limit a comp to one
  // diner's share when the menu has no separately priced main.
  const check=checkCents(db,party);
  const price=menuPrice(c.menuId,c.board)+Number(c.modifierCents??0);
  const share=Math.floor(check/Number(row.size));
  const credit=Math.min(share,price || share);
  if(!credit)return;
  db.prepare(`INSERT INTO checkin_requests(party_id,worker,delivery_id,seat,dish,kind,credit_cents)
    VALUES(?,?,?,?,?,?,?)`).run(party,worker,row.id!,seat,dish.label,kind,credit);
  return requestInfo(party,{table_label:row.table_label,seat,dish:dish.label,kind,credit_cents:credit});
}

type Staff={character_id:string,service_shift_id:string};

// Restrict the pass to real place settings that are still in service. This
// is read only when someone opens Recook or confirms a specific plate.
function platesAtTable(db:Database,shift:string,party?:string){
  const rows=db.prepare(`SELECT p.id,p.table_label,s.id AS delivery,s.context_json,d.setting_id
    FROM shift_dishware d JOIN parties p ON p.id=d.party_id
    JOIN service_tasks s ON s.id=substr(d.setting_id,1,instr(d.setting_id,'/')-1) AND s.party_id=p.id
    WHERE d.shift_id=? AND d.location='table' AND d.setting_id IS NOT NULL AND p.departed_at IS NULL
      AND p.unbussed_covers>0 AND p.state NOT IN ('departed','walked-out') AND s.state='completed'
      AND s.activity_id='server-delivery-seat-match' ${party?"AND p.id=?":""}
      AND NOT EXISTS(SELECT 1 FROM checkin_requests q WHERE q.party_id=p.id AND q.delivery_id=s.id)
      AND NOT EXISTS(SELECT 1 FROM service_tasks t WHERE t.party_id=p.id AND
        (t.activity_id='server-split-payment' OR (t.state IN ('open','claimed') AND t.context_json->>'reorderStage' IS NOT NULL)))
    GROUP BY d.setting_id ORDER BY p.table_label,s.completed_at DESC`).all(shift,...(party?[party]:[]));
  return rows.flatMap(row=>{
    const context=JSON.parse(String(row.context_json));
    if(context.recook || context.drinkOnly || context.guestChallenge || context.spilled || context.practice)return [];
    const plate=Number(String(row.setting_id).split("/")[1]);
    if(!plate || context.returnedIndices?.includes(plate))return [];
    const meal=trayContents(context).meals[plate-1];
    if(!meal)return [];
    const dish=recipeItem(meal.slot,context.board);
    const seat=Number(context.seatPlan?.targets?.[plate-1]??plate);
    const side=context.seatPlan?.sides?.[plate-1] || (plate===2?context.secondSide:null) || context.orderSide || "";
    return [{partyId:String(row.id),table:String(row.table_label),deliveryId:String(row.delivery),
      seat,plate,label:dish?.label??meal.id,side,meal,context}];
  });
}

export function passRecooks(db:Database,shift:string,restaurant:string,payload:Record<string,unknown>,refire:(c:Record<string,unknown>)=>void){
  if(payload.deliveryId===undefined){
    return {passId:payload.objectId,recookChoices:platesAtTable(db,shift).map(({meal,context,...row})=>row)};
  }
  return transaction(db,()=>{
    const party=String(payload.partyId??"");
    if(!party || !["spill","quality"].includes(String(payload.reason)))throw new ApiError(400,"Choose a table and a reason.");
    const row=platesAtTable(db,shift,party).find(r=>r.deliveryId===payload.deliveryId && r.seat===payload.seat && r.plate===payload.plate);
    if(!row)throw new ApiError(409,"This plate was cleared or already has a replacement.");
    const {context:c,meal,plate,seat,deliveryId}=row;
    if(meal.course==="main" && !canReplace(db,restaurant,shift,c.menuId,c.board))
      throw new ApiError(409,"Sold out. Offer a substitution or remove the item from the bill.");
    if(!returnSetting(db,shift,party,deliveryId,plate))throw new ApiError(409,"This plate has been cleared.");
    db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers-1 WHERE id=?").run(party);
    addCovers(db,shift,1);
    db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.returnedIndices',json(?),
      '$.returnReasons.'||?,?) WHERE id=?`).run(JSON.stringify([...(c.returnedIndices??[]),plate]),String(plate),String(payload.reason),deliveryId);
    refire({...c,requestSeat:seat,requestPlate:plate,orderSide:row.side,servingDetails:meal});
    return {resolved:"recook",message:row.table+" · Seat "+seat+" · "+row.label+" sent for recook. No extra charge."};
  });
}
export function resolveRequest(db:Database,registry:ContentRegistry,layout:Record<string,unknown>,worker:Staff,
    payload:Record<string,unknown>,at:number,refire:(context:Record<string,unknown>)=>void){
  return transaction(db,()=>{
    const party=String(payload.partyId??""),shift=worker.service_shift_id;
    const row=db.prepare(`SELECT q.*,p.table_label,p.unbussed_covers,t.context_json,s.restaurant_id FROM checkin_requests q
      JOIN parties p ON p.id=q.party_id JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN service_tasks t ON t.id=q.delivery_id
      WHERE p.id=? AND s.id=? AND q.resolved_at IS NULL AND p.departed_at IS NULL
      AND p.state NOT IN ('departed','walked-out') AND NOT EXISTS(SELECT 1 FROM restaurant_reviews WHERE party_id=p.id)`).get(party,shift);
    if(!row)throw new ApiError(409,"The request is no longer open.");
    if(row.worker!==worker.character_id)throw new ApiError(403,"The employee who checked in must handle this request.");
    if(!canUsePos(layout,registry,worker,payload.objectId))throw new ApiError(409,"Use a service terminal.");
    const c=JSON.parse(String(row.context_json));
    if(row.kind==="remake"){
      if(!canReplace(db,String(row.restaurant_id),shift,c.menuId,c.board)){
        db.prepare("UPDATE checkin_requests SET kind='credit' WHERE party_id=?").run(party);
        return {partyId:party,message:"Sold out. Remove the dish from the bill instead."};
      }
      if(pendingOrder(db,party))throw new ApiError(409,"Finish the extra order before sending a remake.");
      const index=Math.max(0,c.seatPlan?.targets?.indexOf(row.seat)??0);
      const plate=index+1;
      if(Number(row.unbussed_covers)>0 && returnSetting(db,shift,party,String(row.delivery_id),plate)){
        db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers-1 WHERE id=?").run(party);
        addCovers(db,shift,1);
      }
      db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.returnedIndices',json(?))
        WHERE id=?`).run(JSON.stringify([...(c.returnedIndices??[]),plate]),row.delivery_id!);
      refire({...c,requestSeat:row.seat,requestPlate:plate,orderSide:c.seatPlan?.sides?.[index]||(index===1 && c.secondSide)||c.orderSide});
    }
    db.prepare("UPDATE checkin_requests SET resolved_at=? WHERE party_id=?").run(at,party);
    if(row.kind==="credit")refreshPayment(db,party);
    return {partyId:party,resolved:row.kind,message:row.kind==="remake"?"Replacement sent to the kitchen.":"Dish removed from the bill."};
  });
}

export function missedRequest(db:Database,party:string,now:number){
  const request=db.prepare("SELECT * FROM checkin_requests WHERE party_id=? AND resolved_at IS NULL").get(party);
  if(!request)return;
  const result=db.prepare(`INSERT OR IGNORE INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    SELECT ?,service_shift_id,id,'service',-12,'Asked for help but nobody followed up',? FROM parties WHERE id=?`)
    .run("missed-checkin:"+party,now,party);
  if(result.changes)db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-12) WHERE id=?").run(party);
}
