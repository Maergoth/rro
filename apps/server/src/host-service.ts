import { ApiError, type Database,type FurnitureDefinition,type Snapshot } from "./types.js";
import type {ContentRegistry} from "./content.js";
import {servicePositions} from "./movement.js";
import {stairFootprint,type CommercialSite} from "./commercial-site-record.js";
import {STOREY} from "./commercial-walk.js";
import {unloadSettings} from "./dishware.js";
import {freeTables,floorAccess} from "./floor-visits.js";
import {getLayout} from "./layout-service.js";
import {chairLoss,dirtyTable,useStation,wipeStation} from "./sanitation.js";
import {addCovers,collectCovers} from "./cleanup.js";
import {transaction} from "./database.js";
import {blockedTables} from "./table-blocks.js";
import {barSections,counterId,expandStools} from "./dining-tables.js";
import type {HostQuestion,MoveOffer} from "./host-hospitality.js";

type Table=ReturnType<typeof freeTables>[number];
type Choice={table:string,capacity:number,object:string,dirty:boolean,dirtyTable?:boolean,code?:number,members?:Table[]};
export type Seating={guests:number,capacity:number,table:string,choices?:Choice[],canDecline?:boolean,
  question?:HostQuestion,move?:MoveOffer};

// Cumulative walk-in frequencies in ten thousand draws. Explicit parties,
// group reservations and opening lines keep their chosen size.
const walkInSizes=[1800,5600,7200,9150,9500,9750,9850,9920,9950,9970,9980,9990,9994,9997,9999,10000];
export function walkInPartySize(roll:number){
  const draw=Math.min(9999,Math.floor(roll*10000));
  return 1+walkInSizes.findIndex(limit=>draw<limit);
}

// Offsets in millimeters from the place setting, in room axes. A clumsy
// placement is a completed handoff too. Keep it for the next host to see.
export type MenuDrop={seat:number,x:number,z:number,at:number,early:boolean};
export type Escort={ledAt:number,table:string,sittingAt?:number[],menus:MenuDrop[]};

export function sitDown(guests:number,now:number){
  let at=now+1850;
  return Array.from({length:guests},()=>at+=500+Math.floor(Math.random()*850));
}

export function giveMenu(escort:Escort,input:unknown,now:number){
  const times=escort.sittingAt;
  if(!times || !Array.isArray(input) || input.length!==4)throw new ApiError(409,"Bring the party to the table first.");
  const [seat,x,z,seated]=input;
  if(![seat,x,z].every(Number.isSafeInteger) || seat<0 || seat>=times.length || Math.hypot(x,z)>16000 ||
      typeof seated!=="boolean" || escort.menus.some(m=>m.seat===seat))
    throw new ApiError(400,"Choose an unserved guest.");
  escort.menus.push({seat,x,z,at:now,early:!seated || now<times[seat]!});
  if(escort.menus.length<times.length)return;
  let early=0,far=0;
  const cost=escort.menus.reduce((sum,m)=>{
    const distance=Math.hypot(m.x,m.z);
    if(m.early)early++;
    if(distance>245)far++;
    // A hand's width and a few seconds of grace. Allow a host working a
    // long table to catch up. Never make a stack in the middle optimal.
    const reach=Math.min(44,Math.max(0,distance-85)*.13);
    const wait=m.early?39:Math.min(24,Math.max(0,m.at-times[m.seat]!-5500)*.002);
    return sum+wait+reach;
  },0)/times.length;
  return {success:cost<20,modifier:8-Math.round(cost),softened:false,
    outcome:early>0?"Guests were still sitting down.":far>0?"Guests had to reach for their menus.":
      cost>=20?"Guests waited for their menus.":"Menus within reach."};
}
export type Turnover={table:string,guests:number,covers:number,spotless:boolean,piles?:number[],prebus?:boolean};

type Plan={width:number,site?:CommercialSite,objects:{id:string,x:number,y:number,level?:number,rotation:number,definitionId:string,width:number,height:number}[],
  cells:{x:number,y:number,walkable:number,roomTag:string}[],walls:{x:number,y:number,edge:string}[]};
const capacity=(tables:Table[])=>tables.reduce((sum,t)=>sum+t.seats,0);
export function tableLabel(tables:Table[]){return tables.map(t=>t.label).join("+")}

