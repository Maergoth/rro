import {checkSpots, walkPath, type CheckSpot} from "./floor-visits.js";
import {burnersInReach,near,workStop} from "./floor-work.js";
import {tableContact} from "./table-contact.js";
import {ApiError, type Database, type Snapshot} from "./types.js";
import {type ContentRegistry} from "./content.js";
import {answerCall} from "./reorders.js";
import {visualChallenge} from "./visual-tasks.js";
import {panReading,type PanSample,type PanNotice} from "./pans.js";
import {randomUUID} from "node:crypto";

type Route = {shift:string,worker:string,restaurant:string,to:CheckSpot,steps:{x:number,y:number}[]};
type Reading = NonNullable<Snapshot["checkResult"]>;
type Traverse = (house:string,ax:number,ay:number,bx:number,by:number)=>boolean;

export class FloorRounds {
  private readonly spots = new Map<string,{list:CheckSpot[], signature:string, site:unknown}>();
  private readonly walks = new Map<string,Route>();
  private readonly results = new Map<string,Reading>();
  private readonly losses = new Map<string,PanNotice[]>();

  constructor(private db:Database,private registry:ContentRegistry,private traverse:Traverse,
    private checkDrinks?:(shift:string,party:string,now:number)=>{message:string;taskId?:string}|undefined) {}

  private locations(state:Snapshot) {
    const id = String(state.shift.id);
    const prior = this.spots.get(id);
    const signature = JSON.stringify([state.parties.map(p=>[p.id,p.tableLabel,p.tableObjectId,p.size]),state.layout.width,
      state.layout.height,state.layout.objects,state.layout.tableSlides,state.layout.walls,
      (state.layout.cells as any[]).filter(cell=>!cell.walkable).map(cell=>[cell.x,cell.y])]);
    // Live upper floors share the immutable commercial site for one saved revision.
    if (prior?.signature===signature && prior.site===state.layout.site) return prior.list;
    const list = checkSpots(state,this.registry.furnitureById,prior?.list);
    this.spots.set(id,{list,signature,site:state.layout.site});
    return list;
  }

  view(state:Snapshot,worker:string,sharedLocations?:(read:()=>CheckSpot[])=>CheckSpot[]):Snapshot {
    if (state.shift.state==="closing" || state.shift.state==="closed" ||
        !state.presences.some(p=>p.characterId===worker && p.kind==="employee")) return state;
    const key = state.shift.id+":"+worker;
    const reading = this.results.get(key);
    const sample=reading && state.serverTime-reading.at<7000 ? reading : null;
    const tasks=sample?.rail ? state.tasks.map(t=>{
      const note=sample.rail![String(t.id)];
      return note ? {...t,context:{...(t.context as object),checkedTime:note}} : t;
    }) : state.tasks;
    const panNotices = this.losses.get(key)?.filter(n=>state.serverTime-n.at<7000);
    // Geometry is common to the frame. Pan readings and walk targets are private.
    const spots=state.shift.prepUntil || state.shift.closedTraining?[]:
      sharedLocations?sharedLocations(()=>this.locations(state)):this.locations(state);
    return {...state,tasks,checkSpots:spots,walkingTo:this.walks.get(key)?.to.id??"",checkResult:sample,
      ...(panNotices?.length ? {panNotices,panNotice:panNotices.at(-1)!} : {})};
  }

  // Keep the other samples exactly as read. Turning a pan is not a fresh
  // inspection and must not extend the seven-second display.
  panFinished(shift:string,worker:string,taskId:string,loss?:PanNotice) {
    const key=shift+":"+worker;
    if (loss) {
      const recent=(this.losses.get(key)??[]).filter(n=>loss.at-n.at<7000);
      this.losses.set(key,[...recent,loss]);
    }
    const reading=this.results.get(key);
    if (!reading?.pans?.some(p=>p.taskId===taskId)) return;
    const pans=reading.pans.filter(p=>p.taskId!==taskId);
    const first=pans[0];
    if (first) this.results.set(key,{...reading,id:randomUUID(),pans,taskId:first.taskId,phase:first.phase,
      message:first.label+" · "+first.message});
    else this.results.delete(key);
  }

  cancel(shift:string,worker:string,forget=false) {
    this.walks.delete(shift+":"+worker);
    if (forget) this.results.delete(shift+":"+worker);
  }

  close(shift:string) {
    this.spots.delete(shift);
    for (const map of [this.walks,this.results,this.losses]) {
      for (const key of map.keys()) if (key.startsWith(shift+":")) map.delete(key);
    }
  }

