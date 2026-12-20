import type {Database,Snapshot} from "./types.js";
import type {LiveService} from "./live-service.js";
import {forObserver} from "./perception.js";
import {serverTiming} from "./server-timing.js";
import {reportFailure} from "./server-errors.js";

// Derive this once from the raw frame, never from a subscriber's view.
// Use the ordinary visibility filters with no worker identity, then retain
// only task fields needed for visible grill, tray, ticket and sound effects.
export function diningRoom(db:Database,frame:Snapshot):Snapshot{
  const {protocol,kitchen,cleanup,busTubs,sanitation,friendGrowth,specialReviews,visitorReviews,
    shift,restaurant,layout,dutySlots,trainingTables,presences,incidents,serverTime,version}=frame;
  const visible=forObserver(db,frame,"");
  const tasks=visible.tasks.flatMap(t=>{
    const {id,partyId,activityId,challengeKind,claimedByCharacterId,state,phaseIndex}=t;
    const {panActive,panArt,drinkOnly}=t.context as Record<string,unknown>;
    if(!panActive && challengeKind!=="sear" && challengeKind!=="tray" &&
       activityId!=="cook-heat-control" && activityId!=="server-delivery-seat-match")return [];
    return [{id,partyId,activityId,challengeKind,claimedByCharacterId,state,phaseIndex,
      context:{panActive,panArt,drinkOnly}}];
  });
  return {protocol,kitchen,cleanup,...(busTubs && {busTubs}),...(sanitation && {sanitation}),
    ...(friendGrowth && {friendGrowth}),...(specialReviews && {specialReviews}),visitorReviews,
    shift,restaurant,layout,dutySlots,trainingTables,presences,incidents,serverTime,version,
    parties:visible.parties,tasks};
}

// Only the menu can carry over, and only for this socket's own party.
// Rebuild the choices, order window, wallet and messages every time.
export function dinerView(live:LiveService,frame:Snapshot,id:string,knownMenu?:string){
  const own=frame.parties.filter(p=>guestIds(p).includes(id));
  const ownTasks=own.length?frame.tasks.filter(t=>own.some(p=>p.id===t.partyId)):[];
  const {parties,tasks,social,visit}=live.view({...frame,parties:own,tasks:ownTasks},id,"dinerView",knownMenu);
  if(knownMenu && visit?.partyId===knownMenu){
    delete visit.menu;
    visit.reuseMenu=true;
  }
  return {type:"diner",shiftId:frame.shift.id,serverTime:frame.serverTime,data:{parties,tasks,social,visit}};
}

type Location={id:string,x:number,y:number,guest:boolean,seated:boolean};
function guestIds(p:Snapshot["parties"][number]){
  if(Array.isArray(p.guestSeats))return p.guestSeats.map(m=>String(m.characterId));
  return p.guestCharacterId?[String(p.guestCharacterId)]:[];
}
type Angle=[id:string,yaw:number,pitch:number];
type Roster=Map<string,{row:Record<string,unknown>,appearance:string,motion:string,key:number}>;
type State={kind:string;generation?:number;diningGeneration?:number;batch:boolean;lastLook:number;awaiting?:boolean};
const reach=14;

// A seated guest's movement row may refer to the aisle. Use the actual table while
// seated. No client-supplied observer list or position enters the relay.
export function occupants(frame:Snapshot){
  const objects=(frame.layout.objects??[]) as {id:string,x:number,y:number,width?:number,height?:number}[];
  const byId=new Map(objects.map(o=>[o.id,o]));
  const seats=new Map(frame.parties.flatMap(p=>p.guestCharacterId && p.state!=="waiting"?
    guestIds(p).map(id=>[id,byId.get(String(p.tableObjectId))] as const):[]));
  return frame.presences.map(p=>{
    const id=String(p.characterId),guest=p.kind==="guest",table=guest && !p.awayFromTable?seats.get(id):undefined;
    return {id,guest,seated:!!table,x:table?table.x+(table.width??1)/2:Number(p.x),
      y:table?table.y+(table.height??1)/2:Number(p.y)};
  });
}