// Only a short, clear strip of the same dining room can link tables. A door
// lets guests pass through a wall, but cannot turn it into one dining room.
export function tableGroups(layout:Snapshot["layout"],furniture:ReadonlyMap<string,FurnitureDefinition>,
  open:Table[],size:number,limit=8):Table[][]{
  if(size<1 || size>16 || limit<1)return [];
  const single=open.filter(t=>t.seats>=size).map(t=>[t]);
  if(size===1 || limit<2 || capacity(open)<size)return single;
  const {width,site}=layout as Plan;
  const objects=servicePositions((layout as Plan).objects,layout.tableSlides);
  // Counter guests sit together along the rail. Never join a row of stools
  // across an aisle to a freestanding table or around a corner.
  const counter=new Map(objects.filter(o=>barSections.has(o.definitionId)).map(o=>[o.id,o.rotation]));
  if(single.length && !counter.size)return single;
  if(single.length)open=open.filter(t=>counter.has(counterId(t.tableObjectId)));
  if(capacity(open)<size)return single;
  const cell=(x:number,y:number)=>x+width*y;
  const decks=[layout as Plan,...site?.upper??[]].map(({cells,walls},level)=>{
    const floor=new Map(cells.filter(c=>c.walkable).map(c=>[cell(c.x,c.y),c.roomTag]));
    const blocked=stairFootprint({site},width,level),edges=new Set<string>();
    for(const {x,y,edge} of walls){
      const n=cell(x,y),m=n+(edge==="east"?1:edge==="west"?-1:edge==="south"?width:-width);
      edges.add(n+":"+m);edges.add(m+":"+n);
    }
    return {floor,blocked,edges};
  });
  const bounds=new Map<string,{x:number,y:number,w:number,h:number,level:number,fixed:boolean}>();
  for(const o of objects){
    const d=furniture.get(o.definitionId);if(!d)continue;
    const w=o.rotation%180?d.height:d.width,h=o.rotation%180?d.width:d.height;
    const level=o.level??0,deck=decks[level];
    if(!deck)continue;
    bounds.set(o.id,{x:o.x,y:o.y,w,h,level,fixed:/booth|banquette/.test(o.definitionId)});
    for(let y=o.y;y<o.y+h;y++)for(let x=o.x;x<o.x+w;x++)deck.blocked.add(cell(x,y));
  }
  function adjacent(a:Table,b:Table){
    const left=counterId(a.tableObjectId),right=counterId(b.tableObjectId);
    const l=bounds.get(left),r=bounds.get(right);
    if(!l || !r || l.level!==r.level)return false;
    const {floor,blocked,edges}=decks[l.level]!;
    if(counter.has(left) || counter.has(right)){
      const turn=counter.get(left);
      if(turn===undefined || turn!==counter.get(right))return false;
      if(left===right)return true;
      if(turn%180 ? l.x!==r.x || (l.y+l.h!==r.y && r.y+r.h!==l.y)
                  : l.y!==r.y || (l.x+l.w!==r.x && r.x+r.w!==l.x))return false;
      // Only the neighbouring ends of two modules touch.
      const along=(turn%180?l.y<r.y:l.x<r.x)!==(turn>=180);
      if((turn%180?l.h:l.w)===3 && (a.tableObjectId!==left)!==along)return false;
      if((turn%180?r.h:r.w)===3 && (b.tableObjectId!==right)===along)return false;
    }
    const area=floor.get(cell(l.x,l.y));
    if(!area || area!==floor.get(cell(r.x,r.y)) || ["kitchen","storage"].includes(area))return false;
    for(const horizontal of [true,false]){
      const [x1,y1,w1,h1]=horizontal?[l.x,l.y,l.w,l.h] as const:[l.y,l.x,l.h,l.w] as const;
      const [x2,y2,w2,h2]=horizontal?[r.x,r.y,r.w,r.h] as const:[r.y,r.x,r.h,r.w] as const;
      const from=Math.min(x1+w1,x2+w2),to=Math.max(x1,x2);
      const lo=Math.max(y1,y2),hi=Math.min(y1+h1,y2+h2);
      if(to<from || to-from>3 || lo>=hi)continue;
      for(let j=lo;j<hi;j++)for(let i=from;i<=to;i++){
        const n=horizontal?cell(i,j):cell(j,i);
        if(edges.has((n-(horizontal?1:width))+":"+n) || floor.get(n)!==area || i<to && blocked.has(n))return false;
      }
      return true;
    }
    return false;
  }
  // Grow a connected block from each seed, preferring a tight fit. At most
  // one fixed bench can anchor a block. Nothing moves through another group.
  const linked=new Map(open.map(a=>[a,open.filter(b=>b!==a && adjacent(a,b))]));
  const fixed=(t:Table)=>bounds.get(t.tableObjectId)?.fixed;
  const groups=new Map<string,Table[]>();
  for(const seed of open){
    const members=[seed];
    while(capacity(members)<size && members.length<limit){
      const left=size-capacity(members);
      const next=members.flatMap(t=>linked.get(t)!).filter(t=>!members.includes(t) && !(fixed(t) && members.some(fixed)))
        .sort((a,b)=>Math.abs(left-a.seats)-Math.abs(left-b.seats))[0];
      if(!next)break;
      members.push(next);
    }
    if(capacity(members)<size)continue;
    const key=members.map(t=>t.label).sort().join("+");
    if(!groups.has(key))groups.set(key,members);
  }
  return [...single,...[...groups.values()].sort((a,b)=>a.length-b.length || capacity(a)-capacity(b))];
}

