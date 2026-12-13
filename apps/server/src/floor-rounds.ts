import {checkSpots, walkPath, type CheckSpot} from "./floor-visits.js";
import {ApiError, type Database, type Snapshot} from "./types.js";
import {type ContentRegistry} from "./content.js";
import {answerCall} from "./reorders.js";
import {visualChallenge} from "./visual-tasks.js";
import {panReading} from "./low-heat.js";
import {randomUUID} from "node:crypto";

type Route = {shift:string,worker:string,restaurant:string,to:CheckSpot,steps:{x:number,y:number}[]};
type Reading = {id:string,spotId:string,at:number,message:string,taskId?:string,pan?:boolean,phase?:number,rail?:Record<string,string>};
type Traverse = (house:string,ax:number,ay:number,bx:number,by:number)=>boolean;

export class FloorRounds {
  private readonly spots = new Map<string,{list:CheckSpot[], signature:string}>();
  private readonly walks = new Map<string,Route>();
  private readonly results = new Map<string,Reading>();

  constructor(private db:Database,private registry:ContentRegistry,private traverse:Traverse) {}

  private locations(state:Snapshot) {
    const id = String(state.shift.id);
    const prior = this.spots.get(id);
    const signature = JSON.stringify([state.parties.map(p=>[p.id,p.tableLabel]),state.layout.width,
      state.layout.height,state.layout.objects,state.layout.walls,
      (state.layout.cells as any[]).filter(cell=>!cell.walkable).map(cell=>[cell.x,cell.y])]);
    if (prior?.signature===signature) return prior.list;
    const list = checkSpots(state,this.registry.furnitureById,prior?.list);
    this.spots.set(id,{list,signature});
    return list;
  }

  view(state:Snapshot,worker:string):Snapshot {
    if (state.shift.state==="closing" || state.shift.state==="closed" ||
        !state.presences.some(p=>p.characterId===worker && p.kind==="employee")) return state;
    const key = state.shift.id+":"+worker;
    const reading = this.results.get(key);
    const sample=reading && state.serverTime-reading.at<7000 ? reading : null;
    const tasks=sample?.rail ? state.tasks.map(t=>{
      const note=sample.rail![String(t.id)];
      return note ? {...t,context:{...(t.context as object),checkedTime:note}} : t;
    }) : state.tasks;
    return {...state,tasks,checkSpots:this.locations(state),walkingTo:this.walks.get(key)?.to.id??"",checkResult:sample};
  }

  cancel(shift:string,worker:string,forget=false) {
    this.walks.delete(shift+":"+worker);
    if (forget) this.results.delete(shift+":"+worker);
  }

  close(shift:string) {
    this.spots.delete(shift);
    for (const map of [this.walks,this.results]) {
      for (const key of map.keys()) if (key.startsWith(shift+":")) map.delete(key);
    }
  }

  // A short through-wall distance is not a valid visit.
  private adjacent(house:string,x:number,y:number,spot:CheckSpot) {
    const cells=Math.abs(Math.floor(x)-Math.floor(spot.x))+Math.abs(Math.floor(y)-Math.floor(spot.y));
    return cells<=1 && Math.hypot(x-spot.x,y-spot.y)<=1.25 &&
      this.traverse(house,x,y,spot.x,spot.y) && this.traverse(house,spot.x,spot.y,x,y);
  }

  private busy(shift:string,worker:string) {
    return !!this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
      AND state='claimed' AND json_extract(context_json,'$.panAt') IS NULL`).get(shift,worker);
  }

  atStove(state:Snapshot,p:any) {
    const kitchen=this.locations(state).find(s=>s.kind==="kitchen");
    return kitchen && !this.busy(p.service_shift_id,p.character_id) &&
      this.adjacent(String(state.shift.restaurantId),p.position_x,p.position_y,kitchen);
  }

  go(state:Snapshot,p:any,spotId:string) {
    const shift=String(state.shift.id), worker=String(p.character_id), house=String(state.shift.restaurantId);
    const spot=this.locations(state).find(s=>s.id===spotId);
    if (!spot) throw new ApiError(409,"This location is no longer available.");
    if (this.busy(shift,worker)) throw new ApiError(409,"Finish or return the current activity first.");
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

  private report(route:Route,message:string,taskId?:string,phase?:number,rail?:Record<string,string>) {
    const key=route.shift+":"+route.worker;
    this.walks.delete(key);
    this.results.set(key,{id:randomUUID(),at:Date.now(),spotId:route.to.id,message,
      ...(taskId ? {taskId}:{}),...(phase!==undefined ? {pan:true,phase}:{}),...(rail ? {rail}:{})});
  }

  private inspect(route:Route) {
    const {shift,worker,to}=route;
    const now=Date.now();
    if (to.kind==="kitchen") {
      const pan=this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND state='claimed'
        AND claimed_by_character_id=? AND json_extract(context_json,'$.panAt') IS NOT NULL`).get(shift,worker) as any;
      if (pan) {
        const ctx=JSON.parse(pan.context_json);
        const reading=panReading(visualChallenge(pan,ctx),ctx.panAt,now,true);
        return this.report(route,"Your pan  ·  "+reading,pan.id,pan.phase_index);
      }
      const tickets=this.db.prepare(`SELECT t.*,p.table_label FROM service_tasks t LEFT JOIN parties p ON t.party_id=p.id
        WHERE t.service_shift_id=? AND t.state IN ('open','claimed') AND t.owner_role_id IN ('cook','chef')
        ORDER BY (t.party_id IS NULL), t.due_at, t.id`).all(shift) as any[];
      if (!tickets.length) return this.report(route,"Kitchen  ·  The rail is clear.");
      const rail:Record<string,string>={};
      for (const t of tickets) {
        const left=Math.ceil((t.due_at-now)/1000);
        rail[t.id]=left>=0 ? left+"s left" : -left+"s late";
      }
      const first=tickets[0];
      const label=(first.table_label??"House")+" · "+(first.owner_role_id==="chef"?"Chef":"Cook");
      return this.report(route,label+" · "+rail[first.id]+"\nTimes on tickets",first.id,undefined,rail);
    }
    const party=this.db.prepare("SELECT * FROM parties WHERE id=? AND service_shift_id=? AND departed_at IS NULL AND state<>'walked-out'").get(to.id,shift);
    if (!party) return this.report(route,to.label+"  ·  The guests have left.");
    const call=this.db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND state IN ('open','claimed')
      AND json_extract(context_json,'$.reorderStage')='call'`).get(to.id) as any;
    if (!call) {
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
