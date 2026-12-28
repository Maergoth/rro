import {applyBonuses,covering,failurePenalty,ShiftBreaks,shiftProfiles,taskTime,workTime,type Worker} from "./employee-performance.js";
export {workTime,type Worker};
import {ApiError,type Database} from "./types.js";
import {recipeItem,type Board} from "./menu-board.js";
import {beginWash,hands,interruptWash} from "./hygiene.js";
import {npcServerId} from "./host-rotation.js";
import {trayContents} from "./service-pass.js";
import type {Escort} from "./host-service.js";
import {CARRY_SPACE,drawerView,pickStock,dropStock,returnStock} from "./drawers.js";
import type {freeBurner} from "./burners.js";
import type {sideStatus} from "./side-batches.js";

type Seat={id:string,roleId:string,slotIndex:number,staffing:string};
type Station={x:number;y:number;elevation?:number;reach:number;objectId?:string;standOff?:number};
type MopRun={bay:Station;spill:Station;duration:number};
type StockRun={house:string;kind:"protein"|"produce";item:string;count:number;ready:number;destinationId:string;carry?:ReturnType<typeof pickStock>};
type Haul={destination:string;load?:number[];canId?:string;origin?:Station;stock?:StockRun};
type WorkRoute={stop:string;spot?:Station;applianceId?:string;arrived?:number;waiting?:number;workMs?:number;
  mop?:MopRun;drinkGroup?:string[];
  escort?:{partyId:string;visitor?:boolean;seatingAt?:number};
  pickup?:string;returning?:boolean;tray?:{id:string;meal:Details;ctx:Details};haul?:Haul};
type Pan={applianceId:string;turning:boolean};
type Assignment={id:string;activityId:string;tableObjectId:string|null;until:number;route?:WorkRoute};
type Candidate={id:string;party_id:string|null;activity_id:string;owner_role_id?:string;created_at:number;updated_at:number;due_at:number;priority:number;context_json:string;phase_index?:number};

type SideAction={action:"prep"|"start"|"bake"|"finish";sideId?:string;id?:string;count?:number;applianceId?:string;position?:number};
type SideWork=Candidate & {sideJob:SideAction};

// These are short-lived routes, never a second set of tickets or rewards.
// Recompute from the actual order deficit after each pan or plate changes,
// so a human can start or take a side off heat while the cook walks over.
export function sideWork({sideOrders,sidePans,ovens,benches}:ReturnType<typeof sideStatus>,now:number,operators:Map<string,string>,
  findBurner:()=>ReturnType<typeof freeBurner>,allowStarts:boolean){
  const routes:SideWork[]=[];
  const preparing=new Set<string>();
  const add=(id:string,sideJob:SideAction,priority:number)=>{
    routes.push({id:"side/"+id,sideJob,activity_id:sideJob.action==="prep"?"kitchen.side-prep":"kitchen.side-heat",
      priority,party_id:null,context_json:"{}",created_at:now,updated_at:0,due_at:now+60_000});
  };
  for(const pan of sidePans){
    if(!pan.hot && pan.state==="cooking")preparing.add(pan.workerId);
    if(!pan.hot || pan.state!=="cooking" || operators.has(pan.applianceId))continue;
    // Leave a player a chance to finish their own pan before stepping in.
    if(now<pan.readyAt+(pan.workerId.startsWith("npc:")?0:15_000))continue;
    add("finish/"+pan.id,{action:"finish",id:pan.id,applianceId:pan.applianceId},190);
  }
  if(!allowStarts)return {routes,preparing};
  const rack=ovens.flatMap(o=>Array.from({length:o.count},(_,i)=>({applianceId:o.id,position:i+1})))
    .find(r=>!sidePans.some(p=>p.state==="cooking" && p.applianceId===r.applianceId && p.position===r.position));
  let free:ReturnType<typeof freeBurner>|null|undefined;
  for(const side of sideOrders){
    const count=Math.min(4,side.needed-side.cooking-side.ready);
    if(count<=0)continue;
    const {sideId}=side;
    if(!side.hot){
      if(benches[0])add("prep/"+sideId,{action:"prep",sideId,count,applianceId:benches[0]},90);
      continue;
    }
    if(side.bakeable && rack){
      add("start/"+sideId,{action:"bake",sideId,count,...rack},95);
      continue;
    }
    if(free===undefined){
      try{free=findBurner();}
      catch(error){
        if(!(error instanceof ApiError) || error.status!==409)throw error;
        free=null;
      }
    }
    if(free)add("start/"+sideId,{action:"start",sideId,count,
      applianceId:free.burnerObjectId,position:free.burnerPosition},95);
  }
  return {routes,preparing};
}

export function coworkerQuality(level:number,modifier:number,pressure:number,late:number,missed:boolean,roll=Math.random(),charisma=1,grace=false){
  return Math.max(5,Math.min(92,55+level*5+Math.floor(roll*15)+modifier-pressure-late-(missed?failurePenalty(30,charisma,grace):0)));
}