export function partyTables(db:Database,party:string){
  return db.prepare("SELECT * FROM party_group_tables WHERE party_id=? ORDER BY ordinal").all(party)
    .flatMap(row=>expandStools(String(row.object_id),String(row.table_label),Number(row.seats),!!row.second_stool));
}

// A blocked eight-top must not hide a join of two open four-tops. Form
// the house's recommendations first, then retain alternatives for players.
export function hostGroups(layout:Snapshot["layout"],furniture:ReadonlyMap<string,FurnitureDefinition>,
  open:Table[],size:number,limit:number,blocked:Set<string>){
  const options=tableGroups(layout,furniture,open,size,limit);
  if(!blocked.size)return options;
  const allowed=tableGroups(layout,furniture,open.filter(t=>!blocked.has(t.tableObjectId)),size,limit);
  return [...allowed,...options.filter(group=>group.some(t=>blocked.has(t.tableObjectId)))];
}

export function reserveGroup(db:Database,party:string,members:Table[]){
  db.prepare("DELETE FROM party_group_tables WHERE party_id=?").run(party);
  if(members.length===1 && counterId(members[0]!.tableObjectId)===members[0]!.tableObjectId)return;
  const add=db.prepare("INSERT INTO party_group_tables(party_id,ordinal,object_id,table_label,seats,second_stool) VALUES(?,?,?,?,?,?)");
  const grouped=new Map<string,Table[]>();
  for(const t of members){
    const key=counterId(t.tableObjectId);
    grouped.set(key,[...grouped.get(key)??[],t]);
  }
  let i=0;
  for(const [id,rows] of grouped)add.run(party,i++,id,tableLabel(rows),capacity(rows),Number(id!==rows[0]!.tableObjectId));
}