// Cosmetic head turns only. Tick actions, chat, acknowledgements and
// employee positions use the regular authoritative paths.
export function sightLines(people:Location[]){
  const grid=new Map<number,Location[]>(), result=new Map<string,string[]>();
  const cell=(p:Location)=>Math.floor(p.x/reach)+Math.floor(p.y/reach)*10000;
  for(const person of people){
    const key=cell(person);
    let bucket=grid.get(key);
    if(!bucket)grid.set(key,bucket=[]);
    bucket.push(person);
  }
  for(const person of people){
    const center=cell(person),near:{id:string,d:number,guest:boolean}[]=[];
    for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++){
      for(const other of grid.get(center+i+j*10000)??[]){
        if(person===other || (person.guest && other.guest && (person.seated || other.seated)))continue;
        const d=(person.x-other.x)**2+(person.y-other.y)**2;
        if(d<=reach*reach)near.push({id:other.id,d,guest:other.guest});
      }
    }
    near.sort((a,b)=>a.d-b.d);
    // Reserve space for coworkers even when standing between two big parties.
    const first=near.filter(x=>!x.guest).slice(0,8);
    const ids=new Set(first.map(x=>x.id));
    for(const p of near){if(ids.size===16)break;ids.add(p.id);}
    result.set(person.id,[...ids]);
  }
  return result;
}

// Cached for a single room, advanced only on periodic broadcasts. A new or
// lagging client must get a complete baseline before receiving differences.
export class RoomTraffic<T> {
  readonly members=new Map<T,State>();
  private coordinates:Location[]=[];
  private nearby:Map<string,string[]>|undefined;
  private pending=new Map<T,Angle>();
  private roster:Roster=new Map();
  private nextKey=1;
  private keyedChanges:Record<string,unknown>[]=[];
  private generation=0;
  private changes:Record<string,unknown>[]=[];
  private removed:string[]=[];
  private timer?:NodeJS.Timeout|undefined;
  private diningRows?:{generation:number;wire:string[][];changes:Record<string,unknown>}|undefined;

  refresh(frame:Snapshot){
    this.coordinates=occupants(frame);
    this.nearby=undefined;
    const prior=this.roster;
    this.generation++;
    this.roster=new Map();
    this.changes=[];
    this.keyedChanges=[];
    for(const row of frame.presences){
      const id=String(row.characterId);
      const {x,y,directionX,directionY,moveSeq,movePath,...fixed}=row;
      const appearance=JSON.stringify(fixed);
      const motion=JSON.stringify([x,y,directionX,directionY,moveSeq,movePath]);
      const last=prior.get(id);
      if(last?.appearance===appearance && last.motion===motion)this.roster.set(id,last);
      else{
        // Never recycle a key. A late packet after a departure must not
        // animate someone else, even if that socket missed a roster update.
        const key=last?.key??this.nextKey++;
        const tagged={...row,poseKey:key};
        this.roster.set(id,{row:tagged,appearance,motion,key});
        // A motion upsert always replaces the entire path, including when
        // it expires. A uniform, role or equipment change sends a full row.
        this.keyedChanges.push(last?.appearance===appearance?
          {poseKey:key,x,y,directionX,directionY,moveSeq,movePath}:tagged);
        this.changes.push(row);
      }
    }
    this.removed=[...prior.keys()].filter(id=>!this.roster.has(id));
  }

  keyedRoster(){return Array.from(this.roster.values(),entry=>entry.row);}

  project(peer:T,view:Snapshot,keys=false){
    const state=this.members.get(peer);
    if(!state)return view;
    const incremental=state.generation===this.generation-1;
    state.generation=this.generation;
    if(!incremental)return keys?{...view,presences:this.keyedRoster()}:view;
    return {...view,presences:keys?this.keyedChanges:this.changes,rosterRemoved:this.removed};
  }

