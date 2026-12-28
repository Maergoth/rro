import { createHash } from "node:crypto";
import { ranks } from "./mastery.js";
import { panHeat, panReading } from "./pans.js";
import type { Challenge } from "./visual-tasks.js";
import type { Database, Snapshot } from "./types.js";

function rollFor(key:string, characterId:string) {
  // Deterministic per encounter and observer. Polling cannot improve a roll.
  return createHash("sha256").update(key+"/"+characterId).digest().readUInt32BE(0) % 100;
}

export function tableCue(context:Record<string,unknown>, characterId:string, learned:Map<string,number>, now:number) {
  const seconds = Math.max(0,Math.floor((now-Number(context.calledAt))/1000));
  const skill = learned.get("server-recovery-1") ?? 0;
  let roll = Number(context.senseRoll);
  if (roll && context.senseSalt) roll = (roll-1+rollFor(String(context.senseSalt),characterId))%100+1;
  if (seconds + 20*skill < roll) return "";
  return seconds >= 120 ? "Still waiting" : seconds >= 80 ? "Waving" : seconds >= 40 ? "Looking for service" : "Glancing around";
}

export function kitchenRank(learned:Map<string,number>, role:string) {
  return Math.min(3, role==="chef" ? learned.get("chef-expo-1") ?? 0 :
    (learned.get("cook-stations-1") ?? 0) + (learned.get("cook-stations-4") ?? 0));
}

function kitchenCue(task:any, id:string, rank:number, now:number) {
  const seconds = (task.dueAt-now)/1000;
  if (!rank || seconds > rank*6 - rollFor(task.id,id)/20) return "";
  return seconds <= 0 ? "Behind" : seconds <= 4 ? "Due now" : "Coming up";
}

// The worker needs the recipe to draw a target crust. The future result of
// the skill check is private even before the first pan starts.
export function recipeForClient({senseRoll, ...recipe}:Challenge) {
  if(recipe.conversation || recipe.recipe?.serving)return {...recipe,target:-1,sequence:[] as number[]};
  if(recipe.kind==="pour" && recipe.recipe){
    const {drink,drinkIndex,ml,note,phase,servingRequest}=recipe.recipe;
    return {...recipe,recipe:{drink,drinkIndex,ml,note,phase,...(servingRequest?{servingRequest}:{})}};
  }
  if(recipe.recipe?.portion){
    const {thicknessPct,...nominal}=recipe.recipe.portion;
    return {...recipe,recipe:{...recipe.recipe,portion:nominal}};
  }
  return recipe;
}

// Only passed during a single publication. No guest's own order, worker
// check-in request or task perception can be restored from these rows.
export type StaffRows={redacted?:Snapshot["parties"];checked?:Snapshot["parties"]};