  // A short through-wall distance is not a valid visit.
  private adjacent(house:string,x:number,y:number,spot:CheckSpot) {
    const cells=Math.abs(Math.floor(x)-Math.floor(spot.x))+Math.abs(Math.floor(y)-Math.floor(spot.y));
    return cells<=1 && Math.hypot(x-spot.x,y-spot.y)<=1.25 &&
      this.traverse(house,x,y,spot.x,spot.y) && this.traverse(house,spot.x,spot.y,x,y);
  }

  atStove(state:Snapshot,p:any,continuing=false) {
    // The command already checked reach against the pan's actual range.
    // A free cook may resume it directly, without first checking the rail.
    if(state.layout.walkToWork || state.layout.site)return burnersInReach(this.registry,p,state.layout).size>0;
    const kitchen=this.locations(state).find(s=>s.kind==="kitchen");
    return kitchen && (continuing || this.adjacent(String(state.shift.restaurantId),p.position_x,p.position_y,kitchen));
  }

  private inReach(state:Snapshot,p:any,spot:CheckSpot) {
    if(spot.tableObjectId){
      const party=state.parties.find(row=>row.id===spot.id);
      const ids=Array.isArray(party?.tables)?party.tables.map(row=>row.tableObjectId):[spot.tableObjectId];
      return ids.some(id=>{
        const stop=workStop(state.layout,this.registry,"",{},0,id);
        return stop && near(p,stop,state.layout);
      });
    }
    return near(p,{x:spot.markerX,y:spot.markerY,elevation:spot.elevation??0,label:spot.label,reach:spot.reach??1.25},state.layout);
  }

  go(state:Snapshot,p:any,spotId:string,applianceId?:unknown) {
    const shift=String(state.shift.id), worker=String(p.character_id), house=String(state.shift.restaurantId);
    const spot=this.locations(state).find(s=>s.id===spotId);
    if (!spot) throw new ApiError(409,"This location is no longer available.");
    if(state.layout.walkToWork || state.layout.site){
      let ranges:Set<string>|undefined;
      if(spot.kind==="kitchen" && (state.kitchen.capacity || applianceId!==undefined)){
        ranges=burnersInReach(this.registry,p,state.layout);
        if(applianceId!==undefined){
          if(typeof applianceId!=="string" || !ranges.has(applianceId))throw new ApiError(409,"Move closer to that grill.");
          ranges=new Set([applianceId]);
        }
        if(!ranges.size)throw new ApiError(409,"Move closer to the grill.");
      }else if(!this.inReach(state,p,spot))throw new ApiError(409,"Move closer to "+(spot.kind==="kitchen"?"the grill":spot.label)+".");
      this.cancel(shift,worker,true);
      this.inspect({shift,worker,restaurant:house,to:spot,steps:[]},ranges);
      return {checked:spotId};
    }
    const start={x:Number(p.position_x),y:Number(p.position_y)};
    const steps=this.adjacent(house,start.x,start.y,spot) ? [] : walkPath(start,spot,
      Number(state.layout.width),Number(state.layout.height),(ax,ay,bx,by)=>this.traverse(house,ax,ay,bx,by));
    if (!steps) throw new ApiError(409,"There is no clear route. Check the aisle and doors.");
    const key=shift+":"+worker;
    this.cancel(shift,worker,true);
    const route={shift,worker,restaurant:house,to:spot,steps};
    if (steps.length) this.walks.set(key,route);
    else this.inspect(route);
    return {walkingTo:steps.length?spotId:""};
  }

  private report(route:Route,message:string,taskId?:string,rail?:Record<string,string>,pans?:PanSample[]) {
    const key=route.shift+":"+route.worker;
    this.walks.delete(key);
    this.results.set(key,{id:randomUUID(),at:Date.now(),spotId:route.to.id,message,
      ...(taskId ? {taskId}:{}),...(pans?.length ? {pan:true,phase:pans[0]!.phase,pans}:{}),...(rail ? {rail}:{})});
  }