  // Four decimal places in radians are finer than a screen pixel. Leave
  // action inputs, authoritative headings and legacy sockets untouched.
  poses(peer:T,angles:Angle[]){
    if(this.members.get(peer)?.generation!==this.generation)return;
    const values:number[]=[];
    for(const [id,yaw,pitch] of angles){
      const row=this.roster.get(id);
      if(!row)return; // Newly subscribed, awaiting the first periodic frame.
      values.push(row.key,Math.round(yaw*10000),Math.round(pitch*10000));
    }
    return values;
  }

  // Compare only public rows. Same index and identical bytes imply the
  // same ID and contents. Moves, insertions and removals retain wire order.
  // A skipped, changed-layout or first frame always gets complete rows.
  diningPatch(peer:T,view:Snapshot){
    const state=this.members.get(peer)!;
    const previous=this.diningRows;
    if(previous?.generation!==this.generation){
      const changes:Record<string,unknown>={};
      const wire=(["parties","dutySlots"] as const).map((key,i)=>{
        const rows=view[key];
        const encoded=rows.map(row=>JSON.stringify(row));
        changes[key]=rows.map((row,j)=>previous?.wire[i]?.[j]===encoded[j]?null:row);
        return encoded;
      });
      this.diningRows={generation:this.generation,wire,changes};
    }
    const generation=this.generation;
    const incremental=state.diningGeneration===generation-1;
    state.diningGeneration=generation;
    return incremental?{generation,base:generation-1,...this.diningRows!.changes}:{generation};
  }
  // Reserve the replacement socket immediately so a closing connection
  // cannot release its station. It receives no deltas before its baseline.
  reserve(peer:T){
    this.pending.delete(peer);
    const state:State={kind:"",batch:false,lastLook:-Infinity,awaiting:true};
    this.members.set(peer,state);
    return state;
  }
  join(peer:T,frame:Snapshot,id:string,batch:boolean){
    this.pending.delete(peer);
    this.coordinates=occupants(frame);
    this.nearby=undefined;
    this.members.set(peer,{kind:String(frame.presences.find(p=>p.characterId===id)?.kind),batch,lastLook:-Infinity});
  }

  look(peer:T,angle:Angle,now:number,active:()=>Map<T,string>,send:(peer:T,data:Angle[],batch:boolean)=>void,
       delayMs=90){
    const source=this.members.get(peer);
    if(!source || source.awaiting || (source.kind==="guest" && now-source.lastLook<400))return;
    source.lastLook=now;
    this.pending.delete(peer);
    this.pending.set(peer,angle);
    if(this.timer)return;
    this.timer=setTimeout(()=>{
      this.timer=undefined;
      try{
        serverTiming.measure("looks",()=>{
          // Bind each angle to the actual sending connection. A second
          // login as the same character cannot validate a revoked sender.
          const watchers=active(),angles=new Map<string,Angle>();
          for(const [socket,value] of this.pending){
            if(watchers.get(socket)===value[0])angles.set(value[0],value);
          }
          if(!angles.size)return;
          this.nearby??=sightLines(this.coordinates);
          for(const [socket,id] of watchers){
            const changes:Angle[]=[];
            for(const target of this.nearby.get(id)??[]){
              const value=angles.get(target);
              if(value)changes.push(value);
            }
            if(changes.length)send(socket,changes,this.members.get(socket)!.batch);
          }
        });
      }catch(error){
        reportFailure("ws.looks",error);
      }finally{
        this.pending.clear();
      }
    },delayMs);
    this.timer.unref();
  }
  leave(peer:T){
    this.pending.delete(peer);
    this.members.delete(peer);
    if(!this.members.size)this.close();
  }
  close(){
    clearTimeout(this.timer);
    this.timer=undefined;
    this.pending.clear();
    this.members.clear();
  }
}