type Details=Record<string,unknown>;
const delivery="server-delivery-seat-match";
const greetingMs=8_000,seatingMs=14_000;
const cleanDelivery="dishwasher-clean-distribution",trash="dishwasher-scrape-waste";
function loaded(route?:WorkRoute){
  return !!(route?.tray || route?.haul || route?.mop) && !route.pickup;
}
function returnMop(route:WorkRoute){
  route.stop="mop";
  route.spot=route.mop!.bay;
  route.returning=true;
  route.workMs=2000;
  delete route.arrived;
  delete route.waiting;
}
function activeEscort(route?:WorkRoute){
  return route?.stop==="host-stand"?undefined:route?.escort;
}

// Keep the actual work ticket open until the employee finishes putting
// things away. A carry occupies the employee's hands only after pickup.
function carryRoute(db:Database,shift:string,task:Candidate,c:Details):WorkRoute|undefined{
  if(c.practice || c.guestChallenge)return;
  if(task.activity_id===cleanDelivery && Array.isArray(c.cleanLoad)){
    const pass=db.prepare(`SELECT 1 FROM service_shifts s JOIN object_instances o ON s.restaurant_id=o.restaurant_id
      WHERE s.id=? AND o.definition_id='pass' LIMIT 1`).get(shift);
    return {stop:"dish-machine",pickup:"dish-machine",haul:{load:c.cleanLoad.slice(),destination:pass?"pass":"service-station"}};
  }
  if(task.activity_id===trash && c.trashBag){
    const haul:Haul={destination:"trash-exit"};
    if(typeof c.canId==="string")haul.canId=c.canId;
    const point=c.worldPosition as Station|undefined;
    if(point && Number.isFinite(point.x) && Number.isFinite(point.y)){
      haul.origin={x:point.x,y:point.y,...(point.elevation?{elevation:point.elevation}:{}),reach:2.35};
      return {stop:task.id,spot:haul.origin,pickup:"trash-can",haul};
    }
    return {stop:"dish-machine",pickup:"dish-machine",haul};
  }
}

function serverRoute(task:Candidate,c:Details,table:string,guests:number):WorkRoute{
  if(task.activity_id==="server-beverage-discovery")return {stop:"service-station"};
  if(task.activity_id!==delivery)return {stop:table};
  const pickup=c.barWell?c.barWell+":pickup":c.drinkOnly?"service-station":"pass";
  const {drinkId,drinkOnly,includeDrink,menuId,quantity,tomato,extra,servingDetails,omitTomato}=c;
  const contents=trayContents(c,guests);
  // Only the visible contents of a loaded tray travel to clients. Seat
  // targets, conversation cues, and scoring rules remain on the ticket.
  return {stop:pickup,pickup,tray:{id:task.id,
    meal:{menuId,quantity,tomato,extra,side:c.orderSide},
    ctx:{drinkId,drinkOnly,includeDrink,servingDetails,omitTomato,barWell:c.barWell,...contents,npcGlasses:contents.drinks.length}}};
}

function workRoute(task:Candidate,c:Details,table:string|null,guests:number,spot?:Station|string):WorkRoute|undefined{
  if(c.guestChallenge || c.practice)return;
  if(typeof spot==="string")return {stop:spot,applianceId:spot};
  if(spot)return {stop:task.id,spot:{x:spot.x,y:spot.y,...(spot.elevation?{elevation:spot.elevation}:{}),reach:spot.reach}};
  switch(task.activity_id){
    case "cook-knife-prep":return {stop:"prep"};
    case "kitchen.side-prep":return {stop:"prep"};
    case "cook-heat-control":return {stop:"range"};
    case "chef-plate-inspection":return {stop:"pass"};
    case "host-busser-arrival-dialogue":{
      if(!task.party_id || !table)return {stop:"host-stand"};
      // A human may have selected a different table and released the
      // ticket mid-escort. Continue there without repeating the greeting.
      return {stop:c.escort?table:"host-stand",escort:{partyId:task.party_id,visitor:!!c.playerArrival}};
    }
    case "host-busser-prebus-circuit":
    case "host-busser-reset-sequence":return table?{stop:table}:undefined;
  }
  if(table && task.activity_id.startsWith("server-"))return serverRoute(task,c,table,guests);
}
// Seconds for one skilled NPC. Frozen menu substitutions travel with the
// order. A latte and iced tea use different equipment even at the same bar.
const bar:Record<string,number>={
  soda:20,lime:38,orange:65,berry:65,sunset:130,
  coffee:35,espresso:48,latte:95,mocha:105,"hot-cocoa":65,"black-tea":115,"mint-tea":115,
  "vanilla-shake":75,"chocolate-shake":75,"berry-shake":80,"banana-shake":85,
  "rum-cola":45,"peach-bellini":60,
};
const cold:Record<string,number>={
  garden:95,wedge:70,caprese:90,"shrimp-cocktail":65,"leek-soup":55,gazpacho:45,
  cake:42,sundae:70,"banana-split":95,"vanilla-scoop":35,"lemon-sorbet":35,
  waffle:125,churros:125,"bread-pudding":75,
};

