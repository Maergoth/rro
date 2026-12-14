import {substitutes,type Assistant} from "./staff.js";
import {ApiError,type Database} from "./types.js";
import {recipeItem,type Board} from "./menu-board.js";
import {beginWash,hands,interruptWash} from "./hygiene.js";
import {npcServerId} from "./host-rotation.js";
import {trayContents} from "./service-pass.js";
import type {Escort} from "./host-service.js";

type Seat={id:string,roleId:string,slotIndex:number,staffing:string};
type Station={x:number;y:number;reach:number};
type Haul={destination:string;load?:number[];canId?:string;origin?:Station};
type WorkRoute={stop:string;spot?:Station;applianceId?:string;arrived?:number;waiting?:number;workMs?:number;
  escort?:{partyId:string;seatingAt?:number};
  pickup?:string;returning?:boolean;tray?:{id:string;meal:Details;ctx:Details};haul?:Haul};
type Pan={applianceId:string;turning:boolean};
type Assignment={id:string;activityId:string;tableObjectId:string|null;until:number;route?:WorkRoute};
export type Worker=Assistant & {slot:string;roleId:string;homeRoleId:string};
type Candidate={id:string;party_id:string|null;activity_id:string;created_at:number;updated_at:number;due_at:number;priority:number;context_json:string;phase_index?:number};

// The same worker can juggle heat and prep, but cannot simultaneously
// complete an entire backlog of fresh tickets on consecutive ticks.
export function workTime(ms:number,level:number){
  return Math.round(ms*(1.48-.1*level));
}
export function coworkerQuality(level:number,modifier:number,pressure:number,late:number,missed:boolean,roll=Math.random()){
  return Math.max(5,Math.min(92,55+level*5+Math.floor(roll*15)+modifier-pressure-late-(missed?30:0)));
}

type Details=Record<string,unknown>;
const delivery="server-delivery-seat-match";
const greetingMs=8_000,seatingMs=14_000;
const cleanDelivery="dishwasher-clean-distribution",trash="dishwasher-scrape-waste";
function loaded(route?:WorkRoute){
  return !!(route?.tray || route?.haul) && !route.pickup;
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
      haul.origin={x:point.x,y:point.y,reach:2.35};
      return {stop:task.id,spot:haul.origin,pickup:"trash-can",haul};
    }
    return {stop:"dish-machine",pickup:"dish-machine",haul};
  }
}

function serverRoute(task:Candidate,c:Details,table:string,guests:number):WorkRoute{
  if(task.activity_id==="server-beverage-discovery")return {stop:"service-station"};
  if(task.activity_id!==delivery)return {stop:table};
  const pickup=c.drinkOnly?"service-station":"pass";
  const {drinkId,drinkOnly,includeDrink,menuId,quantity,tomato,extra,servingDetails,omitTomato}=c;
  const contents=trayContents(c,guests);
  // Only the visible contents of a loaded tray travel to clients. Seat
  // targets, conversation cues, and scoring rules remain on the ticket.
  return {stop:pickup,pickup,tray:{id:task.id,
    meal:{menuId,quantity,tomato,extra,side:c.orderSide},
    ctx:{drinkId,drinkOnly,includeDrink,servingDetails,omitTomato,...contents,npcGlasses:contents.drinks.length}}};
}

