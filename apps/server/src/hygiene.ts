import {prepareOnce} from "./statements.js";
import type {ContentRegistry} from "./content.js";
import {atRestroomSink,handsBusy,near} from "./floor-work.js";
import {dishPitModel} from "./dish-machine.js";
import {outOfSoap,useBasin} from "./sanitation.js";
import type {Protein} from "./protein-cuts.js";
import {ApiError,type Database} from "./types.js";

// Game pacing. A worker staying on dishes can finish the whole backlog
// before washing. Only a switch to handling a guest order creates a risk.
export const CLEAN_MS=20*60_000, WASH_MS=5_000;
export const illnessComplaint="A guest felt sick after the meal.";
const beverage="server-beverage-discovery",tray="server-delivery-seat-match";
// Handling raw portions is dirty work. The risk is carrying that soil on
// to other ingredients or ready food, not turning the cut with a utensil.
const contact=new Set(["cook-knife-prep","chef-plate-inspection",beverage,tray]);
const WASH_WARNING=80;

export function illnessRisk(soil:number){
  return .05*Math.max(0,Math.min(1,(soil-50)/50));
}

export function clockInHands(db:Database,shift:string,worker:string,at:number){
  db.prepare("INSERT OR IGNORE INTO shift_hygiene(shift_id,worker,clean_at) VALUES(?,?,?)").run(shift,worker,at);
}

const workerHygiene=prepareOnce("SELECT * FROM shift_hygiene WHERE shift_id=? AND worker=?");
const stopWash=prepareOnce("UPDATE shift_hygiene SET washing_until=0 WHERE shift_id=? AND worker=? AND washing_until>?");

// A completed wash is a timestamp. No polling writes, personal countdown
// thread or client-side 'done' message. A late snapshot cannot extend it.
function condition(db:Database,shift:string,worker:string,at:number,clockIn=false){
  const row=workerHygiene(db).get(shift,worker);
  if(!row && clockIn)clockInHands(db,shift,worker,at);
  const until=Number(row?.washing_until??0);
  const washed=until>0 && at>=until;
  // A prep wash keeps the full clean interval from opening.
  const cleanAt=Math.max(washed?until:0,Number(row?.clean_at??at));
  const accumulated=washed?0:Number(row?.soil??0);
  const elapsed=Math.floor(Math.max(0,at-cleanAt)*WASH_WARNING/CLEAN_MS);
  const soil=Math.min(100,accumulated+elapsed);
  const reason=soil<WASH_WARNING?"":accumulated?String(row?.reason):"Time since last wash";
  return {soil,dirty:soil>=WASH_WARNING,reason,washingUntil:until>at?until:0};
}

export function hands(db:Database,shift:string,worker:string,at:number,clockIn=false){
  const {dirty,reason,washingUntil}=condition(db,shift,worker,at,clockIn);
  return {dirty,reason,washingUntil};
}

export function interruptWash(db:Database,shift:string,worker:string,at:number){
  stopWash(db)
    .run(shift,worker,at);
}

export function dirtyHands(db:Database,shift:string,worker:string,reason:string,at:number,amount=100){
  db.prepare(`INSERT INTO shift_hygiene(shift_id,worker,clean_at,reason,soil) VALUES(?,?,?,?,?)
    ON CONFLICT(shift_id,worker) DO UPDATE SET
      reason=CASE WHEN washing_until>0 AND washing_until<=? OR soil<80 OR excluded.soil=100 THEN excluded.reason ELSE reason END,
      soil=MIN(100,excluded.soil+CASE WHEN washing_until>0 AND washing_until<=? THEN 0 ELSE soil END),
      clean_at=CASE WHEN washing_until<=? THEN MAX(clean_at,washing_until) ELSE clean_at END,
      washing_until=0`).run(shift,worker,at,reason,amount,at,at,at);
}

// The protein drawer also carries vegetables, cheese and breakfast portions.
// Use the same contact for cutting a pack and selecting its portion at the grill.
export function handlePortion(db:Database,shift:string,worker:string,cut:Protein,at:number){
  switch(cut){
    case "portobello":case "cauliflower":case "tofu":case "bean":case "vegetables":case "eggplant":
      return dirtyHands(db,shift,worker,"Produce prep",at,12);
    case "halloumi":case "griddle":
      return dirtyHands(db,shift,worker,"Food handling",at,12);
    case "egg":return dirtyHands(db,shift,worker,"Raw eggs",at);
    case "tuna":case "salmon":case "swordfish":case "trout":case "fish":
    case "shrimp":case "scallops":case "lobster":
      return dirtyHands(db,shift,worker,"Raw seafood",at);
    default:return dirtyHands(db,shift,worker,"Raw meat",at);
  }
}

export function beginWash(db:Database,shift:string,worker:string,at:number){
  // Preserve the last completed wash if a preventive rinse is interrupted.
  db.prepare(`UPDATE shift_hygiene SET clean_at=MAX(clean_at,washing_until),
    reason=CASE WHEN washing_until>0 THEN '' ELSE reason END,
    soil=CASE WHEN washing_until>0 THEN 0 ELSE soil END,
    washing_until=? WHERE shift_id=? AND worker=? AND washing_until<=?`).run(at+WASH_MS,shift,worker,at);
}