// Every seated table on a walking shift uses this clock. The station remains available
// to a human player until the NPC actually finishes. A partial handoff only
// needs the remaining pours/assembly. The burner already has a physical clock.
export function visitWorkMs(activity:string,c:Details,phase=0,walkCells=12):number|undefined{
  if(c.practice || c.guestChallenge)return;
  const board=c.board as Board|undefined;
  const double=Number(c.quantity)===2;
  switch(activity){
    case "host-busser-arrival-dialogue":return c.playerArrival?8_000:greetingMs+seatingMs;
    case "server-contextual-greeting":return c.heardAtTable?3500:phase?9_000:20_000;
    case "server-seat-order":return phase?8_000:double?28_000:18_000;
    case "server-beverage-discovery":{
      const drink=recipeItem(c.drinkId,board);
      const seconds=bar[drink?.id??""]??bar[drink?.base??""]??20;
      const steps=drink?.mix?.length||1;
      return Math.round(seconds*1000*Math.max(1,steps-phase)/steps)+(c.deliverGlass?0:12_000);
    }
    case "cook-knife-prep":return 18_000+9_000*Math.max(1,(Array.isArray(c.prepNeeds)?c.prepNeeds.length:1)-phase);
    case "chef-plate-inspection":{
      if(c.extra){
        const item=recipeItem(c.extra,board);
        return 1000*(cold[item?.id??""]??cold[item?.base??""]??60);
      }
      return c.tomato?8_000:Math.round((double?16_000:11_000)*Math.max(1,3-phase)/3);
    }
    case "server-delivery-seat-match":
      // Add time for loading, walking from the correct counter and setting
      // each place. No second load if a human left a ready tray to carry.
      return (phase || c.drinkCarried?0:c.drinkOnly?3_000:6_000)
        +Math.min(20_000,Math.max(3_000,400*walkCells))+(double?7_000:4_000)+(c.includeDrink?3_000:0);
    case "server-two-bite-check":return 14_000;
    case "server-dessert-check-read":return 20_000;
    case "server-split-payment":return Number(c.partySize)>4?45_000:30_000;
    case "host-busser-prebus-circuit":return 8_000+3_000*Number((c.turnover as Details)?.covers??1);
    case "host-busser-reset-sequence":return 38_000;
  }
}

export function visitWindow(activity:string,c:Details,normal:number){
  const ms=visitWorkMs(activity,c);
  // Leave one pickup window even for an inexperienced substitute. Existing
  // recipe deadlines still supersede this ordinary service window.
  return ms===undefined?normal:Math.max(normal,workTime(ms,1)+25_000);
}

// A manager can run a hot plate or answer a queue, not become a third
// permanent server. Give a person more time than an unattended section.
const reliefDelay:Record<string,[number,number]>={
  "server-delivery-seat-match":[15,25],
  "server-beverage-discovery":[25,40],
  "server-seat-order":[30,45],
  "server-contextual-greeting":[60,60],
  "server-two-bite-check":[35,50],
  "server-dessert-check-read":[35,50],
  "server-split-payment":[40,55],
  "host-busser-arrival-dialogue":[45,60],
  "host-busser-reset-sequence":[45,60],
  "chef-plate-inspection":[35,50],
  "cook-knife-prep":[45,60],
  "dishwasher-breakage-containment":[35,60],
  "dishwasher-soil-treatment":[60,90],
  "dishwasher-rack-geometry":[60,90],
  "dishwasher-scrape-waste":[60,90],
  [cleanDelivery]:[45,75],
};
export function needsRelief(task:Candidate,now:number,staffed:boolean,intelligence=5,adapt=false){
  const delay=reliefDelay[task.activity_id];
  if(!delay)return false;
  // Adapt sooner at an uncovered station. Never shorten the window a
  // human employee has to pick up their own ticket.
  const grace=staffed?delay[1]*1000:adapt?15_000:Math.max(15_000,1000*delay[0]*(1-.04*(intelligence-5)));
  if(now-Math.max(task.created_at,task.updated_at)<grace)return false;
  const c=JSON.parse(task.context_json);
  return !(c.practice || c.surface || c.guestChallenge || c.reorderStage==="call");
}