function workRoute(task:Candidate,c:Details,table:string|null,guests:number,spot?:Station|string):WorkRoute|undefined{
  if(c.guestChallenge || c.practice)return;
  if(typeof spot==="string")return {stop:spot,applianceId:spot};
  if(spot)return {stop:task.id,spot:{x:spot.x,y:spot.y,reach:spot.reach}};
  switch(task.activity_id){
    case "cook-knife-prep":return {stop:"prep"};
    case "cook-heat-control":return {stop:"range"};
    case "chef-plate-inspection":return {stop:"pass"};
    case "host-busser-arrival-dialogue":{
      if(!task.party_id || !table)return {stop:"host-stand"};
      // A human may have selected a different table and released the
      // ticket mid-escort. Continue there without repeating the greeting.
      return {stop:c.escort?table:"host-stand",escort:{partyId:task.party_id}};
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
    case "host-busser-arrival-dialogue":return greetingMs+seatingMs;
    case "server-contextual-greeting":return phase?9_000:20_000;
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
export function needsRelief(task:Candidate,now:number,staffed:boolean){
  const delay=reliefDelay[task.activity_id];
  if(!delay || now-Math.max(task.created_at,task.updated_at)<1000*delay[staffed?1:0])return false;
  const c=JSON.parse(task.context_json);
  return !(c.practice || c.surface || c.guestChallenge || c.reorderStage==="call");
}

export class Coworkers{
  private crews=new Map<string,Map<string,Assistant>>();
  private assignments=new Map<string,Map<string,Assignment>>();
  private blocked=new Map<string,Map<string,number>>();
  private watches=new Map<string,Map<string,Pan>>();
  constructor(private db:Database){}
  close(shift:string){
    this.crews.delete(shift);
    this.assignments.delete(shift);
    this.blocked.delete(shift);
    this.watches.delete(shift);
  }
  roster(shift:string,house:string,slots:Seat[]){
    if(!this.crews.has(shift)){
      const venue=this.db.prepare("SELECT id,is_npc,concept,build_width,build_height FROM restaurants WHERE id=?").get(house);
      this.crews.set(shift,substitutes(venue as Parameters<typeof substitutes>[0],slots));
      this.assignments.set(shift,new Map());
      this.blocked.set(shift,new Map());
    }
    const roster=this.crews.get(shift)!;
    const workers:Worker[]=[];
    const cover=new Map(this.db.prepare("SELECT id,cover_role FROM duty_slots WHERE service_shift_id=? AND cover_role IS NOT NULL")
      .all(shift).map(r=>[String(r.id),String(r.cover_role)]));
    for(const seat of slots){
      if(seat.staffing!=="npc"){this.assignments.get(shift)!.delete(seat.id);continue;}
      const person=roster.get(seat.roleId+"/"+seat.slotIndex);
      const roleId=cover.get(seat.id)??seat.roleId;
      if(person)workers.push({...person,roleId,homeRoleId:seat.roleId,slot:seat.id,
        level:Math.max(1,person.level-(roleId===seat.roleId?0:1))});
    }
    return workers;
  }
  floor(shift:string,house:string){
    const slots=this.db.prepare("SELECT id,role_id roleId,slot_index slotIndex,staffing FROM duty_slots WHERE service_shift_id=?")
      .all(shift) as Seat[];
    const cooking=new Set(this.db.prepare(`SELECT json_extract(context_json,'$.npcSlot') AS slot FROM service_tasks
      WHERE service_shift_id=? AND state='claimed' AND json_extract(context_json,'$.npcPan')=1`).all(shift).map(r=>r.slot));
    return this.roster(shift,house,slots).filter(p=>p.homeRoleId!=="manager")
      .map(p=>{
        const carrying=this.loaded(shift,p.slot),leading=this.leading(shift,p.slot);
        return {...p,busy:cooking.has(p.slot) || carrying || leading,carrying,...(leading?{leading}:{})};
      });
  }
  assign(shift:string,house:string,slot:string,roleId:string){
    const person=this.floor(shift,house).find(p=>p.slot===slot);
    if(!person)throw new ApiError(409,"Choose an NPC on this shift.");
    if(!["server","chef","cook","host-busser","dishwasher"].includes(roleId))throw new ApiError(400,"Choose a floor job.");
    if(this.leading(shift,slot))throw new ApiError(409,"Wait for them to seat the party.");
    if(this.loaded(shift,slot)){
      const haul=this.assignments.get(shift)?.get(slot)?.route?.haul;
      const item=haul?(haul.load?"clean dishes":"trash bag"):"tray";
      throw new ApiError(409,"Wait for them to put down the "+item+".");
    }
    if(person.busy)throw new ApiError(409,"They have food on the grill.");
    if(person.roleId===roleId)throw new ApiError(409,"They are already covering that role.");
    this.db.prepare("UPDATE duty_slots SET cover_role=? WHERE service_shift_id=? AND id=? AND staffing='npc'")
      .run(roleId===person.homeRoleId?null:roleId,shift,slot);
    this.assignments.get(shift)?.delete(slot);
    return {slot,roleId,name:person.name};
  }
  display(shift:string,person:Worker){
    const job=this.assignments.get(shift)?.get(person.slot);
    const route=job?.route;
    const escort=activeEscort(route);
    const hot=this.watches.get(shift)?.get(person.slot);
    if(hot && (hot.turning || !job))return {name:person.name,level:person.level,roleId:person.roleId,
      activityId:hot.turning?"cook-heat-control":null,tableObjectId:null,applianceId:hot.applianceId};
    const haul=job && route?.haul && !route.pickup
      ?route.haul.load?{cleanTaskId:job.id,cleanLoad:route.haul.load}:{trashTaskId:job.id,trashBag:true}
      :undefined;
    return {name:person.name,level:person.level,roleId:person.roleId,activityId:job?.activityId??null,tableObjectId:job?.tableObjectId??null,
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
      if(job.id===id && (loaded(job.route) || activeEscort(job.route)))return true;
    return false;
  }
  takeOver(shift:string,task:string){
    const team=this.assignments.get(shift);
    if(team)for(const [slot,work] of team)if(work.id===task)team.delete(slot);
  }
  // Leave work available until a worker picks up a load or leads a party.
  // Higher skill notices impending deadlines and pickups earlier.
  plan<T extends Candidate>(shift:string,person:Worker,available:T[],now:number,base:(t:T)=>number,at?:(stop:string)=>boolean,
    station?:(t:T,c:Details)=>Station|string|undefined){
    const team=this.assignments.get(shift)!;
    const blocked=this.blocked.get(shift)!;
    for(const [key,until] of blocked)if(now>=until)blocked.delete(key);
    const current=team.get(person.slot);
    const held=available.find(t=>t.id===current?.id);
    if(current && held && held.updated_at<=now && current.until>=held.updated_at){
      const route=current.route;
      if(route && at){
        if(route.applianceId){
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
            if(route.haul){
              route.stop=route.haul.origin?held.id:"dish-machine";
              if(route.haul.origin)route.spot=route.haul.origin;
            }else route.stop=route.tray?.ctx.drinkOnly?"service-station":"pass";
            route.returning=true;
            delete route.waiting;
            return;
          }
          blocked.set(held.id,now+20_000);
          team.delete(person.slot);
          return;
        }
        delete route.waiting;
        route.arrived??=now;
        if(route.escort && route.stop===current.tableObjectId)route.escort.seatingAt??=now;
        if(now-route.arrived<Math.max(2000,route.workMs??0))return;
        if(route.escort && route.stop==="host-stand"){
          route.stop=current.tableObjectId!;
          delete route.arrived;
          route.workMs=workTime(seatingMs,person.level);
          return;
        }
        if(route.returning){
          blocked.set(held.id,now+20_000);
          team.delete(person.slot);
          return;
        }
        if(route.pickup){
          route.stop=route.haul?.destination??current.tableObjectId!;
          delete route.pickup;
          delete route.arrived;
          delete route.spot;
          const place=route.haul?2000+1000*(route.haul.load?.length??1):route.tray?.meal.quantity===2?7000:4000;
          route.workMs=workTime(place,person.level);
          return;
        }
      }
      if(now<current.until)return;
      team.delete(person.slot);
      return held;
    }
    team.delete(person.slot);
    const candidates=available.filter(t=>!blocked.has(t.id) && ![...team.values()].some(a=>a.id===t.id));
    // A pending order eventually outranks a *new* high-priority order.
    // Deliveries outrank another pour while the cooked plate cools.
    const urgency=(t:T)=>t.priority+Math.min(50,Math.max(0,(5*person.level-(t.due_at-now)/1000)*2))
      +Math.max(0,now-(t.created_at??t.updated_at)-45_000)/1500
      +(t.activity_id===delivery?25+person.level*5:0);
    const pick=candidates.sort((a,b)=>urgency(b)-urgency(a)||a.due_at-b.due_at)[0];
    if(!pick)return;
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
    const route=at?carryRoute(this.db,shift,pick,context)
      ??workRoute(pick,context,tableObjectId,Number(table?.size??1),station?.(pick,context)):undefined;
    const duration=workTime(visitMs??base(pick),person.level);
    // The live floor measures actual travel. Count only the work at each
    // stop, including any menus still owed after a player hands off.
    if(route?.escort){
      const prior=context.escort as Escort|undefined;
      const remaining=prior?seatingMs*(1-prior.menus.length/Number(table?.size??1)):greetingMs;
      route.workMs=workTime(remaining,person.level);
    }else if(route)route.workMs=route.pickup?workTime(route.haul || context.drinkOnly?3000:6000,person.level):duration;
    team.set(person.slot,{id:pick.id,activityId:pick.activity_id,tableObjectId,...(route?{route}:{}),
      // The first input interval has already passed before the worker can
      // act. Count it once, even when the last simulation tick ran late.
      until:Math.max(now-1000,pick.updated_at)+(route?0:duration)});
  }
}