export function washHands(db:Database,reg:ContentRegistry,worker:any,layout:any,at:number,offer:Parameters<typeof useBasin>[2]){
  if(worker.kind!=="employee")throw new ApiError(403,"Staff only.");
  const {character_id:id,service_shift_id:shift}=worker;
  const pit=layout.objects.some((o:any)=>{
    if(!dishPitModel(o.definitionId) && o.definitionId!=="three-comp-sink")return false;
    const def=o.width && o.height?o:reg.furnitureById.get(o.definitionId);
    const turn=o.rotation%180!==0;
    const w=(turn?def?.height:def?.width)??1,h=(turn?def?.width:def?.height)??1;
    return near(worker,{x:o.x+w/2,y:o.y+h/2,level:o.level??0,reach:Math.max(w,h)/2+1.85,label:"Dish",objectId:o.id},layout);
  });
  if(!pit && !atRestroomSink(worker,layout))
    throw new ApiError(409,"Walk to the dish station or restroom sink.");
  const status=hands(db,shift,id,at);
  if(status.washingUntil)return status;
  const house=pit?"":String(db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)?.restaurant_id);
  if(house && outOfSoap(db,house))
    throw new ApiError(409,"No soap. Refill the dispensers or use the dish station.");
  if(handsBusy(db,shift,id))
    throw new ApiError(409,"Finish or release your ticket first.");
  if(db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shift,id))
    throw new ApiError(409,"Return your cleaning tool first.");
  if(house)useBasin(db,house,offer);
  beginWash(db,shift,id,at);
  return {...status,washingUntil:at+WASH_MS};
}

type Work={party_id?:string;activity_id:string;service_shift_id:string};
function orderKey(task:Pick<Work,"activity_id">,c:Record<string,unknown>){
  if(c.drinkOnly || task.activity_id===beverage)return "drink";
  return c.reorderStage?"extra-"+String(c.calledAt):"course-"+String(c.course??1)+(c.dinnerTray?"-"+String(c.dinnerTray):"");
}

// Like freshness and heat, any contamination travels with the physical batch.
export function exchangeExposure(db:Database,from:string,a:Record<string,unknown>,to:string,b:Record<string,unknown>){
  const left=orderKey({activity_id:tray},a),right=orderKey({activity_id:tray},b);
  const take=db.prepare("DELETE FROM exposed_orders WHERE party_id=? AND course=? RETURNING soil");
  const first=take.get(from,left),second=take.get(to,right);
  const store=db.prepare("INSERT INTO exposed_orders(party_id,course,soil) VALUES(?,?,?)");
  if(first)store.run(to,right,first.soil!);
  if(second)store.run(from,left,second.soil!);
}

// Keep the worst contact across handoffs. Only food actually served
// contributes to the party's single departure check.
export function handleFood(db:Database,task:Work,c:Record<string,unknown>,worker:string,at:number){
  if(!task.party_id || c.practice || c.guestChallenge || !contact.has(task.activity_id))return;
  const {soil}=condition(db,task.service_shift_id,worker,at);
  if(illnessRisk(soil)>0)
    db.prepare(`INSERT INTO exposed_orders(party_id,course,soil) VALUES(?,?,?)
      ON CONFLICT(party_id,course) DO UPDATE SET soil=MAX(soil,excluded.soil)`).run(task.party_id,orderKey(task,c),soil);
}

export function hygieneStep(db:Database,task:Work,c:Record<string,unknown>,worker:string,at:number,final:boolean){
  if(c.practice)return;
  handleFood(db,task,c,worker,at);
  const touch=(reason:string,amount=100)=>dirtyHands(db,task.service_shift_id,worker,reason,at,amount);
  // Gross contacts persist even if someone walks away after the first dish.
  if(c.cleanup==="dishes")touch("Dirty dishes");
  else if(c.surface==="restroom")touch("Restroom cleanup");
  else if(c.cleanup==="trash" || c.trashBag)touch("Trash");
  else if(c.cleanup==="maintenance" && !c.damageReport)touch("Drain repair");
  else if(final){
    if(c.cleanup==="spills")touch("Spill cleanup",60);
    else if(c.surface==="restroom-supplies")touch("Restocking",25);
    else if(c.surface)touch("Surface cleaning",40);
    else if(task.activity_id==="server-dessert-check-read")touch("Handling checks",20);
    else if(task.activity_id==="host-busser-arrival-dialogue")touch("Handling menus",5);
    else if(contact.has(task.activity_id))touch("Food handling",task.activity_id==="cook-knife-prep"?12:5);
  }
}

export function servedExposure(db:Database,task:Work,c:Record<string,unknown>,returned=false){
  if(!task.party_id || c.practice || c.guestChallenge ||
    !(task.activity_id===tray || (task.activity_id===beverage && !c.deliverGlass)))return false;
  const exposed=db.prepare("DELETE FROM exposed_orders WHERE party_id=? AND course=? RETURNING soil")
    .get(task.party_id,orderKey(task,c));
  if(!exposed || returned)return false;
  return !!db.prepare("UPDATE parties SET served_soil=? WHERE id=? AND served_soil<?")
    .run(Number(exposed.soil),task.party_id,Number(exposed.soil)).changes;
}

export function departureIllness(db:Database,party:{id:string;service_shift_id:string;served_soil:number},at:number){
  const risk=illnessRisk(party.served_soil);
  if(!risk || Math.random()>=risk)return false;
  const saved=db.prepare(`INSERT OR IGNORE INTO review_evidence
    (id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,'food',-24,?,?)`)
    .run("illness-"+party.id,party.service_shift_id,party.id,illnessComplaint,at);
  if(!saved.changes)return false;
  db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-24) WHERE id=?").run(party.id);
  return true;
}