  private inspect(route:Route,ranges?:Set<string>) {
    const {shift,worker,to}=route;
    const now=Date.now();
    if (to.kind==="kitchen") {
      const tickets=this.db.prepare(`SELECT t.*,p.table_label FROM service_tasks t LEFT JOIN parties p ON t.party_id=p.id
        WHERE t.service_shift_id=? AND t.state IN ('open','claimed') AND t.owner_role_id IN ('cook','chef')
        ORDER BY (t.party_id IS NULL), t.due_at, t.id`).all(shift) as any[];
      if (!tickets.length) return this.report(route,"Kitchen  ·  The rail is clear.");
      const rail:Record<string,string>={};
      const pans:PanSample[]=[];
      for (const t of tickets) {
        const left=Math.ceil((t.due_at-now)/1000);
        rail[t.id]=left>=0 ? left+"s left" : -left+"s late";
        if (t.claimed_by_character_id!==worker) continue;
        const ctx=JSON.parse(t.context_json);
        if (ctx.panAt!=null && (!ranges || ranges.has(ctx.burnerObjectId))) pans.push({taskId:t.id,phase:t.phase_index,label:ctx.panLabel,
          message:panReading(visualChallenge(t,ctx),ctx.panAt,now,true)});
      }
      pans.sort((a,b)=>a.label.localeCompare(b.label, "en", {numeric:true}));
      const pan=pans[0];
      if (pan) return this.report(route,pan.label+" · "+pan.message,pan.taskId,rail,pans);
      const first=tickets[0];
      const label=(first.table_label??"House")+" · "+(first.owner_role_id==="chef"?"Chef":"Cook");
      return this.report(route,label+" · "+rail[first.id],first.id,rail);
    }
    const party=this.db.prepare("SELECT * FROM parties WHERE id=? AND service_shift_id=? AND departed_at IS NULL AND state<>'walked-out'").get(to.id,shift);
    if (!party) return this.report(route,to.label+"  ·  The guests have left.");
    tableContact(this.db,shift,to.id,route.worker,Date.now());
    const call=this.db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND state IN ('open','claimed')
      AND json_extract(context_json,'$.reorderStage')='call'`).get(to.id) as any;
    if (!call) {
      if(party.service_phase==="server-contextual-greeting"){
        const conversation=this.db.prepare(`SELECT id,state,phase_index FROM service_tasks WHERE party_id=?
          AND activity_id='server-contextual-greeting' AND state IN ('open','dining','claimed')`).get(to.id);
        if(conversation?.state==="dining")return this.report(route,to.label+"  ·  Still reading the menu.");
        if(conversation?.state==="open")return this.report(route,to.label+
          (conversation.phase_index?"  ·  Ready to order drinks.":"  ·  Waiting for a greeting."),String(conversation.id));
      }
      const refill=this.checkDrinks?.(shift,to.id,now);
      if(refill)return this.report(route,to.label+"  ·  "+refill.message,refill.taskId);
      const status=party.service_phase==="server-split-payment"?"Ready for the check.":
        party.state==="waiting"?"Waiting to be seated.":"All set for now.";
      return this.report(route,to.label+"  ·  "+status);
    }
    const context=JSON.parse(call.context_json);
    if (context.answeredAt) return this.report(route,to.label+"  ·  Already answered.",call.id);
    const due=answerCall(context,now,call.due_at);
    this.db.prepare("UPDATE service_tasks SET context_json=?,due_at=?,updated_at=? WHERE id=?")
      .run(JSON.stringify(context),due,now,call.id);
    this.db.prepare("UPDATE service_shifts SET version=version+1 WHERE id=?").run(shift);
    return this.report(route,to.label+"  ·  They’d like another order. Call answered.",call.id);
  }

  tick(seconds:number) {
    for (const [key,route] of this.walks) {
      const {shift,worker,restaurant,to,steps}=route;
      const p=this.db.prepare(`SELECT p.position_x AS x,p.position_y AS y FROM shift_presences p
        JOIN service_shifts s ON p.service_shift_id=s.id WHERE p.service_shift_id=? AND p.character_id=?
        AND p.left_at IS NULL AND p.kind='employee' AND s.state IN ('open','crew-call') AND s.closes_at>?`)
        .get(shift,worker,Date.now());
      if (!p) {this.walks.delete(key);continue;}
      const target=this.spots.get(shift)?.list.find(s=>s.id===to.id);
      if (!target || target.x!==to.x || target.y!==to.y) {
        this.report(route,"That location has changed. Choose another.");continue;
      }
      let x=Number(p.x),y=Number(p.y),dx=0,dy=0,travel=this.registry.walkCellsPerSecond*seconds;
      while (steps.length && travel>0) {
        const next=steps[0]!;
        const distance=Math.hypot(next.x-x,next.y-y);
        if (!distance) {steps.shift();continue;}
        const step=Math.min(travel,distance);
        dx=(next.x-x)/distance;
        dy=(next.y-y)/distance;
        const nx=x+dx*step,ny=y+dy*step;
        if (!this.traverse(restaurant,x,y,nx,ny)) {this.report(route,"The aisle is blocked.");break;}
        x=nx;y=ny;travel-=step;
        if (step===distance) steps.shift();
      }
      const walking=steps.length && this.walks.has(key);
      this.db.prepare(`UPDATE shift_presences SET position_x=?,position_y=?,direction_x=?,direction_y=?
        WHERE service_shift_id=? AND character_id=?`).run(x,y,walking?dx:0,walking?dy:0,shift,worker);
      if (!steps.length && this.adjacent(restaurant,x,y,to)) this.inspect(route);
    }
  }
}