export class Coworkers{
  private crews=new Map<string,ReturnType<typeof shiftProfiles>>();
  private breaks=new Map<string,ShiftBreaks>();
  private assignments=new Map<string,Map<string,Assignment>>();
  private handoffs=new Map<string,Map<string,{party:string;activity:string;at:number}>>();
  private blocked=new Map<string,Map<string,number>>();
  private watches=new Map<string,Map<string,Pan>>();
  constructor(private db:Database){}
  close(shift:string){
    this.crews.delete(shift);
    this.breaks.delete(shift);
    this.assignments.delete(shift);
    this.handoffs.delete(shift);
    this.blocked.delete(shift);
    this.watches.delete(shift);
  }
  // The directory can also be read between simulation ticks. Do not run
  // handoffs, return borrowed supplies, or change anyone's break schedule.
  profiles(shift:string,house:string,slots:{roleId:string,slotIndex:number}[]){
    return this.crews.get(shift)??shiftProfiles(this.db,house,shift,slots);
  }
  roster(shift:string,house:string,slots:Seat[]){
    if(!this.crews.has(shift)){
      this.crews.set(shift,this.profiles(shift,house,slots));
      this.breaks.set(shift,new ShiftBreaks());
      this.assignments.set(shift,new Map());
      this.handoffs.set(shift,new Map());
      this.blocked.set(shift,new Map());
    }
    const roster=this.crews.get(shift)!;
    const rest=this.breaks.get(shift)!,now=Date.now();
    const workers:Worker[]=[];
    const cover=new Map(this.db.prepare("SELECT id,cover_role FROM duty_slots WHERE service_shift_id=? AND cover_role IS NOT NULL")
      .all(shift).map(r=>[String(r.id),String(r.cover_role)]));
    for(const seat of slots){
      if(seat.staffing!=="npc"){
        const jobs=this.assignments.get(shift)!;
        if(jobs.get(seat.id)?.route?.haul?.stock?.carry)returnStock(this.db,shift,npcServerId(seat.id));
        jobs.delete(seat.id);
        rest.remove(seat.id);
        continue;
      }
      const person=roster.get(seat.roleId+"/"+seat.slotIndex);
      const roleId=cover.get(seat.id)??seat.roleId;
      if(!person)continue;
      const worker={...person,roleId,homeRoleId:seat.roleId,slot:seat.id,
        ...(rest.resting(seat.id,now)?{onBreak:true}:{})};
      workers.push(worker);
    }
    applyBonuses(workers);
    for(const [i,p] of workers.entries())if(p.roleId!==p.homeRoleId)workers[i]=covering(p);
    return workers;
  }
  pause(shift:string,person:Worker,now:number,occupied:boolean){
    return this.breaks.get(shift)!.pause(person,now,occupied || this.tending(shift,person.slot) || !!this.working(shift,person.slot));
  }
  floor(shift:string,house:string){
    const slots=this.db.prepare("SELECT id,role_id roleId,slot_index slotIndex,staffing FROM duty_slots WHERE service_shift_id=?")
      .all(shift) as Seat[];
    const cooking=new Set(this.db.prepare(`SELECT json_extract(context_json,'$.npcSlot') AS slot FROM service_tasks
      WHERE service_shift_id=? AND state='claimed' AND json_extract(context_json,'$.npcPan')=1`).all(shift).map(r=>r.slot));
    return this.roster(shift,house,slots).filter(p=>p.homeRoleId!=="manager")
      .map(p=>{
        const carrying=this.loaded(shift,p.slot),leading=this.leading(shift,p.slot);
        return {...p,coverLevel:covering(p).level,busy:!!p.onBreak || cooking.has(p.slot) || carrying || leading,carrying,...(leading?{leading}:{})};
      });
  }
  assign(shift:string,house:string,slot:string,roleId:string,hasBar=false){
    const person=this.floor(shift,house).find(p=>p.slot===slot);
    if(!person)throw new ApiError(409,"Choose an NPC on this shift.");
    if(person.onBreak)throw new ApiError(409,"Wait for their break to finish.");
    if(!["server","chef","cook","host-busser","dishwasher","bartender"].includes(roleId))throw new ApiError(400,"Choose a floor job.");
    if(roleId==="bartender" && !hasBar && person.homeRoleId!=="bartender")
      throw new ApiError(409,"A working bar with a clear pickup aisle is required.");
    if(this.leading(shift,slot))throw new ApiError(409,"Wait for them to seat the party.");
    if(this.loaded(shift,slot)){
      const route=this.assignments.get(shift)?.get(slot)?.route;
      if(route?.mop)throw new ApiError(409,"Wait for them to return the mop.");
      const haul=route?.haul;
      const item=haul?(haul.stock?"ingredients":haul.load?"clean dishes":"trash bag"):"tray";
      throw new ApiError(409,"Wait for them to put down the "+item+".");
    }
    if(person.busy)throw new ApiError(409,"They have food on the grill.");
    if(person.roleId===roleId)throw new ApiError(409,"They are already covering that role.");
    this.db.prepare("UPDATE duty_slots SET cover_role=? WHERE service_shift_id=? AND id=? AND staffing='npc'")
      .run(roleId===person.homeRoleId?null:roleId,shift,slot);
    this.assignments.get(shift)?.delete(slot);
    this.handoffs.get(shift)?.delete(slot);
    return {slot,roleId,name:person.name};
  }
  display(shift:string,person:Worker){
    const badge={name:person.name,level:person.level,roleId:person.roleId,rarity:person.rarity,
      ...(person.symbol?{symbol:person.symbol,bonusActive:!!person.bonusActive}:{})};
    if(person.onBreak)return {...badge,activityId:"staff.break",tableObjectId:null};
    const job=this.assignments.get(shift)?.get(person.slot);
    const route=job?.route;
    const escort=activeEscort(route);
    const hot=this.watches.get(shift)?.get(person.slot);
    if(hot && (hot.turning || !job))return {...badge,
      activityId:hot.turning?"cook-heat-control":null,tableObjectId:null,applianceId:hot.applianceId};
    const haul=job && route?.haul && !route.pickup
      ?route.haul.stock?{stockCarry:route.haul.stock.carry}
        :route.haul.load?{cleanTaskId:job.id,cleanLoad:route.haul.load}:{trashTaskId:job.id,trashBag:true}
      :undefined;
    return {...badge,activityId:job?.activityId??null,tableObjectId:job?.tableObjectId??null,
      ...(escort?{leadingPartyId:escort.partyId,...(escort.seatingAt!=null?{seatingAt:escort.seatingAt}:{})}:{}),
      ...(route?.applianceId?{applianceId:route.applianceId}:{}),
      ...(route?.spot?{workSpot:route.spot,stop:route.stop}:route && (route.returning || haul)?{returnTo:route.stop}:{}),
      ...(route?.haul?.canId?{canId:route.haul.canId}:{}),
      ...haul,
      ...(route?.pickup?{pickup:route.pickup}:route?.tray?{tray:route.tray}:{})};
  }
  watch(shift:string,pans:Map<string,Pan>){this.watches.set(shift,pans)}
  tending(shift:string,slot:string){return !!this.watches.get(shift)?.has(slot)}
  loaded(shift:string,slot:string){
    return loaded(this.assignments.get(shift)?.get(slot)?.route);
  }
  leading(shift:string,slot:string){
    return !!activeEscort(this.assignments.get(shift)?.get(slot)?.route);
  }
  working(shift:string,slot:string){
    return this.assignments.get(shift)?.get(slot)?.id;
  }
  // One shared tool per shift. Walking to the bay reserves the trip among
  // NPCs only. A player reaching it first still gets the actual bucket.
  mopHolder(shift:string){
    for(const [slot,job] of this.assignments.get(shift)??[]){
      const route=job.route;
      if(route?.mop && !route.pickup)return {tool:"mop",worker:npcServerId(slot),
        mopping:!route.returning && route.arrived!=null};
    }
  }
  stayAtPrep(shift:string,slot:string,now:number){
    this.assignments.get(shift)!.set(slot,{id:"side/cold/"+slot,activityId:"kitchen.side-prep",
      tableObjectId:null,until:now,route:{stop:"prep"}});
  }
  // A runner is assigned a route, not a new paid task. Reserve nothing
  // until the worker reaches the shelf. Only actual tickets can displace
  // another ingredient from a full drawer.
  restock(shift:string,house:string,person:Worker,now:number,needs:Set<string>,topUp:boolean,
      destination:(kind:StockRun["kind"])=>string|undefined,opening=false){
    const team=this.assignments.get(shift)!;
    if(team.has(person.slot))return false;
    const blocked=this.blocked.get(shift)!;
    for(const drawer of drawerView(this.db,house)){
      const {kind}=drawer;
      if(drawer.held || [...team.values()].some(job=>job.route?.haul?.stock?.kind===kind))continue;
      for(const item of drawer.items){
        if(!item.reserve)continue;
        const id="stock/"+kind+"/"+item.id;
        if((blocked.get(id)??0)>now)continue;
        const urgent=needs.has(item.id);
        // Build a buffer for the first wave before the doors open. During
        // service a single dwindling item should be enough to justify a trip.
        if(!urgent && (!topUp || item.ready>(opening?5:1)))continue;
        const room=urgent?drawer.capacity-item.ready*item.space:drawer.capacity-drawer.used;
        const count=Math.min(item.reserve,Math.floor(Math.min(CARRY_SPACE,room)/item.space),urgent?6:(opening?8:4)-item.ready);
        if(count<1)continue;
        const destinationId=destination(kind);
        if(!destinationId)break;
        const stock:StockRun={house,kind,item:item.id,count,ready:item.ready,destinationId};
        team.set(person.slot,{id,activityId:"kitchen.stock",tableObjectId:null,until:now,
          route:{stop:"walkIn",pickup:"walkIn",workMs:taskTime(3000,person),haul:{stock,destination:kind==="protein"?"range":"prep"}}});
        return true;
      }
    }
    return false;
  }
  // Washing is personal work. It doesn't reserve the next order, so a
  // teammate can collect it while this worker is away at the sink.
  washIfNeeded(shift:string,person:Worker,now:number,atSink?:()=>boolean){
    const team=this.assignments.get(shift)!;
    const worker=npcServerId(person.slot);
    const current=team.get(person.slot);
    if(current && current.activityId!=="hygiene.wash")return false;
    const status=hands(this.db,shift,worker,now,true);
    const turning=this.watches.get(shift)?.get(person.slot)?.turning;
    if(!status.dirty || turning){
      if(status.washingUntil)interruptWash(this.db,shift,worker,now);
      if(current)team.delete(person.slot);
      return false;
    }
    if(!current)team.set(person.slot,{id:"wash/"+person.slot,activityId:"hygiene.wash",
      tableObjectId:null,until:now+40_000,route:{stop:"dish-machine",returning:true}});
    if(atSink && !atSink()){
      if(status.washingUntil)interruptWash(this.db,shift,worker,now);
      // An obstructed sink can cost a worker the chance to wash.
      if(current && now>=current.until){team.delete(person.slot);return false;}
    }else if(!status.washingUntil)beginWash(this.db,shift,worker,now);
    return true;
  }
  carrying(shift:string,id:string){
    for(const job of this.assignments.get(shift)?.values()??[])
      if((job.id===id && (loaded(job.route) || activeEscort(job.route))) || job.route?.drinkGroup?.includes(id))return true;
    return false;
  }
  takeOver(shift:string,task:string){
    const team=this.assignments.get(shift);
    if(team)for(const [slot,work] of team)if(work.id===task){
      if(work.route?.mop && !work.route.pickup)returnMop(work.route);
      else team.delete(slot);
    }
  }
  // Let the person who just poured a round pick it up, and the person who
  // put it down take that party's first order. This preference expires
  // after the next two crew ticks. It neither claims nor completes work.
  continues(shift:string,slot:string,candidate:Candidate,now:number){
    const last=this.handoffs.get(shift)?.get(slot);
    return !!last && last.party===candidate.party_id && last.activity===candidate.activity_id &&
      candidate.created_at>=last.at && now-last.at<=2000;
  }
  // Leave work available until a worker picks up a load or leads a party.
  // Higher skill notices impending deadlines and pickups earlier.
  plan<T extends Candidate>(shift:string,person:Worker,available:T[],now:number,base:(t:T)=>number,at?:(stop:string)=>boolean,
    station?:(t:T,c:Details)=>Station|string|undefined,admit?:(task:T)=>boolean,mopBay?:()=>Station|undefined){
    if(person.onBreak)return;
    const team=this.assignments.get(shift)!;
    const blocked=this.blocked.get(shift)!;
    for(const [key,until] of blocked)if(now>=until)blocked.delete(key);
    const current=team.get(person.slot);
    const held=available.find(t=>t.id===current?.id);
    if(person.legend==="adapt" && held?.owner_role_id && held.owner_role_id!==person.roleId)person=covering(person);
    const stock=current?.route?.haul?.stock;
    const mop=current?.route?.mop;
    const continuing=current && held && held.updated_at<=now && current.until>=held.updated_at;
    if(current?.route && mop){
      const route=current.route;
      const bay=mopBay?.();
      if(!at || !bay || bay.objectId!==mop.bay.objectId || bay.x!==mop.bay.x || bay.y!==mop.bay.y || bay.elevation!==mop.bay.elevation){
        // Bay removed or a human collected the mop while we approached.
        // Drop the route, never touch the spill.
        team.delete(person.slot);
        return;
      }
      if(!continuing && !route.pickup && !route.returning)returnMop(route);
    }
    if(current && (stock || mop && current.route?.returning || continuing)){
      const route=current.route;
      if(route && at){
        if(route.applianceId && held){
          // Another cook may have started the last free burner on this
          // appliance in the time it took us to walk to it.
          const free=station?.(held,{});
          if(typeof free==="string" && free!==route.applianceId){
            route.stop=route.applianceId=free;
            delete route.arrived;
            delete route.waiting;
          }
        }
        if(!at(route.stop)){
          // Yielding to someone at the station pauses the work. It must
          // neither finish from the corridor nor erase a half-made drink.
          if(route.arrived!=null)route.workMs=Math.max(0,(route.workMs??0)-(now-route.arrived));
          delete route.arrived;
          route.waiting??=now;
          if(now-route.waiting<40_000)return;
          // Never hold a worker and a table indefinitely behind a blocked
          // doorway. Walk a loaded tray back before releasing the ticket.
          if(loaded(route) && !route.returning){
            if(mop){returnMop(route);return}
            if(route.haul){
              route.stop=stock?"walkIn":route.haul.origin?current.id:"dish-machine";
              delete route.applianceId;
              if(route.haul.origin)route.spot=route.haul.origin;
            }else route.stop=route.tray?.ctx.barWell?route.tray.ctx.barWell+":pickup":route.tray?.ctx.drinkOnly?"service-station":"pass";
            route.returning=true;
            delete route.waiting;
            return;
          }
          if(stock?.carry)returnStock(this.db,shift,npcServerId(person.slot));
          blocked.set(current.id,now+20_000);
          team.delete(person.slot);
          return;
        }
        delete route.waiting;
        route.arrived??=now;
        if(route.escort && route.stop===current.tableObjectId)route.escort.seatingAt??=now;
        if(now-route.arrived<Math.max(2000,route.workMs??0))return;
        if(route.escort && route.stop==="host-stand"){
          if(held && admit && !admit(held)){
            team.delete(person.slot);
            return;
          }
          route.stop=current.tableObjectId!;
          delete route.arrived;
          route.workMs=taskTime(route.escort.visitor?5000:seatingMs,person);
          return;
        }
        if(route.returning){
          if(stock?.carry)returnStock(this.db,shift,npcServerId(person.slot));
          if(!mop || held)blocked.set(current.id,now+20_000);
          team.delete(person.slot);
          return;
        }
        if(mop){
          if(route.pickup){
            route.stop=current.id;
            route.spot=mop.spill;
            route.workMs=mop.duration;
            delete route.pickup;
            delete route.arrived;
            return;
          }
          // The wet floor clears at the spill. Both worker and bucket
          // remain occupied for the entire walk back to the same bay.
          returnMop(route);
          return held;
        }
        if(stock){
          const worker=npcServerId(person.slot);
          try{
            if(!route.pickup){
              dropStock(this.db,stock.house,shift,worker);
              team.delete(person.slot);
              return;
            }
            // A player may have taken or restocked this item during the walk.
            const drawer=drawerView(this.db,stock.house).find(d=>d.kind===stock.kind);
            const item=drawer?.items.find(i=>i.id===stock.item);
            if(!drawer || drawer.held || !item?.reserve || item.ready>stock.ready){
              team.delete(person.slot);
              return;
            }
            stock.carry=pickStock(this.db,stock.house,shift,worker,stock.kind,stock.item,Math.min(item.reserve,stock.count));
            route.applianceId=stock.destinationId;
          }catch(error){
            if(!(error instanceof ApiError) || error.status!==409)throw error;
            returnStock(this.db,shift,worker);
            blocked.set(current.id,now+20_000);
            team.delete(person.slot);
            return;
          }
        }
        if(route.pickup){
          if(route.tray?.ctx.barWell && held){
            const move=this.db.prepare("UPDATE bar_glasses SET status='carried',slot=NULL WHERE tray=? AND status='ready'");
            move.run(current.id);
            // Load compatible glasses already on this rail for this same
            // party. Never reach across wells or preempt another runner.
            const taken=new Set([...team.values()].flatMap(j=>[j.id,...j.route?.drinkGroup??[]]));
            const drinks=route.tray.ctx.drinks as ReturnType<typeof trayContents>["drinks"];
            for(const other of available){
              if(other.party_id!==held.party_id || other.activity_id!==delivery || taken.has(other.id))continue;
              const c=JSON.parse(other.context_json);
              if(!c.barGlass || c.barWell!==route.tray.ctx.barWell || c.loadingFor || c.drinkCarried)continue;
              const extra=trayContents(c).drinks;
              if(!extra.length || drinks.length+extra.length>4 || !move.run(other.id).changes)continue;
              (route.drinkGroup??=[]).push(other.id);
              drinks.push(...extra);
            }
            route.tray.ctx.npcGlasses=drinks.length;
          }
          route.stop=route.haul?.destination??current.tableObjectId!;
          delete route.pickup;
          delete route.arrived;
          delete route.spot;
          const place=route.haul?2000+1000*(route.haul.load?.length??1):route.tray?.meal.quantity===2?7000:4000;
          route.workMs=taskTime(place+1000*(route.drinkGroup?.length??0),person);
          return;
        }
      }
      if(now<current.until)return;
      team.delete(person.slot);
      if(at && held?.party_id && (person.roleId==="server" || person.roleId==="bartender")){
        const next=held.activity_id==="server-beverage-discovery"?delivery:
          held.activity_id===delivery && route?.tray?.ctx.drinkOnly?"server-seat-order":undefined;
        if(next)this.handoffs.get(shift)!.set(person.slot,{party:held.party_id,activity:next,at:now});
      }
      return held && route?.drinkGroup?{...held,drinkGroup:route.drinkGroup}:held;
    }
    team.delete(person.slot);
    if(!available.length)return;
    const taken=new Set<string>();
    for(const job of team.values()){
      taken.add(job.id);
      for(const id of job.route?.drinkGroup??[])taken.add(id);
    }
    // Keep the pass moving during a rush of opening drinks. A short
    // handoff preference saves a return journey. Unbounded aging lets
    // older work overtake both. Compare each available task only once.
    let pick:T|undefined,best=-Infinity;
    for(const t of available){
      if(blocked.has(t.id) || taken.has(t.id))continue;
      if(at && t.activity_id==="dishwasher-breakage-containment" && JSON.parse(t.context_json).cleanup==="spills" &&
        ([...team.values()].some(job=>job.route?.mop) || !mopBay?.()))continue;
      const followUp=at && this.continues(shift,person.slot,t,now);
      const hotPickup=at && t.activity_id===delivery && !t.context_json.includes('"drinkOnly":true');
      const railPickup=at && t.activity_id===delivery && t.context_json.includes('"barGlass":');
      const urgency=t.priority+Math.min(50,Math.max(0,(5*person.level-(t.due_at-now)/1000)*2))
        +Math.max(0,now-(t.created_at??t.updated_at)-45_000)/1500
        +(person.legend==="adapt" && t.owner_role_id && t.owner_role_id!==person.roleId?90:0)
        +(followUp?210:0)+(hotPickup?145:railPickup?90:0)
        +(t.activity_id===delivery?25+person.level*5:0);
      if(!pick || urgency>best || urgency===best && t.due_at<pick.due_at){
        pick=t;
        best=urgency;
      }
    }
    if(!pick)return;
    if(person.legend==="adapt" && pick.owner_role_id && pick.owner_role_id!==person.roleId)person=covering(person);
    const context=JSON.parse(pick.context_json);
    // Never advertise an unseen reorder through the location of a helper.
    const party=pick.party_id??context.prebus?.party;
    const table=party && context.reorderStage!=="call"
      ? this.db.prepare(`SELECT pt.object_id,p.size,v.party_id AS visit FROM party_tables pt JOIN parties p ON p.id=pt.party_id
          LEFT JOIN dining_visits v ON v.party_id=pt.party_id WHERE pt.party_id=?`).get(party):null;
    // A legacy save may still be waiting for its first table binding.
    if(at && pick.activity_id==="host-busser-arrival-dialogue" && pick.party_id && !table)return;
    let walkCells:number|undefined;
    if(table?.visit && !at && pick.activity_id==="server-delivery-seat-match"){
      const distance=this.db.prepare(`SELECT abs(COALESCE(s.x,t.grid_x)-o.grid_x)+abs(COALESCE(s.y,t.grid_y)-o.grid_y) AS cells
        FROM object_instances t JOIN object_instances o ON t.restaurant_id=o.restaurant_id
        LEFT JOIN active_table_slides s ON s.object_id=t.id
        WHERE t.id=? AND o.definition_id=? ORDER BY cells LIMIT 1`)
        .get(table.object_id!,context.drinkOnly?"service-station":"pass");
      if(distance)walkCells=Number(distance.cells);
    }
    const visitMs=at || table?.visit || ["host-busser-arrival-dialogue","server-split-payment"].includes(pick.activity_id)
      ?visitWorkMs(pick.activity_id,context,pick.phase_index,walkCells):undefined;
    const tableObjectId=table?String(table.object_id):null;
    let route=at?carryRoute(this.db,shift,pick,context)
      ??workRoute(pick,context,tableObjectId,Number(table?.size??1),station?.(pick,context)):undefined;
    // Restocking and the ice cleanup trips have fixed handling times.
    const duration=pick.activity_id==="bartender-restock"?base(pick):taskTime(visitMs??base(pick),person);
    if(at && context.cleanup==="spills"){
      const bay=mopBay?.();
      if(!bay || !route?.spot)return;
      route={stop:"mop",spot:bay,pickup:"mop",mop:{bay,spill:{...route.spot,standOff:1.3},duration}};
    }
    // The live floor measures actual travel. Count only the work at each
    // stop, including any menus still owed after a player hands off.
    if(route?.escort){
      const prior=context.escort as Escort|undefined;
      const remaining=route.escort.visitor?3000:prior?seatingMs*(1-prior.menus.length/Number(table?.size??1)):greetingMs;
      route.workMs=taskTime(remaining,person);
    }else if(route)route.workMs=route.pickup?taskTime(route.haul || route.mop || context.drinkOnly?3000:6000,person):duration;
    team.set(person.slot,{id:pick.id,activityId:pick.activity_id,tableObjectId,...(route?{route}:{}),
      // The first input interval has already passed before the worker can
      // act. Count it once, even when the last simulation tick ran late.
      until:Math.max(now-1000,pick.updated_at)+(route?0:duration)});
  }
}