// Chairs on these models run down both long sides. Push their free ends
// together only when the resulting row keeps every table accessible.
// Fixed benches and incompatible end tables stay in their reserved bays.
export function joinRows(db:Database,reg:ContentRegistry,party:string,shift:string){
  const rows=partyTables(db,party);
  if(rows.length<2)return;
  const house=String(db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)!.restaurant_id);
  const layout=getLayout(db,reg,house,false);
  const {width,site,objects}=layout as Plan;
  const moving=new Set(rows.map(t=>t.tableObjectId));
  const positions=servicePositions(objects,layout.tableSlides);
  const slides=layout.tableSlides as {id:string,x:number,y:number}[];
  const fixtures=positions.filter(o=>moving.has(o.id) && ["table-two","table-four"].includes(o.definitionId));
  if(fixtures.length<2)return;
  const level=fixtures[0]!.level??0;
  const deck=level?site?.upper[level-1]:layout as Plan;
  if(!deck || fixtures.some(o=>(o.level??0)!==level))return;
  const {cells,walls}=deck;
  const obstacles=[...positions,...objects].filter(o=>(o.level??0)===level);
  const add=db.prepare("INSERT OR IGNORE INTO party_table_slides(party_id,object_id,x,y) VALUES(?,?,?,?)");
  const workers=db.prepare(`SELECT position_x x,position_y y FROM shift_presences
    WHERE service_shift_id=? AND left_at IS NULL AND abs(elevation-?)<0.5`).all(shift,level*STOREY);
  const safe=new Set(cells.filter(c=>c.roomTag==="dining" && c.walkable).map(c=>c.y*width+c.x));
  for(const cell of stairFootprint({site},width,level))safe.delete(cell);
  for(const w of walls){
    const i=w.y*width+w.x;
    safe.delete(i);safe.delete(i+(w.edge==="east"?1:w.edge==="west"?-1:w.edge==="south"?width:-width));
  }
  // Joining three in a line strands the middle table behind seated guests.
  // Pair the free ends, preserving access to all other tables and controls.
  layout.walkToWork=true;
  const access=floorAccess(layout,reg.furnitureById)?.interactionPoints??{};
  const available=Object.keys(access).filter(id=>access[id]!.length);
  for(const turned of [false,true]){
    const along=(o:Plan["objects"][number])=>turned?o.x:o.y;
    const across=(o:Plan["objects"][number])=>turned?o.y:o.x;
    const tables=fixtures.filter(o=>!!(o.rotation%180)===turned).sort((a,b)=>along(a)-along(b));
    while(tables.length){
      const a=tables.shift()!;
      for(const b of [...tables]){
        if(across(b)!==across(a) || b.definitionId!==a.definitionId || b.width!==a.width || along(b)-along(a)>5)continue;
        const lo=along(a)+2,hi=along(b);
        const cross=across(a),span=a.width;
        const x1=turned?lo:cross,x2=turned?hi:cross+span;
        const y1=turned?cross:lo,y2=turned?cross+span:hi;
        let clear=true;
        for(let y=y1;y<y2;y++)for(let x=x1;x<x2;x++)if(!safe.has(y*width+x))clear=false;
        if(!clear || workers.some(w=>Number(w.x)>x1-.2 && Number(w.x)<x2+.2 && Number(w.y)>y1-.2 && Number(w.y)<y2+.2))continue;
        if(obstacles.some(o=>{
          const def=o;
          return o.x<x2 && o.y<y2 && o.x+(o.rotation%180?def.height:def.width)>x1 &&
            o.y+(o.rotation%180?def.width:def.height)>y1;
        }))continue;
        const start=Math.floor((along(a)+along(b))/2)-1;
        const candidates=[a,b].map((o,i)=>({id:o.id,x:turned?start+2*i:o.x,y:turned?o.y:start+2*i}));
        const moved=floorAccess({...layout,tableSlides:[...slides,...candidates]},reg.furnitureById);
        if(available.some(id=>!moved?.interactionPoints[id]?.length))continue;
        for(const location of candidates){
          add.run(party,location.id,location.x,location.y);
          slides.push(location);
        }
        tables.splice(tables.indexOf(b),1);
        break;
      }
    }
  }
}

// Only persist a mess between parties. A finished wipe also clears any
// older tabletop job hidden while this party occupied its reservation.
export function turnTables(db:Database,party:string,house:string,fallback:Table,offer:Parameters<typeof useStation>[3],reset:"clean"|"missed"|"unused"){
  const tables=partyTables(db,party);
  let guests=fallback.seats;
  for(const t of tables.length?tables:[fallback]){
    if(guests<=0)break;
    const physical=counterId(t.tableObjectId);
    useStation(db,house,`chairs:${physical}`,offer,Math.min(guests,t.seats),t.label);
    const surface=`table:${physical}` as const;
    if(reset==="missed")useStation(db,house,surface,offer,1,t.label);
    if(reset==="clean" && dirtyTable(db,house,physical)){
      wipeStation(db,house,surface);
      db.prepare(`UPDATE service_tasks SET state='expired',updated_at=?
        WHERE service_shift_id=(SELECT service_shift_id FROM parties WHERE id=?)
          AND state='open' AND json_extract(context_json,'$.surface')=?`).run(Date.now(),party,surface);
    }
    guests-=t.seats;
  }
}

// The provisional reservation prevents two arrivals consuming the same
// table. The choice travels with the final menu placement.
export function tableChoices(db:Database,house:string,guests:number,options:Table[][]):Seating {
  const choices=options.map(members=>{
    const table=tableLabel(members);
    const code=members.length===1?Number(table.slice(1)):
      -1-[...table].reduce((v,ch)=>(v*31+ch.charCodeAt(0))%1_000_000_007,0);
    const tabletop=members.some(t=>dirtyTable(db,house,counterId(t.tableObjectId)));
    return {table,capacity:Math.min(16,capacity(members)),code,members,object:members[0]!.tableObjectId,
      ...(tabletop?{dirtyTable:true}:{}),dirty:tabletop || members.some(t=>chairLoss(db,house,counterId(t.tableObjectId))>0)};
  });
  return {table:choices[0]!.table,capacity:choices[0]!.capacity,guests,choices};
}