// Keep the authoritative simulation snapshot intact, including on HTTP join.
export function forObserver(db:Database, state:Snapshot, id:string, rows?:StaffRows, learned=ranks(db,id)):Snapshot {
  const now = state.serverTime;
  const shared=rows && !state.parties.some(p=>p.guestCharacterId===id)?rows:undefined;
  const parties = shared?.redacted??state.parties.map((p:any) => {
    if (!p.guestSeats && p.guestCharacterId === id) return p;
    const {reorder,canReorder,...order} = p.order;
    if(["host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery","server-seat-order"].includes(p.servicePhase)){
      delete order.main;
      delete order.quantity;
    }
    return {...p,order};
  });
  if(shared)shared.redacted=parties;
  // Only a cook currently looking at the grill sees the other food brown.
  // Never send their start time, target or an exact doneness percentage.
  const watching=state.tasks.some((t:any)=>t.claimedByCharacterId===id && t.challenge?.kind==="sear" &&
    (t.context.panAt==null || t.context.panAttended));
  const tasks = state.tasks.flatMap((t:any) => {
    const {senseRoll,senseSalt,grillCarry,...context} = t.context;
    if (context.reorderStage === "call" && !context.answeredAt) {
      const sense = tableCue(t.context,id,learned,now);
      if (!sense) return [];
      context.sense = sense;
    }
    const result = {...t,context};
    if(t.activityId==="server-beverage-discovery"){
      for(const key of ["courses","quantity","tomato","menuId","orderSide","offeredMains"])delete context[key];
      if(t.challenge)result.challenge=recipeForClient(t.challenge);
    }
      if(t.challenge?.recipe?.serving)result.challenge=recipeForClient(t.challenge);
      if(context.conversation){
      for(const field of ["menuId","drinkId","orderSide","offeredMains","offeredDrinks","quantity","courses","tomato","orderCents","unitCents","stakesCents","item"])delete context[field];
      if(t.claimedByCharacterId!==id || !t.challenge?.conversation)delete result.challenge;
      else{
        const challenge=recipeForClient(t.challenge);
        const line=t.challenge.conversation;
        const expired=line.part!=="tone" && t.elapsedMs>line.readMs+2000;
        result.challenge=expired?{...challenge,conversation:{...line,seen:true,line:"",laughAtMs:0}}:challenge;
      }
    }
    if (context.panAt!=null) {
      context.panActive=true;
      if(t.challenge){
        const heat=panHeat(t.challenge,context.panAt,now);
        if(watching)context.browning=Math.floor(heat/250);
        // Low-detail appearance for pans in the room. Do not publish the
        // guest's requested temperature, heat target or precise timing.
        const {artId,family,action,tomato,searedLevel,searedMarks}=t.challenge.recipe??{};
        context.panArt={artId,family,action,tomato,heat:Math.min(4,Math.floor(heat/1000)),
          ...(searedLevel!=null?{searedLevel,searedMarks}:{}),
          grillMarks:t.challenge.grillMarks,flipped:!!(Number(context.flipCount??0)%2)};
      }
      if (t.claimedByCharacterId===id && t.challenge){
        context.panCue=panReading(t.challenge,context.panAt,now,false);
        if(watching && t.challenge.recipe?.portion)context.portion=t.challenge.recipe.portion;
      }
      else {
        delete context.panAttended;
        delete context.panLabel;
      }
      delete context.burner;
      delete context.burnerObjectId;
      delete context.burnerPosition;
      delete context.panAt;
      delete result.elapsedMs;
      delete result.challenge;
    } else if (t.challenge?.kind==="sear") {
      if (t.claimedByCharacterId===id) result.challenge=recipeForClient(t.challenge);
      else {
        delete result.elapsedMs;
        delete result.challenge;
      }
    }
    if (context.reorderStage) {
      delete context.calledAt;
      delete context.respondBy;
      if (!context.answeredAt) {
        delete result.dueAt;
        delete result.createdAt;
      }
    }
    if (t.ownerRoleId === "cook" || t.ownerRoleId === "chef") {
      const rank = kitchenRank(learned,t.ownerRoleId);
      context.kitchenSense = kitchenCue(t,id,rank,now);
      // Share the recipe’s service goal, but keep the order timestamp
      // private for the same reason we hide the ticket's creation time.
      delete context.orderedAt;
      delete result.dueAt;
      delete result.createdAt;
    }
    return [result];
  });
  // Counters are personal perception. Never put unlocks on the shared room.
  const projection:Snapshot={...state,parties,tasks};
  delete projection.floorHints;
  if(state.presences?.some(p=>p.kind==="employee" && p.characterId===id)){
    const has=(skill:string)=>(learned.get(skill)??0)>0;
    const hints={
      dishes:has("dishwasher-flow-1"),trash:has("dishwasher-chemistry-3"),
      faults:has("dishwasher-reliability-3"),incidents:has("host-busser-support-1")
    };
    if(Object.values(hints).some(Boolean))projection.floorHints=hints;
  }
  return projection;
}