// A paired counter is a single piece of furniture but can spend two
// reservations. Do not let an incoming group bypass the paced limit.
export function occupiedTables(db:Database,shift:string){
  return Number(db.prepare(`SELECT COALESCE(SUM(CASE WHEN instr(g.table_label,'+')>0 THEN 2 ELSE 1 END),0) n
    FROM parties p LEFT JOIN party_group_tables g ON g.party_id=p.id
    WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'`).get(shift)!.n);
}
function reservationLimit(db:Database,shift:string,booked:number,available:number){
  const limit=Number(db.prepare("SELECT seating_limit FROM service_shifts WHERE id=?").get(shift)!.seating_limit);
  return limit===8?available:booked+Math.max(0,limit-occupiedTables(db,shift));
}
export function refreshTables(db:Database,registry:ContentRegistry,shift:string,house:string,seating:Seating){
  const first=seating.choices?.[0];
  if(!first)return seating;
  const layout=getLayout(db,registry,house,false);
  const available=freeTables(db,shift,layout,registry.furnitureById);
  const booked=first.members??[{label:first.table,seats:first.capacity,tableObjectId:first.object}];
  const open=[...booked,...available];
  const options=hostGroups(layout,registry.furnitureById,open,seating.guests,
    reservationLimit(db,shift,booked.length,open.length),blockedTables(db,shift));
  const key=(group:Table[])=>group.map(t=>t.tableObjectId).sort().join("+");
  return tableChoices(db,house,seating.guests,[booked,...options.filter(g=>key(g)!==key(booked))]);
}

export function readSeating(seating:Seating,inputs:unknown){
  if(!Array.isArray(inputs))throw new ApiError(400,"Choose a table and set the menus.");
  const changed=seating.choices && inputs.length===seating.guests+1;
  const seats=changed?inputs.slice(1):inputs;
  const choice=changed?seating.choices!.find(t=>t.code!==undefined?t.code===inputs[0]:t.table==="T"+inputs[0]):undefined;
  if(changed && (!Number.isSafeInteger(inputs[0]) || !choice || choice.capacity<seating.guests))
    throw new ApiError(409,"That table has been taken. Choose an available table.");
  if(seats.length!==seating.guests || new Set(seats).size!==seating.guests ||
     seats.some(n=>!Number.isInteger(n) || n<0 || n>=(choice?.capacity??seating.capacity)))
    throw new ApiError(400,"Set one menu per guest at a different seat.");
  return choice;
}

// Called inside the action transaction, before seat comfort and chair wear.
export function seatParty(db:Database,registry:ContentRegistry,shift:string,house:string,party:string,seating:Seating,inputs:unknown){
  const pick=readSeating(seating,inputs);
  if(!pick || pick.table===seating.table)return;
  const fresh=refreshTables(db,registry,shift,house,seating).choices;
  if(!fresh?.some(t=>t.table===pick.table && t.object===pick.object && t.capacity===pick.capacity && (!pick.members || t.members?.every((a,i)=>a.tableObjectId===pick.members![i]?.tableObjectId))))
    throw new ApiError(409,"That table just filled. Reopen the ticket to choose another.");
  bindTable(db,shift,party,pick);
  Object.assign(seating,{table:pick.table,capacity:pick.capacity});
}

function bindTable(db:Database,shift:string,party:string,pick:Choice){
  if(!db.prepare("UPDATE parties SET table_label=? WHERE id=? AND service_shift_id=? AND state='waiting' AND departed_at IS NULL")
    .run(pick.table,party,shift).changes)throw new ApiError(409,"This party is no longer waiting.");
  db.prepare("UPDATE party_tables SET object_id=? WHERE party_id=?").run(counterId(pick.object),party);
  if(pick.members)reserveGroup(db,party,pick.members);
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.table',?) WHERE party_id=? AND guest_voice IS NOT NULL")
    .run(pick.table,party);
}

// The first proposal reserves capacity, not a decision. A block placed after
// admission can affect any member of the group. Leave a party waiting for a
// human host when no alternative fits, without consuming a second reservation.
export function npcReservation(db:Database,registry:ContentRegistry,shift:string,house:string,
  task:{id:string,party_id:string,context_json:string},blocked:Set<string>,
  cache:{layout?:Snapshot["layout"],available?:Table[]}={}){
  const context=JSON.parse(task.context_json);
  const seating=context.seating as Seating|undefined;
  if(!seating || context.escort || context.practice || context.guestChallenge)return "ready";
  const choice=seating.choices?.[0];
  let booked=choice?.members;
  if(!booked?.length){
    booked=partyTables(db,task.party_id);
    if(!booked.length){
      const row=db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(task.party_id);
      if(!row)return "wait";
      booked=[{tableObjectId:String(row.object_id),label:seating.table,seats:seating.capacity}];
    }
  }
  if(!booked.some(t=>blocked.has(t.tableObjectId)))return "ready";
  // Several waiting groups can need a replacement on the same tick. Scan
  // the free floor once until a reservation actually changes.
  const layout=cache.layout??=getLayout(db,registry,house,false);
  cache.available??=freeTables(db,shift,layout,registry.furnitureById).filter(t=>!blocked.has(t.tableObjectId));
  const open=booked.filter(t=>!blocked.has(t.tableObjectId)).concat(cache.available).sort((a,b)=>a.seats-b.seats);
  if(capacity(open)<seating.guests)return "wait";
  // At a paced door count the held group only once when replacing a single
  // table with a join. Pausing new admissions doesn't cancel a reservation.
  const [group]=tableGroups(layout,registry.furnitureById,open,seating.guests,reservationLimit(db,shift,booked.length,open.length));
  if(!group)return "wait";
  const replacement=tableChoices(db,house,seating.guests,[group]);
  Object.assign(seating,replacement);
  const updated=JSON.stringify(context);
  transaction(db,()=>{
    bindTable(db,shift,task.party_id,replacement.choices![0]!);
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(updated,task.id);
  });
  task.context_json=updated;
  delete cache.available;
  return "moved";
}

export function finishedPlaces(guests:number,covers:number){
  return Array.from({length:Math.min(covers,guests)},(_,i)=>i);
}

export const PREBUS="host-busser-prebus-circuit";
// The first opportunity is a finished appetizer while the mains come off
// the grill. Later, early finishers leave at least one diner still eating.
export function prebusOffer(db:Database,party:string,course:"starter"|"main"){
  const row=db.prepare(`SELECT size,table_label,unbussed_covers FROM parties WHERE id=? AND departed_at IS NULL
    AND state<>'walked-out' AND party_kind='npc' AND special_guest<>'friend' AND unbussed_covers>0`).get(party);
  if(!row)return;
  if(db.prepare(`SELECT 1 FROM service_tasks WHERE activity_id=? AND json_extract(context_json,'$.prebus.party')=?
    AND (json_extract(context_json,'$.prebus.course')=? OR state IN ('open','claimed','dining'))`).get(PREBUS,party,course))return;
  const guests=Number(row.size);
  const covers=Math.min(Number(row.unbussed_covers),guests)-(course==="starter"?0:1);
  if(covers<=0)return;
  const offset=party.charCodeAt(party.length-1)%guests;
  const piles=finishedPlaces(guests,covers).map(i=>(offset+i)%guests);
  return {prebus:{party,course},turnover:{prebus:true,table:String(row.table_label),guests,covers,piles,spotless:false}};
}

// Move only finished place settings. A subsequent delivery can have added
// fresh food since this opportunity opened. It must stay at the table.
export function takeFinished(db:Database,shift:string,party:string,covers:number,worker?:string|null){
  const changed=db.prepare(`UPDATE parties SET unbussed_covers=unbussed_covers-?
    WHERE service_shift_id=? AND id=? AND departed_at IS NULL AND state<>'walked-out'
    AND special_guest<>'friend' AND unbussed_covers>=?`).run(covers,shift,party,covers);
  if(!changed.changes)throw new ApiError(409,"This table has already been cleared.");
  collectCovers(db,shift,party,covers,worker);
  return 2*covers;
}

export type BusTub={workerId:string,partyId:string,table:string,covers:number,pieces:number};
export function carriedDishes(db:Database,shift:string){
  return db.prepare(`SELECT t.character_id AS workerId,t.party_id AS partyId,p.table_label AS [table],
    t.covers,2*t.covers AS pieces FROM shift_bus_tubs t JOIN parties p ON p.id=t.party_id
    WHERE t.shift_id=? ORDER BY t.rowid`).all(shift) as BusTub[];
}

export function dropDishes(db:Database,shift:string,worker:string){
  const tubs=db.prepare("DELETE FROM shift_bus_tubs WHERE shift_id=? AND character_id=? RETURNING covers").all(shift,worker);
  const covers=tubs.reduce((n,row)=>n+Number(row.covers),0);
  if(!covers)throw new ApiError(409,"You aren't carrying any dishes.");
  unloadSettings(db,shift,worker);
  addCovers(db,shift,covers);
  return covers*2;
}
